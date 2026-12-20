#!/usr/bin/env bash
set -euo pipefail
mode="${1:-profile}"
case "$mode" in debug | profile | release) ;; *) echo "usage: tools/playtest-apk.sh [debug|profile|release]" >&2; exit 2 ;; esac
cd "$(dirname "$0")/../flutter"
flutter build apk "--$mode" --android-project-arg=gzclpPlaytest=1
apk="$(pwd)/build/app/outputs/flutter-apk/app-$mode.apk"
tools="$(ls -d "${ANDROID_HOME:-$HOME/Android/Sdk}"/build-tools/* | sort -V | tail -1)"
package="$("$tools/aapt2" dump badging "$apk" | sed -n "s/^package: name='\([^']*\)'.*/\1/p")"
if [ "$package" != dev.gzclp.tracker.playtest ]; then
  echo "$apk is $package, not dev.gzclp.tracker.playtest: do not install it" >&2
  exit 1
fi
echo "$apk is dev.gzclp.tracker.playtest"
