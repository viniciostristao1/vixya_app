# Vixya App

App Android (Flutter) do **Vixya**, gerador automático de vídeos curtos de marketing: você escolhe a gravação de tela e os prints, o
backend (IA + FFmpeg, na VPS) cria o vídeo, e você vê o preview, pede outra versão ou aprova e compartilha.

**Comece por [`AGENTS.md`](AGENTS.md)** (arquivo único de entrada).

- [`PROTOCOLO_VPS.md`](PROTOCOLO_VPS.md) — como verificar sem derrubar a VPS (sem build local de APK).
- Baixar o APK mais recente: [`app-release.apk`](https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk) (instalar por cima).
- Verificar: `cd app && flutter analyze lib/` e `python3 -I -m unittest discover -s tests` (detalhes no `AGENTS.md` §3). O estado atual
  (versão, CI, pendências) fica no backend: `/root/vixya/AGENTS.md` §7.
