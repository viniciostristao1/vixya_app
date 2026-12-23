#!/usr/bin/env bash
# Gera o android/ (não versionado) e põe nele o que é nosso. Só na nuvem: as duas CIs usam este.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter create --platforms=android --org com.vinyapps --project-name vixya_app .
git checkout -- lib pubspec.yaml
rm -f test/widget_test.dart # exemplo que o create deixa

sed -i -E 's/compileSdk *= *flutter\.compileSdkVersion/compileSdk = 36/; s/minSdk *= *flutter\.minSdkVersion/minSdk = 24/' \
  android/app/build.gradle.kts
python3 nativo/ajustar_manifesto.py android/app/src/main/AndroidManifest.xml
cp nativo/*.kt android/app/src/main/kotlin/com/vinyapps/vixya_app/
cp nativo/ic_aviso.xml android/app/src/main/res/drawable/

flutter pub get
# alguns pacotes fixam compileSdk baixo (file_picker chegou a 34): força 36 em todos
find ~/.pub-cache -type f -name build.gradle -path '*/android/*' -exec sed -i -E 's/(compileSdk(Version)?)[[:space:]]+(flutter\.compileSdkVersion|[0-9]+)/\1 36/g' {} +
find ~/.pub-cache -type f -name build.gradle.kts -path '*/android/*' -exec sed -i -E 's/(compileSdk)[[:space:]]*=[[:space:]]*(flutter\.compileSdkVersion|[0-9]+)/\1 = 36/g' {} +
dart run flutter_launcher_icons
