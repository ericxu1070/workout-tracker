#!/usr/bin/env bash
set -euo pipefail
app="$(cd "$(dirname "$0")/../flutter/build/app" && pwd)"
manifest="${1:-$app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml}"
usage="${2:-$app/outputs/mapping/release/usage.txt}"
adr=docs/adr/0104-release-builds-keep-component-registrars.md
if [ ! -s "$usage" ]; then
  echo "::error::$usage is missing or empty: build the release APK first (tools/playtest-apk.sh release)."
  exit 1
fi
registrars=$(sed -n 's/.*android:name="com\.google\.firebase\.components:\([^"]*\)".*/\1/p' "$manifest")
if [ -z "$registrars" ]; then
  echo "::error::No component registrars in $manifest: build the release APK first (tools/playtest-apk.sh release)."
  exit 1
fi
status=0
for r in $registrars; do
  if grep -qxF "$r" "$usage"; then
    echo "::error::R8 removed $r, so ML Kit cannot load it and the scanner cannot start ($adr)."
    status=1
  elif awk -v c="$r:" '$0 == c { f = 1; next } /^[^ ]/ { f = 0 } f && /<init>\(\)/ { hit = 1 } END { exit !hit }' "$usage"; then
    echo "::error::R8 removed the constructor of $r, so ML Kit cannot load it and the scanner cannot start ($adr)."
    status=1
  else
    echo "kept: $r"
  fi
done
exit "$status"
