#!/usr/bin/env python3
"""O computador onde o emulador roda, visto pelo app em http://10.0.2.2:8123.

Entrega os vídeos de teste, guarda o que o app devolve, fotografa a tela e compartilha um vídeo
com o app do jeito que a galeria faria. Também toca na tela fora do app, pelo texto, e faz o papel
do servidor do Vixya com um vídeo só, que fica pronto quando o teste mandar.
"""
import http.server
import json
import pathlib
import re
import shlex
import subprocess
import sys
import threading
import time
import urllib.parse
import xml.etree.ElementTree as ET

MIDIA, SAIDA = map(pathlib.Path, sys.argv[1:3])
SAIDA.mkdir(exist_ok=True)
VIDEO = {"id": "v9", "state": "RENDERING", "progress": 40, "version": 1, "phase": "preview", "error": None, "ia": True,
         "files": True, "video_duration": 12.0, "objective": "", "project_id": "p1", "queue_position": 0,
         "created_at": "2026-12-24T12:00:00+00:00"}


def adb(*args: str) -> bytes:
    return subprocess.run(["adb", *args], capture_output=True, timeout=60).stdout


def compartilhar(nome: str) -> str:
    adb("push", str(MIDIA / nome), f"/sdcard/Movies/{nome}")
    adb("shell", "content", "call", "--uri", "content://media", "--method", "scan_file",
        "--arg", f"/sdcard/Movies/{nome}")
    linhas = adb("shell", "content", "query", "--uri", "content://media/external/video/media",
                 "--projection", "_id:_display_name").decode()
    achado = re.search(rf"_id=(\d+), _display_name={re.escape(nome)}", linhas)
    if not achado:
        return f"a galeria não achou {nome}: {linhas}"
    uri = f"content://media/external/video/media/{achado[1]}"
    return adb("shell", "am", "start", "-a", "android.intent.action.SEND", "-t", "video/mp4", "-d", uri,
               "--grant-read-uri-permission", "-n", "com.vinyapps.vixya_app/.MainActivity").decode()


def fotografar(nome: str) -> None:
    (SAIDA / f"{nome}.png").write_bytes(adb("exec-out", "screencap", "-p"))


def ficou_pronto() -> None:
    """O vídeo fica pronto com o Vixya fechado: espera o aviso e toca nele. Sozinho, porque o Android congela o app
    (e o teste, que roda dentro dele) assim que o aviso sai."""
    VIDEO["state"] = "WAITING_APPROVAL"
    time.sleep(10)
    fotografar("aviso3_pronta")
    if not tocar("Sua prévia está pronta").startswith("ok"):
        adb("shell", "input", "tap", "500", "840")


def tocar(textos: str, tocando: bool = True) -> str:
    """Toca no que estiver escrito assim na tela, de qualquer app. Aceita alternativas: "Start now|Start"."""
    vistos: list[str] = []
    for _ in range(8):
        adb("shell", "rm", "-f", "/sdcard/tela.xml")
        adb("shell", "uiautomator", "dump", "/sdcard/tela.xml")
        try:
            nos = list(ET.fromstring(adb("shell", "cat", "/sdcard/tela.xml")).iter("node"))
        except ET.ParseError:                     # a tela ainda está se mexendo
            nos = []
        achados = [(n.get("text") or n.get("content-desc") or "", n.get("bounds", "")) for n in nos]
        vistos = [t for t, _ in achados if t]
        for quero in textos.split("|"):
            for t, onde in achados:
                if t.split("\n")[0].strip() == quero:     # a aba diz também "2 de 4", noutra linha
                    x1, y1, x2, y2 = map(int, re.findall(r"\d+", onde))
                    if tocando:
                        adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
                    return f"ok: {t}"
        time.sleep(1.5)
    return f"não achei {textos!r}; na tela: {vistos}"


class Pedido(http.server.BaseHTTPRequestHandler):
    def _responder(self, corpo: bytes, codigo: int = 200) -> None:
        self.send_response(codigo)
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def do_GET(self) -> None:
        u = urllib.parse.urlparse(self.path)
        pedido = urllib.parse.unquote(u.query)
        nome = pathlib.Path(pedido or urllib.parse.unquote(u.path)).name
        if u.path == "/foto":
            fotografar(nome)
            self._responder(b"ok")
        elif u.path == "/compartilhar":
            self._responder(compartilhar(nome).encode())
        elif u.path == "/adb":
            self._responder(adb(*shlex.split(pedido)))
        elif u.path in ("/tocar", "/tem"):
            self._responder(tocar(pedido, tocando=u.path == "/tocar").encode())
        elif u.path == "/pronto":
            threading.Thread(target=ficou_pronto).start()
            self._responder(b"ok")
        elif u.path == "/health":                         # sem isto, o app procura o endereço de verdade
            self._responder(b'{"ok": true, "ia": true}')
        elif u.path == "/jobs/v9":
            self._responder(json.dumps(VIDEO).encode())
        elif u.path == "/jobs/v9/preview":
            self._responder((SAIDA / "enviada_gravacao.mp4").read_bytes())
        elif u.path == "/galeria":
            self._responder(adb("shell", "content", "query", "--uri", "content://media/external/video/media",
                                "--projection", "_display_name:relative_path:duration:width:height"))
        elif (MIDIA / nome).is_file():
            self._responder((MIDIA / nome).read_bytes())
        else:
            self._responder(b"", 404)

    def do_POST(self) -> None:
        """O envio do app: guarda os arquivos e responde como o servidor."""
        corpo = self.rfile.read(int(self.headers["Content-Length"]))
        limite = b"--" + self.headers["Content-Type"].split("boundary=")[1].strip('"').encode()
        for parte in corpo.split(limite)[1:-1]:
            cabeca, _, dados = parte.partition(b"\r\n\r\n")
            if m := re.search(rb'filename="([^"]+)"', cabeca):
                (SAIDA / f"enviada_{m[1].decode()}").write_bytes(dados[:-2])
        self._responder(b'{"job": "v9", "state": "QUEUED"}')

    def do_PUT(self) -> None:
        nome = pathlib.Path(urllib.parse.unquote(self.path)).name
        (SAIDA / nome).write_bytes(self.rfile.read(int(self.headers["Content-Length"])))
        self._responder(b"ok")

    def log_message(self, *_: object) -> None:
        pass


http.server.ThreadingHTTPServer(("0.0.0.0", 8123), Pedido).serve_forever()
