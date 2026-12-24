#!/usr/bin/env python3
"""Põe no AndroidManifest gerado pelo `flutter create` o que o Vixya precisa."""
import sys
import xml.etree.ElementTree as ET

A = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", A)
arquivo = sys.argv[1]
arvore = ET.parse(arquivo)
raiz = arvore.getroot()
app = raiz.find("application")


def attr(nome: str) -> str:
    return f"{{{A}}}{nome}"


# O `flutter create` só põe INTERNET nos manifestos de teste: sem isto o APK nasce sem rede.
for permissao, extra in {
    "INTERNET": {},
    "RECORD_AUDIO": {},                                # a própria voz, e o som das gravações de tela
    "WRITE_EXTERNAL_STORAGE": {"maxSdkVersion": "29"},  # galeria, só no Android antigo
    "FOREGROUND_SERVICE": {},
    "FOREGROUND_SERVICE_MEDIA_PROJECTION": {},         # gravar a tela de outro app
    "FOREGROUND_SERVICE_MICROPHONE": {},               # ... com o microfone
    "FOREGROUND_SERVICE_DATA_SYNC": {},                # perguntar pelo vídeo com o app fechado
    "WAKE_LOCK": {},                                   # ... e com a tela apagada
    "POST_NOTIFICATIONS": {},                          # "sua prévia está pronta"
}.items():
    nome = f"android.permission.{permissao}"
    if all(p.get(attr("name")) != nome for p in raiz.findall("uses-permission")):
        p = ET.Element("uses-permission", {attr("name"): nome, **{attr(k): v for k, v in extra.items()}})
        raiz.insert(0, p)

app.set(attr("label"), "Vixya")
app.set(attr("usesCleartextTraffic"), "true")

# "Compartilhar -> Vixya". singleTask: abre o app que já está aberto, em vez de um segundo.
principal = next(a for a in app.findall("activity") if a.get(attr("name")) == ".MainActivity")
principal.set(attr("launchMode"), "singleTask")
# sem isto o Flutter trata o endereço do vídeo recebido como o de uma página do app
ET.SubElement(principal, "meta-data", {attr("name"): "flutter_deeplinking_enabled", attr("value"): "false"})
for acao in ("SEND", "SEND_MULTIPLE"):
    filtro = ET.SubElement(principal, "intent-filter")
    ET.SubElement(filtro, "action", {attr("name"): f"android.intent.action.{acao}"})
    ET.SubElement(filtro, "category", {attr("name"): "android.intent.category.DEFAULT"})
    for tipo in ("video/*", "image/*"):
        ET.SubElement(filtro, "data", {attr("mimeType"): tipo})

for servico, tipo in {".Gravador": "mediaProjection|microphone", ".Vigia": "dataSync"}.items():
    ET.SubElement(app, "service", {attr("name"): servico, attr("exported"): "false", attr("foregroundServiceType"): tipo})

# ouvir durante uma chamada: o Android só deixa a quem a pessoa ligou em Acessibilidade
chamadas = ET.SubElement(app, "service", {
    attr("name"): ".Chamadas", attr("exported"): "true", attr("label"): "@string/chamadas",
    attr("permission"): "android.permission.BIND_ACCESSIBILITY_SERVICE"})
ET.SubElement(ET.SubElement(chamadas, "intent-filter"), "action",
              {attr("name"): "android.accessibilityservice.AccessibilityService"})
ET.SubElement(chamadas, "meta-data", {attr("name"): "android.accessibilityservice", attr("resource"): "@xml/chamadas"})

# ver os apps com ícone na tela inicial: é a lista de "qual app vamos gravar?"
consultas = raiz.find("queries")
if consultas is None:
    consultas = ET.SubElement(raiz, "queries")
consulta = ET.SubElement(consultas, "intent")
ET.SubElement(consulta, "action", {attr("name"): "android.intent.action.MAIN"})
ET.SubElement(consulta, "category", {attr("name"): "android.intent.category.LAUNCHER"})

ET.indent(arvore, "    ")
arvore.write(arquivo, encoding="utf-8", xml_declaration=True)
print(ET.tostring(raiz, encoding="unicode"))
