# Vixya App

App Android (Flutter) do **Vixya**, que faz vídeos curtos de divulgação de aplicativos: você escolhe a gravação da tela e os prints, o Claude
escreve o roteiro, o servidor monta o vídeo, e você vê a prévia, pede mudanças ou finaliza e compartilha.

- **Baixar:** [`app-release.apk`](https://github.com/viniciostristao1/vixya_app/releases/download/latest/app-release.apk) (instalar por cima da versão anterior).
- **Para mexer no código, comece por [`AGENTS.md`](AGENTS.md).** O que mudou em cada versão: [`ATUALIZACOES.md`](ATUALIZACOES.md).
- **Verificar:** `cd app && flutter pub get && flutter analyze lib test && flutter test`. O APK sai só pela CI.
