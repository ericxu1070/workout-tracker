#!/usr/bin/env bash
set -euo pipefail
app="$(cd "$(dirname "$0")/../flutter/build/app" && pwd)"
manifest="${1:-$app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml}"
usage="${2:-$app/outputs/mapping/release/usage.txt}"
registrars=$(sed -n 's/.*android:name="com\.google\.firebase\.components:\([^"]*\)".*/\1/p' "$manifest")
if [ -z "$registrars" ]; then
  echo "::error::No component registrars in $manifest: build the release APK first (tools/playtest-apk.sh release)."
  exit 1
fi
status=0
for r in $registrars; do
  if awk -v c="$r:" '$0 == c { f = 1; next } /^[^ ]/ { f = 0 } f && /<init>\(\)/ { hit = 1 } END { exit !hit }' "$usage"; then
    echo "::error::R8 removed the constructor of $r, so ML Kit cannot load it and the scanner cannot start (docs/adr/0103-release-builds-keep-component-registrars.md)."
    status=1
  else
    echo "kept: $r"
  fi
done
exit "$status"
