# Vixya App

App Android (Flutter) do **Vixya**, que faz vídeos curtos de divulgação de aplicativos: ele grava a tela do seu app, a IA olha as telas e
escreve o roteiro, o servidor monta o vídeo, e você vê a prévia, mexe nas cenas ou finaliza e compartilha, já com o texto do post. E corta qualquer vídeo do celular, sem
enviar nada: tira pedaços, junta, deixa em pé, põe título e divide em partes para o Status.

- **Baixar:** [`app-release.apk`](https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk) (instalar por cima da versão anterior).
- **Para mexer no código, comece por [`AGENTS.md`](AGENTS.md).** O que mudou em cada versão: [`ATUALIZACOES.md`](ATUALIZACOES.md).
- **Verificar:** `cd app && flutter pub get && flutter analyze lib test && flutter test`. O APK sai só pela CI.
