#!/usr/bin/env bash
set -euo pipefail
app="$(cd "$(dirname "$0")/../flutter/build/app" && pwd)"
manifest="${1:-$app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml}"
usage="${2:-$app/outputs/mapping/release/usage.txt}"
if [ ! -s "$usage" ]; then
  echo "::error::$usage is missing or empty: build the release APK first (flutter build apk --release)."
  exit 1
fi
registrars=$(sed -n 's/.*android:name="com\.google\.firebase\.components:\([^"]*\)".*/\1/p' "$manifest")
if [ -z "$registrars" ]; then
  echo "::error::No component registrars in $manifest: build the release APK first (flutter build apk --release)."
  exit 1
fi
work="androidx.work.impl.WorkDatabase_Impl androidx.work.OverwritingInputMerger"
status=0
for r in $registrars $work; do
  if grep -qxF "$r" "$usage"; then
    echo "::error::R8 removed $r, which ML Kit loads by reflection: the app can crash at launch."
    status=1
  elif awk -v c="$r:" '$0 == c { f = 1; next } /^[^ ]/ { f = 0 } f && /<init>\(\)/ { hit = 1 } END { exit !hit }' "$usage"; then
    echo "::error::R8 removed the constructor of $r, which ML Kit loads by reflection: the app can crash at launch."
    status=1
  else
    echo "kept: $r"
  fi
done
exit "$status"
