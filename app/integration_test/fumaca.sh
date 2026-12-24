#!/usr/bin/env bash
# O APK como sai para o dono: em modo release o Android tira o código que parece não usado, e o que
# funciona no teste pode cair aqui. "corte" recebe um vídeo e salva; "gravar" grava outro app, com a
# pergunta do Android de verdade.
# Sem rede de propósito: o app não pode buscar dados do servidor real, e cortar não depende dele.
set -euo pipefail
pc=http://localhost:8123
pedir() { curl -s "$pc/$1?$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$2")"; echo; }
toca() { # texto [x y]: pelo texto; se a tela não se deixar ler, pela posição no Pixel 7
  local r
  r=$(pedir tocar "$1")
  echo "$r"
  [[ $r == ok* ]] || [ -z "${2:-}" ] || adb shell input tap "$2" "$3"
}
adb shell cmd statusbar collapse
adb shell input keyevent HOME
adb uninstall com.vinyapps.vixya_app >/dev/null 2>&1 || true
adb install app/build/app/outputs/flutter-apk/app-release.apk
adb shell svc wifi disable
adb shell svc data disable
if [ "$1" = corte ]; then
  curl -s "$pc/compartilhar?baixado.mp4"
  sleep 15
  curl -s "$pc/foto?release1_recebeu"
  toca 'Cortar um vídeo' 400 2041
  sleep 15
  curl -s "$pc/foto?release2_cortador"
  adb shell input swipe 850 1718 700 1718 400 # anda um pouco com a fita
  sleep 3
  toca 'Termina aqui' 929 2042 # um corte curto, que o emulador monta depressa
  sleep 2
  toca 'Salvar' 910 209
  sleep 4
  toca 'Salvar na galeria' 540 2217
  for _ in $(seq 1 40); do
    sleep 6
    curl -s "$pc/galeria" >saida/release_galeria.txt
    grep -q 'Vixya/' saida/release_galeria.txt && break
  done
  curl -s "$pc/foto?release3_salvo"
  cat saida/release_galeria.txt
  grep -q 'Vixya/' saida/release_galeria.txt
else
  adb shell monkey -p com.vinyapps.vixya_app -c android.intent.category.LAUNCHER 1 >/dev/null
  sleep 10
  toca 'Fazer um vídeo sem app'
  toca 'Gravar agora'
  sleep 4
  pedir foto release4_qual_app
  toca 'Clock'
  sleep 2
  toca 'Começar a gravar'
  sleep 5
  pedir foto release5_pergunta
  toca 'Start now|Start|Start recording'
  sleep 8
  pedir foto release6_gravando
  adb shell am start -n com.vinyapps.vixya_app/.MainActivity
  sleep 8
  pedir foto release7_gravou
  pedir tem 'Aparar a gravação' | tee saida/release_gravou.txt
  grep -q '^ok' saida/release_gravou.txt
  # agora qualquer tela, com som: a pergunta do microfone e a da tela
  adb shell input keyevent BACK
  sleep 2
  toca 'Cortar'
  toca 'Gravar a tela'
  toca 'Começar a gravar'
  sleep 3
  pedir foto release8_microfone
  toca 'While using the app|Only this time'
  sleep 3
  toca 'Start now|Start|Start recording'
  sleep 8
  adb shell am start -n com.vinyapps.vixya_app/.MainActivity
  sleep 8
  pedir foto release9_com_som
  pedir tem 'Dividir' | tee saida/release_com_som.txt
  grep -q '^ok' saida/release_com_som.txt
fi
echo "release: ok"
