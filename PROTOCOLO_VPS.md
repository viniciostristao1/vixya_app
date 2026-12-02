# PROTOCOLO_VPS.md — como rodar verificação sem derrubar a VPS

A VPS tem **3,8 GB de RAM** e **1 vCPU** (conferido com `free -h` e `nproc`) e roda o auto-trader LIVE, outros apps e as sessões de IA
juntos. O `systemd-oomd` já matou sessões tmux por falta de memória. Vale para qualquer IA. Referência: [`AGENTS.md`](AGENTS.md) §1 e §3.
(O protocolo completo, incluindo render do backend, está em `/root/vixya/PROTOCOLO_VPS.md`.)

## 1. Antes de qualquer coisa pesada
```bash
free -h                                                          # confirmar ~2 GB livres (estimativa)
ps aux | grep -Ei "dart|flutter|java|gradle|ffmpeg" | grep -v grep   # nada rodando de sessão anterior
```
Só encerre processo **órfão do próprio projeto** (`kill <pid>`), um por vez, e relate. Nunca `killall`, nunca mexa em processo alheio.

## 2. Regras de execução (sempre)
- **Um comando pesado por vez, sem paralelismo e sem sub-agentes.** Nunca dois `flutter` juntos nem `flutter` com render do backend.
- Verificação (em `app/`): `flutter pub get` e `flutter analyze lib/`. Em sessão longa, em segundo plano com log:
  ```bash
  cd /root/vixya_app/app
  nohup bash -c '/root/flutter/bin/flutter pub get; /root/flutter/bin/flutter analyze lib/' > /tmp/vixya-verifica.log 2>&1 &   # em SEQUÊNCIA, nunca os dois juntos
  ```
- **NUNCA `flutter build apk`/`appbundle` local** (memória/tempo) — o APK sai **só pelo CI** (`AGENTS.md` §4).
- Se algo falhar por memória (OOM, `dart` morto): **pare tudo e relate antes de tentar de novo**.

## 3. No fim da sessão
Nada de `flutter`/`dart` rodando, `git status` sem alterações suas pendentes, nenhum segredo no diff.
