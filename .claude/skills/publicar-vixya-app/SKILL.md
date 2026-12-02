---
name: publicar-vixya-app
description: Publica uma versão nova do app Vixya (/root/vixya_app) — analyze, versão em DOIS lugares (pubspec.yaml + rótulo vX.Y.Z em execution_screen.dart), commit + push em main (a CI Build APK recria o Release latest), conferência do asset app-release.apk e entrega do link fixo. Usar ao terminar uma melhoria/bugfix do app ("publica", "manda o APK", "solta a versão"). Não usar para mudança só de documentação/skills/tests (commit + push sem versão, não dispara CI), nem para o backend (skill deploy-vixya-backend no repo /root/vixya), nem para compilar Android local (só CI).
---

# Publicar o app Vixya

## Fonte da verdade
`AGENTS.md` do app ([`AGENTS.md`](../../../AGENTS.md)) aponta para o do backend: `/root/vixya/AGENTS.md` §4.2 (fluxo), §5 (DoD), §7 (estado) ·
`/root/vixya/PROTOCOLO_VPS.md`. Se divergir, vale o AGENTS — corrija a skill na hora.
**Repo PÚBLICO:** nada de segredo, caminho de chave ou token em arquivo, commit ou resposta.

## Portão
- **O push em `app/**` já publica** (a CI apaga e recria o Release `latest`). O Vixya tem autonomia liberada: pode publicar sem perguntar
  quando é melhoria do Vixya; segurar só se o usuário pediu para esperar.
- **NÃO rodar** com `ffmpeg`/render em andamento ou outro `flutter` aberto. Build de APK local é proibido (só CI).

## Passos
1. `free -h`; nada de flutter/ffmpeg rodando (`/root/vixya/PROTOCOLO_VPS.md`).
2. `cd /root/vixya_app && git status -sb && git log --oneline -3` — só entram arquivos seus.
3. `cd app && /root/flutter/bin/flutter pub get && /root/flutter/bin/flutter analyze lib/` (em segundo plano com log, em sequência) → sem erro novo.
4. Versão **nos dois lugares**, mesma `X.Y.Z`: `app/pubspec.yaml` (`version: X.Y.Z+N`, **N maior** que o atual) e o rótulo `vX.Y.Z` em
   `app/lib/screens/execution_screen.dart`. Conferir: `cd /root/vixya_app && python3 -I -m unittest discover -s tests`.
5. Commit (mensagem `feat|fix: ... vX.Y.Z`) e `git push origin main`. Não usar rebase em cima de commit publicado.
6. Esperar a CI: `gh run watch -R viniciostristao1/vixya_app $(gh run list -R viniciostristao1/vixya_app -L 1 --json databaseId -q '.[0].databaseId')`
   (~8 min). Falhou → `gh run view --log-failed`, corrigir, novo push.
7. Atualizar `/root/vixya/AGENTS.md` §7 (versão, commit, CI) + bloco no FIM de `/root/vixya/aprendizados.md`; commit lá (local).

## Conferência
- `gh run list -R viniciostristao1/vixya_app -L 1` → `completed success`.
- `gh api repos/viniciostristao1/vixya_app/releases/tags/latest -q '.assets[].name'` → `app-release.apk`.
- `curl -sIL -o /dev/null -w '%{http_code}\n' https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk` → `200`.

## Entrega
Versão + o que mudou (2–3 linhas) + link fixo `https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk` +
"instale por cima, sem desinstalar".

## Nunca
- Desinstalar o app para atualizar (a assinatura é fixa; instalar por cima).
- Reintroduzir `connectionFactory`/DoH/IP na mão em `api.dart` (causou `errno 104/32`).
- Apagar/editar a etapa da CI que injeta `INTERNET` no manifesto (sem ela o APK release fica sem rede) ou o `sed` de `compileSdk` 36.
- Commitar `*.jks`, `key.properties`, token novo ou `.env`; mexer na keystore/secrets do GitHub.
- Publicar com `analyze` vermelho ou com versão só em um dos dois lugares.
