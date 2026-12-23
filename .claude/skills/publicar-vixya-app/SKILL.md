---
name: publicar-vixya-app
description: Publica uma versão nova do app Vixya (/root/vixya_app): analyze, versão nos dois lugares, push em main (a CI refaz o release latest), prova de que o APK do link é a versão nova e entrega do link fixo. Usar ao terminar uma melhoria do app ("publica", "manda o APK"). Não usar para mudança só de documentação, skills ou scripts, para o backend (deploy-vixya-backend) nem para build Android local.
---

# Publicar o app Vixya

Fonte da verdade: [`AGENTS.md`](../../../AGENTS.md) §3 a §5 e, para o conjunto, `/root/vixya/AGENTS.md`. Se divergir, vale o AGENTS.

## Portão
- Pode publicar sem perguntar: o Vixya tem autonomia liberada. **O push em `app/**` já publica**, então só faça push quando estiver pronto.
- **Mudança grande de visual: mostrar as telas reais em imagem e esperar o OK do dono** (`AGENTS.md` §3). Layout é gosto dele.
- Se o app novo usa algo novo do servidor, o servidor vai antes (skill `deploy-vixya-backend`).
- Repositório público: olhar o diff atrás de segredo antes do commit.

## Passos
1. `free -h` e nada pesado rodando ([`PROTOCOLO_VPS.md`](../../../PROTOCOLO_VPS.md)). Depois, em `app/`, um por vez: `flutter pub get`, `flutter analyze lib test` e
   `flutter test --concurrency=1`. Mexeu em `api.dart` ou `store.dart`: `/root/vixya/tools/contrato_app.py`.
   Mexeu em `corte/`, `celular.dart` ou `nativo/`: push num ramo `teste/<assunto>`, esperar o "Testar no Android" verde e olhar os artefatos `android-34` e `android-36` antes de seguir (`AGENTS.md` §3).
2. Versão nova nos dois lugares: `app/pubspec.yaml` (o `+N` sempre maior) e o `kVersao` em `app/lib/versao.dart`.
3. Entrada no topo do `ATUALIZACOES.md`, na língua de quem usa, e a versão no §7 do `/root/vixya/AGENTS.md`.
4. `python3 /root/vixya/scripts/guarda_docs.py` tem de dar "ok".
5. Commit por caminho e `git push origin main`.
6. `scripts/conferir_release.sh`, em segundo plano: espera a CI, baixa o APK do link e confere versão, integridade e permissão de internet.

## Conferência
Três linhas do passo 6: CI verde, APK na versão certa e o link. CI vermelha: `gh run view --log-failed`, corrigir e fazer outro push.

## Entrega
O que mudou, em duas ou três linhas simples, a versão e o link fixo:
`https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk`. Lembrar: instalar por cima, sem desinstalar.

## O que já deu errado
- Tirar do `nativo/` a permissão de internet, ou o `compileSdk` 36 forçado: o APK sai sem rede ou não compila.
- Mexer na chave de assinatura dos secrets: a versão nova não instala por cima da atual.
