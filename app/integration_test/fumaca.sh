#!/usr/bin/env bash
# O APK como sai para o dono: em modo release o Android tira o código que parece não usado, e o que
# funciona no teste pode cair aqui. Recebe um vídeo e salva, tocando a tela por posição (Pixel 7).
# Sem rede de propósito: o app não pode buscar dados do servidor real, e cortar não depende dele.
set -euo pipefail
pc=http://localhost:8123
adb uninstall com.vinyapps.vixya_app >/dev/null 2>&1 || true
adb install app/build/app/outputs/flutter-apk/app-release.apk
adb shell svc wifi disable
adb shell svc data disable
curl -s "$pc/compartilhar?baixado.mp4"
sleep 15
curl -s "$pc/foto?release1_recebeu"
adb shell input tap 400 2041 # Cortar um vídeo
sleep 15
curl -s "$pc/foto?release2_cortador"
adb shell input swipe 850 1718 700 1718 400 # anda um pouco com a fita
sleep 3
adb shell input tap 929 2042 # Termina aqui: um corte curto, que o emulador monta depressa
sleep 2
adb shell input tap 910 209 # Salvar
sleep 4
adb shell input tap 540 2217 # Salvar na galeria
for _ in $(seq 1 40); do
  sleep 6
  curl -s "$pc/galeria" >saida/release_galeria.txt
  grep -q 'Vixya/' saida/release_galeria.txt && break
done
curl -s "$pc/foto?release3_salvo"
cat saida/release_galeria.txt
grep -q 'Vixya/' saida/release_galeria.txt
echo "release: ok"
