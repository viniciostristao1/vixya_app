#!/usr/bin/env python3
"""O computador onde o emulador roda, visto pelo app em http://10.0.2.2:8123.

Entrega os vídeos de teste, guarda o que o app devolve, fotografa a tela e compartilha um vídeo
com o app do jeito que a galeria faria.
"""
import http.server
import pathlib
import re
import subprocess
import sys
import urllib.parse

MIDIA, SAIDA = map(pathlib.Path, sys.argv[1:3])
SAIDA.mkdir(exist_ok=True)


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


class Pedido(http.server.BaseHTTPRequestHandler):
    def _responder(self, corpo: bytes, codigo: int = 200) -> None:
        self.send_response(codigo)
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def do_GET(self) -> None:
        u = urllib.parse.urlparse(self.path)
        nome = pathlib.Path(urllib.parse.unquote(u.query or u.path)).name
        if u.path == "/foto":
            (SAIDA / f"{nome}.png").write_bytes(adb("exec-out", "screencap", "-p"))
            self._responder(b"ok")
        elif u.path == "/compartilhar":
            self._responder(compartilhar(nome).encode())
        elif u.path == "/galeria":
            self._responder(adb("shell", "content", "query", "--uri", "content://media/external/video/media",
                                "--projection", "_display_name:relative_path:duration:width:height"))
        elif (MIDIA / nome).is_file():
            self._responder((MIDIA / nome).read_bytes())
        else:
            self._responder(b"", 404)

    def do_PUT(self) -> None:
        nome = pathlib.Path(urllib.parse.unquote(self.path)).name
        (SAIDA / nome).write_bytes(self.rfile.read(int(self.headers["Content-Length"])))
        self._responder(b"ok")

    def log_message(self, *_: object) -> None:
        pass


http.server.ThreadingHTTPServer(("0.0.0.0", 8123), Pedido).serve_forever()
