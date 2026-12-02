# AGENTS.md — Vixya App (Flutter) — LER PRIMEIRO

> App Android do **Vixya** (gerador automático de vídeos de marketing). Este repo é **PÚBLICO**: nada de segredo, chave ou token em
> arquivo, commit ou resposta. **A fonte de regras completa é o `AGENTS.md` do backend: `/root/vixya/AGENTS.md`** (VPS, Regra 0,
> estado geral) — leia-o também. Este arquivo cobre só o que é do app.
> **Nota histórica:** o antigo `INICIO.md` foi fundido aqui em 2026-12-02 (fluxo do usuário e telas → §8).

## 0. Ordem de leitura, papéis e skills
1. Este arquivo (§0–§8) · 2. [`PROTOCOLO_VPS.md`](PROTOCOLO_VPS.md) · 3. `/root/vixya/AGENTS.md` (§1 Regra 0, §7 estado do sistema) e
`/root/vixya/COLAB.md` (quadro de handoff entre as 2 IAs).
Papéis: `AGENTS.md` = regras do app · `README.md` = vitrine · `CLAUDE.md` = ponteiro curto · `tests/` = guarda de docs/versão.

| Skill | Por que existe | Quando usar | Como operar (resumo) | Fonte da verdade |
|---|---|---|---|---|
| [`publicar-vixya-app`](.claude/skills/publicar-vixya-app/SKILL.md) | O push em `app/**` já publica (CI recria o Release `latest`); versão em 2 lugares | Ao terminar mudança no app ("publica", "manda o APK") | `analyze` → versão nos 2 lugares → commit + push → CI verde → link | §4, §5 |

(A skill de deploy do backend é `deploy-vixya-backend`, no repo `/root/vixya`.)

## 1. Regras de ouro
- **Regra 0:** a VPS é compartilhada com um auto-trader LIVE. Nunca mexer em `/root/trading*`; **sem build local de APK** (só CI); um comando
  pesado por vez ([`PROTOCOLO_VPS.md`](PROTOCOLO_VPS.md)).
- **Repo público:** sem `*.jks`, `key.properties`, `.env`, chaves ou dados pessoais. A chave da IA **nunca** vem para o app (vive só no backend).
- **Não desinstalar o app para atualizar** (assinatura fixa — instalar por cima).
- **Autonomia:** melhoria do Vixya = executar e fechar o ciclo (push → CI → link) sem perguntar; avisar só se puder afetar o trading.
- Use a skill do projeto (§0). Duas IAs, nunca ao mesmo tempo: nunca deixar WIP não-commitado.

## 2. Convenções (conferidas no código)
- Dart `^3.12`, Flutter estável; `flutter_lints`. Textos pela função `tr('chave')` (`app/lib/i18n.dart`); estado local em `app/lib/store.dart`
  (SharedPreferences); temas em `app/lib/theme.dart`; cliente HTTP em `app/lib/api.dart` com `package:http` **padrão** (sem
  `connectionFactory`/DoH/IP manual — causou `errno 104/32`). Cabeçalho `X-Vixya-Token` em todas as chamadas.
- Chaves de mapa `double` não podem ser `const` → `static final`.

## 3. Verificação local
`cd app && /root/flutter/bin/flutter pub get && /root/flutter/bin/flutter analyze lib/` (um comando por vez; segundo plano com log —
[`PROTOCOLO_VPS.md`](PROTOCOLO_VPS.md)). Guarda de docs/versão: `python3 -I -m unittest discover -s tests -v` (stdlib; **a CI não a roda**).
Não existe suíte `flutter test` (sem `flutter_test` no `pubspec`).

## 4. Versão / release
Versão em **2 lugares**: `app/pubspec.yaml` (`version: X.Y.Z+N`, N cresce sempre) e o rótulo `vX.Y.Z` em `app/lib/screens/execution_screen.dart`.
Push em `main` com mudança em `app/**` (ou no workflow) dispara `Build APK` (~8 min): gera `android/` (`flutter create`), injeta permissões
(INTERNET, mic, galeria), assina com chave fixa dos secrets do GitHub e **recria o Release `latest`** (`app-release.apk`).
Link fixo: `https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk`. Docs/skills/`tests/` na raiz não disparam a CI.

## 5. Definition of Done
- [ ] `analyze` limpo · versão nos 2 lugares (guarda verde) · push · CI verde · asset `app-release.apk` no `latest` · link entregue.
- [ ] Estado atualizado em `/root/vixya/AGENTS.md` §7 e bloco no fim de `/root/vixya/aprendizados.md`.
- [ ] Nenhum segredo no diff; nada de `/root/trading*`.

## 6. Canal externo
Não se aplica (sem ponte com a Muse). O app só fala com o backend do Vixya (endereço configurável/pré-configurado em `app/lib/config.dart`).

## 7. Estado atual
Os fatos conferidos (versão, CI, release, pendências) ficam em **`/root/vixya/AGENTS.md` §7** para não duplicar. No momento da padronização
(2026-12-02): `pubspec.yaml` = `0.1.29+30`.

## 8. O app — referência
- **O que é:** cliente magro: escolhe vídeo + prints, manda ao backend, mostra o preview e compartilha. IA/OCR/FFmpeg rodam no backend.
- **Fluxo:** escolher mídia → (opcional) objetivo, estilo, idioma, velocidade, proporção, trilha, voz, acabamento pro/simples → **GERAR** →
  preview → **Outra versão**/**Aprovar** → render final → salvar na galeria/compartilhar. Abas **Execução** e **Prompts**.
- **Estrutura (`ls`):** `app/lib/{main,api,config,i18n,store,theme}.dart` · `app/lib/screens/{home_shell,execution_screen,adjust_screen,progress_screen,prompts_screen,settings_screen}.dart`
  · `app/assets/icon/icon.png` · `.github/workflows/build-apk.yml` · `tests/` · `.claude/skills/publicar-vixya-app/`. `android/` **não é versionado** (a CI o gera).
- **Sem Firebase.** Plugins principais: `http`, `image_picker`, `video_player`, `share_plus`, `shared_preferences`, `gal`, `record`.
