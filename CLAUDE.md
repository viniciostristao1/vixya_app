# CLAUDE.md — Vixya App

Carregado automaticamente em toda sessão do Claude Code neste repo. Curto de propósito: as regras vivem em `AGENTS.md`
(não duplique aqui).

1. **Ler o `AGENTS.md` inteiro (§0 a §8)** e, em seguida, `/root/vixya/AGENTS.md` (Regra 0 e estado do sistema).
2. **Ao abrir a sessão:** `git status -sb`, `git log --oneline -5` e `/root/vixya/COLAB.md` (handoff entre as 2 IAs).
3. **Skill do projeto:** `publicar-vixya-app` (deploy do backend = skill `deploy-vixya-backend` no repo `/root/vixya`).
4. **O push em `app/**` JÁ publica** (a CI recria o Release `latest`). Versão em 2 lugares: `pubspec.yaml` + rótulo em `execution_screen.dart`.
5. **Verificação = `PROTOCOLO_VPS.md`:** `flutter analyze lib/`, um comando por vez; APK **só pelo CI**; **NÃO é trading**.
6. Repo **PÚBLICO**: nenhum segredo (`*.jks`, `key.properties`, `.env`, chaves); nunca desinstalar o app para atualizar.
