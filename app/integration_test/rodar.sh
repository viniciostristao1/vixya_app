#!/usr/bin/env bash
# Chamado pela CI com o emulador já ligado. Duas partes, em máquinas diferentes: "corte" e "gravar".
set -uo pipefail
parte=$1
if [ "$parte" = corte ]; then arquivos=(integration_test/telas_test.dart integration_test/motor_test.dart)
else arquivos=(integration_test/gravar_test.dart); fi
python3 app/integration_test/anfitriao.py midia saida &
anfitriao=$!
adb logcat -c
adb logcat -G 16M
adb shell settings put global hide_error_dialogs 1 # o emulador é lento, e o aviso do sistema taparia as fotos
(cd app && flutter test "${arquivos[@]}" -d emulator-5554 --reporter expanded 2>&1) | tee saida/teste.log
resultado=${PIPESTATUS[0]}
adb shell "rm -rf /sdcard/Movies/Vixya /sdcard/DCIM/Vixya /sdcard/Pictures/Vixya"
adb shell content delete --uri content://media/external/video/media --where "\"relative_path LIKE '%Vixya%'\""
bash app/integration_test/fumaca.sh "$parte" 2>&1 | tee saida/release.log || resultado=1
adb logcat -d -v time '*:W' > saida/logcat.txt
python3 app/integration_test/conferir.py saida | tee saida/medidas.txt
kill "$anfitriao"
exit "$resultado"
