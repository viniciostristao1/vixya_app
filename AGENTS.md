# AGENTS.md — Vixya App (Flutter)

O app Android do **Vixya**. Faz duas coisas: pede ao servidor vídeos curtos de divulgação (grava a tela ou escolhe a mídia, mostra a prévia, entrega o vídeo) e
**corta qualquer vídeo no próprio celular**, sem servidor. **As regras completas, o estado e as armadilhas dos dois repositórios estão em `/root/vixya/AGENTS.md`: ler primeiro.**
Aqui fica só o que é próprio do app.
Este repositório é **público**: nada de chave, senha, dado pessoal ou detalhe do servidor em arquivo ou commit.

## 0. Ordem de leitura e skills
1. `/root/vixya/AGENTS.md` (§0 a §8).
2. Este arquivo. [`PROTOCOLO_VPS.md`](PROTOCOLO_VPS.md) antes de rodar o `analyze`.
3. [`ATUALIZACOES.md`](ATUALIZACOES.md): o que cada versão trouxe para quem usa.

| Skill | Por que existe | Quando usar | Como operar | Fonte da verdade |
|---|---|---|---|---|
| [`publicar-vixya-app`](.claude/skills/publicar-vixya-app/SKILL.md) | O push em `app/**` já publica, e a versão mora em dois lugares | Ao terminar uma mudança no app ("publica", "manda o APK") | `analyze` e testes → Android emulado, se mexeu no corte → versão → push → `scripts/conferir_release.sh` → link | §3 a §5 |

## 1. Regras de ouro
- **O robô do trading, que divide a VPS, vem primeiro:** nada em `/root/trading*`, e o APK sai só pela CI, porque compilar aqui derruba a máquina.
- **Cortar vídeo é trabalho do celular, nunca da VPS.** Ela tem 1 processador e divide a máquina com o robô; o celular tem peça própria para isso.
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
- `android/` não é versionado: `app/nativo/preparar_android.sh` o gera na nuvem e põe nele o que é nosso (permissões, "Compartilhar", os `.kt` e o ícone do aviso). As duas CIs usam o mesmo.
- `record` a partir da 7.1.1: versões antigas quebram o build. Mapa `const` com chave `double` não compila: usar `static final`.
- `AnimationController` se cria no `initState`: `late` com valor só nasce no uso, e o primeiro uso pode ser o `dispose`, que quebra.

**O corte no celular** (`app/lib/corte/`; as telas são `cut_*.dart` e `scene_screen.dart`):
- `projeto.dart` é só conta, sem Android: pedaços, formato, enquadramento. Cada ação devolve outro projeto, e desfazer é voltar ao anterior.
- `motor.dart` é a única porta para o `pro_video_editor` (Media3, do Android). Versão presa no `pubspec`: ele muda toda semana.
- Vídeo é lido no lugar em que está (`content://`), sem copiar. Só o que vai ao servidor vira arquivo.
- `moldura.dart` desenha o fundo desfocado e o título: o mesmo desenho na tela e no arquivo salvo.
- **As sete ferramentas do `cut_screen.dart` ficam sempre à vista,** em duas fileiras fixas, no lugar de uma barra que deslizava (escolha do dono, 24/12/2026). A que ainda não serve fica apagada
  e explica no toque. Ferramenta nova entra na fileira de baixo. A tela não vira: deitada, o vídeo some e os botões não cabem.
- **Cada regra do `motor.dart` veio de um defeito visto no Android:** composição deixa quadros pretos no fim (por isso o segundo passo); som do YouTube é Opus, que o WhatsApp
  não toca (vai como trilha, para sair em AAC); nem todo aparelho monta em Full HD em pé (tenta de novo menor).

**Gravar a tela e avisar** (`app/nativo/`; do lado de cá, `celular.dart` e `gravar_sheet.dart`):
- Dois usos do mesmo gravador. "Gravar agora", no novo vídeo, abre o app da pessoa e vai **sem som**: o servidor joga fora o som da gravação, porque a voz e a música entram lá. "Gravar a tela",
  na aba Cortar, vale para qualquer coisa, com som, e grava **direto na galeria** (uma hora de vídeo não cabe duas vezes no celular).
- `Gravador.kt` é o serviço e a imagem; `Filme.kt`, o arquivo (codificador e juntador do Android, sem biblioteca); `Som.kt`, o som do aparelho somado ao microfone. Para quando a pessoa volta ao
  Vixya, toca no aviso, o Android encerra ou o espaço acaba.
- O Android pede a permissão a cada gravação e, desde o 14, só deixa criar **uma** tela por permissão: ela é a última coisa a ligar.
- `Projeto.daTela` tira a abertura do outro app e os 2 s da volta, sem apagar nada: em "Aparar" as pontas voltam.
- **Chamadas (WhatsApp, telefone):** o Android não entrega a voz da chamada a app nenhum e cala o microfone dos outros. Pela
  [regra dele](https://developer.android.com/media/platform/sharing-audio-input), só ouve quem está ligado em Acessibilidade: é para isso que existe o serviço `Chamadas`, que não lê nada. A voz do outro
  lado entra pelo viva-voz. Se o microfone ficou mudo, o app diz (`calado`) e mostra o ajuste.
- `Vigia.kt` pergunta pelo vídeo ao servidor a cada 5 s, com um aviso fixo (exigência do Android) e o processador acordado, por no máximo 40 min. Não há Firebase. Quando o pedido foi para o
  Claude, `espera` ("estado/versão") diz o que ainda não é resposta.
- Todo ano o Android muda essas regras: o teste na nuvem roda no 14 e no 16.

## 3. Verificação local
```bash
cd /root/vixya_app/app && /root/flutter/bin/flutter pub get && /root/flutter/bin/flutter analyze lib test   # "No issues found!"
/root/flutter/bin/flutter test --concurrency=1       # contas do corte, cenas, telas nas três línguas, dados salvos
python3 /root/vixya/scripts/guarda_docs.py           # docs e versão dos dois repositórios
```
- **Android de verdade, na nuvem:** push num ramo `teste/*` roda `.github/workflows/testar-no-android.yml` (~20 min, não mexe no APK publicado): corta vídeos num Android
  emulado, recebe um "Compartilhar", salva na galeria, grava outro app, envia e espera o aviso. **Obrigatório se mexeu em `corte/`, `celular.dart` ou `nativo/`.** São quatro partes ao
  mesmo tempo (Android 14 e 16; "corte" e "gravar"), e os artefatos `android-*` trazem as medidas, os quadros e as fotos da tela: olhar, porque foi olhando que se acharam os quadros pretos.
  O teste usa um código de acesso falso de propósito: se o servidor de mentira não responde, o app procura o endereço de verdade, e o envio iria parar lá (aconteceu em 24/12/2026).
- **Ver as telas sem celular:** `TELAS=<pasta> CAPAS=<pasta> flutter test` grava cada uma como imagem crua (`nome.LARGURAxALTURA.rgba`, converter com PIL).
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
- **Abas:** Apps (o próximo passo e um cartão por app do dono; dentro, os vídeos dele e o que o Vixya sabe), Cortar, Vídeos (todos, com filtro) e Ajustes.
- **Caminho de um vídeo:** Novo vídeo (frase e mídia; a tela pode ser gravada ali mesmo, e a gravação é aparada e reduzida no celular antes de subir) → roteiro (o servidor escreve; se
  não puder, "Falta o roteiro" copia o pedido para o Claude) → prévia → finalizar, editar as cenas ou pedir mudança → salvar ou compartilhar, com o texto do post.
- **Cortar:** qualquer vídeo do celular, ou uma gravação da tela feita ali mesmo. Fita debaixo da agulha; começar, terminar, dividir, apagar, puxar as pontas; formato, título, velocidade, som, juntar, ordem, foto; salvar
  inteiro ou em partes de 30, 60 ou 90 s, no álbum Vixya da galeria.
- **Compartilhar → Vixya:** vídeo e foto de qualquer app. O app pergunta se é para cortar ou para virar vídeo de um dos apps.
- **Guardado no aparelho** (`app/lib/store.dart`): apps, ideias já usadas, o jeito preferido, capas, os vídeos finais (baixados sozinhos), o último corte e, até o vídeo acabar, uma
  cópia do que foi mandado (é ela que dá imagem ao editor de cenas). As chaves antigas continuam valendo.
- **Ícone:** `app/assets/icon/icon.png` (inteiro) e `icon_fg.png` (camada da frente). Fontes Figtree e Fraunces, livres (OFL). Logos antigos em `docs/imagens_originais/`.
- **Ícones dos apps do dono** (`app/assets/apps/`): só de apps cujo repositório já é público.
