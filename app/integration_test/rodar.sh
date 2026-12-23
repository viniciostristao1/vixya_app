#!/usr/bin/env bash
# Chamado pela CI com o emulador já ligado.
set -uo pipefail
python3 app/integration_test/anfitriao.py midia saida &
anfitriao=$!
adb logcat -c
adb shell settings put global hide_error_dialogs 1 # o emulador é lento, e o aviso do sistema taparia as fotos
(cd app && flutter test integration_test -d emulator-5554 --reporter expanded 2>&1) | tee saida/teste.log
resultado=${PIPESTATUS[0]}
adb logcat -d -v time '*:W' | tail -4000 > saida/logcat.txt
python3 app/integration_test/conferir.py saida | tee saida/medidas.txt
kill "$anfitriao"
exit "$resultado"
