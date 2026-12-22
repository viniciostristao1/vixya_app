# AGENTS.md — Vixya App (Flutter)

O app Android do **Vixya**, que faz vídeos curtos de divulgação. É um cliente magro: escolhe a mídia, manda ao servidor, mostra a prévia e
entrega o vídeo. **As regras completas, o estado e as armadilhas dos dois repositórios estão em `/root/vixya/AGENTS.md`: ler primeiro.**
Aqui fica só o que é próprio do app.
Este repositório é **público**: nada de chave, senha, dado pessoal ou detalhe do servidor em arquivo ou commit.

## 0. Ordem de leitura e skills
1. `/root/vixya/AGENTS.md` (§0 a §8).
2. Este arquivo. [`PROTOCOLO_VPS.md`](PROTOCOLO_VPS.md) antes de rodar o `analyze`.
3. [`ATUALIZACOES.md`](ATUALIZACOES.md): o que cada versão trouxe para quem usa.

| Skill | Por que existe | Quando usar | Como operar | Fonte da verdade |
|---|---|---|---|---|
| [`publicar-vixya-app`](.claude/skills/publicar-vixya-app/SKILL.md) | O push em `app/**` já publica, e a versão mora em dois lugares | Ao terminar uma mudança no app ("publica", "manda o APK") | `analyze` → versão → push → `scripts/conferir_release.sh` → link | §4 e §5 |

## 1. Regras de ouro
- **O robô do trading, que divide a VPS, vem primeiro:** nada em `/root/trading*`, e o APK sai só pela CI, porque compilar aqui derruba a máquina.
- **A chave da IA nunca vem para o app.** Ela vive só no servidor.
- **Atualizar é instalar por cima.** Desinstalar apaga o histórico e os prompts guardados no aparelho.
- **Autonomia:** melhoria do app se faz e se publica até o fim, sem pedir OK (decisão do dono).

## 2. Código
- Textos por `tr('chave')`, em português, espanhol e inglês (`app/lib/i18n.dart`): chave nova entra nos três.
- Rede por `package:http` puro (`app/lib/api.dart`). Resolver endereço "na mão" já derrubou o app em rede de celular.
- Todo o render é no servidor, e o app pergunta o estado a cada 4 s. Chamada longa presa não sobrevive à rede de celular.
- `android/` não é versionado: a CI cria, põe as permissões (internet, microfone, galeria) e força o `compileSdk` 36 nos plugins.
- `record` a partir da 7.1.1: versões antigas quebram o build. Seletor de mídia: `image_picker`; o `file_picker` duplicava os prints na galeria.
- Mapa `const` com chave `double` não compila: usar `static final`.

## 3. Verificação local
```bash
cd /root/vixya_app/app && /root/flutter/bin/flutter pub get && /root/flutter/bin/flutter analyze lib/   # 0 erros; os 12 avisos "info" são antigos
python3 /root/vixya/scripts/guarda_docs.py                                                           # docs e versão dos dois repositórios
```
O app não tem testes automáticos.

## 4. Versão e publicação
- **Versão em dois lugares:** `app/pubspec.yaml` (`X.Y.Z+N`, com o `N` sempre maior) e o rótulo `vX.Y.Z` em `app/lib/screens/execution_screen.dart`.
- **Push na `main` que toque `app/**` publica:** a CI (~8 min) compila, assina com a chave dos secrets e refaz o release `latest`.
- Só docs, skills ou scripts: o push não dispara nada e não pede versão.
- **Link fixo:** `https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk`

## 5. Pronto
- [ ] `analyze` sem erro novo, versão nos dois lugares, linha no `ATUALIZACOES.md`.
- [ ] `scripts/conferir_release.sh` com tudo "ok", e o link entregue ao dono.
- [ ] §7 do `/root/vixya/AGENTS.md` em dia. Nenhum segredo no diff.

## 6. Canal externo
Não se aplica. O app só fala com o servidor do Vixya (`app/lib/config.dart`).

## 7. Estado atual
Fica em `/root/vixya/AGENTS.md` §7, para não haver dois. A versão em vigor está no topo do `ATUALIZACOES.md`.

## 8. Referência
- **Abas:** Execução (mídia, opções, GERAR, vídeos recentes) e Prompts (perfil de cada app do dono e objetivos salvos). Ajustes na engrenagem.
- **Guardado no aparelho** (`app/lib/store.dart`): perfis, prompts, tema e a lista dos últimos vídeos. O vídeo fica no servidor por 24 h.
- **Logo:** originais em `docs/imagens_originais/`; em uso, `app/assets/icon/icon.png`.
