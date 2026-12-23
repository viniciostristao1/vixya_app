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

# Gravar a tela, com a pergunta do Android de verdade. Aqui se toca pelo texto.
pedir() { curl -s "$pc/$1?$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$2")"; echo; }
adb shell am force-stop com.vinyapps.vixya_app
adb shell monkey -p com.vinyapps.vixya_app -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 10
pedir tocar 'Fazer um vídeo sem app'
pedir tocar 'Gravar agora'
sleep 4
pedir foto release4_qual_app
pedir tocar 'Procurar app'
adb shell input text sett
sleep 2
pedir tocar 'Settings'
sleep 2
pedir tocar 'Começar a gravar'
sleep 5
pedir foto release5_pergunta
pedir tocar 'Start now|Start|Start recording'
sleep 8
pedir foto release6_gravando
adb shell am start -n com.vinyapps.vixya_app/.MainActivity
sleep 8
pedir foto release7_gravou
pedir tem 'Aparar a gravação' | tee saida/release_gravou.txt
grep -q '^ok' saida/release_gravou.txt
echo "release: ok"
