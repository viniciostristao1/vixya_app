#!/bin/bash
# Espera a CI do app e prova que o APK do link fixo é a versão deste repositório. Só lê.
#
#   scripts/conferir_release.sh      # ~8 min logo depois do push; ~1 min se já terminou
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=viniciostristao1/vixya_app
LINK=https://github.com/$REPO/releases/download/latest/app-release.apk
VERSAO=$(sed -n 's/^version: *\([0-9.]*\)+.*/\1/p' app/pubspec.yaml)
MUDANCA=$(git log -1 --format=%H -- app .github/workflows/build-apk.yml)

read -r ID SHA < <(gh run list -R $REPO -w build-apk.yml -L 1 --json databaseId,headSha -q '.[0] | "\(.databaseId) \(.headSha)"')
git merge-base --is-ancestor "$MUDANCA" "$SHA" 2>/dev/null || {
  echo "A última CI não inclui a última mudança do app (${MUDANCA:0:7}). O push foi feito?"; exit 1; }
gh run watch -R $REPO "$ID" --exit-status --interval 20 > /dev/null || {
  echo "CI vermelha: gh run view -R $REPO $ID --log-failed"; exit 1; }
echo "ok  CI verde (${SHA:0:7})"

APK=$(mktemp --suffix=.apk); trap 'rm -f "$APK"' EXIT
curl -sSfL -m 300 -o "$APK" "$LINK"
python3 -I - "$APK" "$VERSAO" <<'PY'
import sys, zipfile
apk, versao = sys.argv[1:]
z = zipfile.ZipFile(apk)
manifesto = z.read("AndroidManifest.xml")
tem = lambda s: s.encode("utf-16-le") in manifesto or s.encode() in manifesto
falhas = [m for ok, m in (
    (z.testzip() is None, "APK corrompido"),
    (tem(versao), f"o APK do link não é a versão {versao}"),
    (tem("android.permission.INTERNET"), "APK sem a permissão de internet"),
) if not ok]
print("\n".join(falhas) or f"ok  APK do link é a v{versao}, íntegro e com internet")
sys.exit(bool(falhas))
PY
echo "$LINK"
