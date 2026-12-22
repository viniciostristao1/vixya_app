# CLAUDE.md — Vixya App

Carregado sozinho em toda sessão. As regras vivem no `AGENTS.md`; aqui fica só o que mais se esquece.

1. Ler o `/root/vixya/AGENTS.md` inteiro (regras e estado dos dois repositórios) e depois o `AGENTS.md` daqui.
2. Ao abrir a sessão: `git status -sb` nos dois e `cd /root/vixya && ./venv/bin/python scripts/saude.py`.
3. Skill daqui: `publicar-vixya-app`. As do servidor (`vixya-saude`, `deploy-vixya-backend`) moram em `/root/vixya`.
4. O push em `app/**` já publica. Versão em dois lugares: `pubspec.yaml` e o rótulo da `execution_screen.dart`.
5. APK só pela CI; um comando pesado por vez (`PROTOCOLO_VPS.md`).
6. Repositório público: nenhum segredo. Nunca mandar o dono desinstalar para atualizar.
7. Ao fechar: `python3 /root/vixya/scripts/guarda_docs.py` dando "ok" e commit por caminho.
