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
- Textos por `tr('chave')` (`app/lib/i18n.dart`): o formato obriga a escrever português, espanhol e inglês, e um teste reprova texto que sobra ou falta.
- Cores só em `app/lib/theme.dart`: verde-mata, creme e o pêssego como destaque único. Peças que se repetem, em `app/lib/widgets/pecas.dart`.
- Palavras de gente: nada de "token", "backend" ou "prompt" na tela. O que é técnico mora em Ajustes, atrás de "Avançado".
- Botão principal nunca some: apagado, ele explica no toque o que falta (`BotaoGrande`).
- Rede por `package:http` puro (`app/lib/api.dart`). Resolver endereço "na mão" já derrubou o app em rede de celular.
- Todo o render é no servidor, e o app pergunta o estado de tempos em tempos. Chamada longa presa não sobrevive à rede de celular.
- `android/` não é versionado: a CI cria, põe as permissões (internet, microfone, galeria) e força o `compileSdk` 36 nos plugins.
- `record` a partir da 7.1.1: versões antigas quebram o build. Seletor de mídia: `image_picker`; o `file_picker` duplicava os prints na galeria.
- Mapa `const` com chave `double` não compila: usar `static final`.

## 3. Verificação local
```bash
cd /root/vixya_app/app && /root/flutter/bin/flutter pub get && /root/flutter/bin/flutter analyze lib test   # "No issues found!"
/root/flutter/bin/flutter test --concurrency=1       # telas, textos e dados salvos
python3 /root/vixya/scripts/guarda_docs.py           # docs e versão dos dois repositórios
```
- **Ver as telas sem celular:** `TELAS=<pasta> flutter test test/telas_test.dart` grava cada uma como imagem crua (`nome.LARGURAxALTURA.rgba`, converter com PIL).
  Mudança grande de visual: mostrar as imagens ao dono antes de publicar.
- **App contra o servidor de verdade:** `/root/vixya/tools/contrato_app.py`, quando mexer em `api.dart` ou `store.dart`.

## 4. Versão e publicação
- **Versão em dois lugares:** `app/pubspec.yaml` (`X.Y.Z+N`, com o `N` sempre maior) e o `kVersao` em `app/lib/versao.dart`.
- **Push na `main` que toque `app/**` publica:** a CI (~8 min) roda os testes, compila, assina com a chave dos secrets e refaz o release `latest`.
- Só docs, skills ou scripts: o push não dispara nada e não pede versão.
- **Link fixo:** `https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk`

## 5. Pronto
- [ ] `analyze` e testes verdes, versão nos dois lugares, linha no `ATUALIZACOES.md`.
- [ ] `scripts/conferir_release.sh` com tudo "ok", e o link entregue ao dono.
- [ ] §7 do `/root/vixya/AGENTS.md` em dia. Nenhum segredo no diff.

## 6. Canal externo
Não se aplica. O app só fala com o servidor do Vixya (`app/lib/config.dart`).

## 7. Estado atual
Fica em `/root/vixya/AGENTS.md` §7, para não haver dois. A versão em vigor está no topo do `ATUALIZACOES.md`.

## 8. Referência
- **Abas:** Apps (um cartão por app do dono; dentro, os vídeos dele e o que o Vixya sabe), Vídeos (todos, com filtro) e Ajustes.
- **Caminho de um vídeo:** Novo vídeo (frase e mídia) → "Falta o roteiro" (copia o pedido para o Claude) → prévia → finalizar, mudar textos ou pedir mudança → salvar.
- **Guardado no aparelho** (`app/lib/store.dart`): apps, ideias já usadas, o jeito preferido, capas e os vídeos finais. As chaves antigas continuam valendo.
- **Ícone:** `app/assets/icon/icon.png` (inteiro) e `icon_fg.png` (camada da frente). Fontes Figtree e Fraunces, livres (OFL). Logos antigos em `docs/imagens_originais/`.
- **Ícones dos apps do dono** (`app/assets/apps/`): só de apps cujo repositório já é público.
