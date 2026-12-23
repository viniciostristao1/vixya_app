# PROTOCOLO_VPS.md — verificar o app sem derrubar a VPS

A VPS tem 3,9 GB de RAM e 1 vCPU, divididos com outros sistemas do dono. O protocolo completo está em `/root/vixya/PROTOCOLO_VPS.md`; para o app
basta isto:

- Antes: `free -h` com ~2 GB em "available" e nenhum `flutter`, `dart` ou `ffmpeg` rodando.
- Um comando por vez, em `app/`: `flutter pub get`, `flutter analyze lib test`, `flutter test --concurrency=1`. Em sessão longa, em segundo plano com log e com `timeout`.
- **Nunca `flutter build apk` ou `appbundle` aqui.** O APK sai só pela CI.
- Faltou memória: parar e contar ao dono antes de tentar de novo.
