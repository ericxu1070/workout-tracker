#!/usr/bin/env bash
set -uo pipefail
tier="$(git rev-parse --show-toplevel)/tools/tier.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0

cd "$tmp"
git init -q -b main . && git config user.email t@t && git config user.name t
mkdir -p flutter/lib/cardio flutter/lib/ui
widget="import 'package:flutter/widgets.dart';"
echo "$widget" >flutter/lib/cardio/cardio_screen.dart
echo "$widget" >flutter/lib/cardio/week_bars.dart
echo "$widget" >flutter/lib/ui/theme.dart
echo "int x = 1;" >flutter/lib/cardio/cardio_math.dart
echo "name: repsilon" >flutter/pubspec.yaml
git add -A && git commit -qm base && git update-ref refs/remotes/origin/kotlintodart HEAD

expect() {
  local name="$1" want="$2" out code
  out="$("$tier" 2>&1)"; code=$?
  case "$want:$code" in quick:0 | normal:1) ;; *) out="exit $code: $out" ;; esac
  if [ "${out%%:*}" = "$want" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: want $want, got $out"; fails=$((fails + 1))
  fi
  git checkout -q . && git clean -qfd
}

expect "no change is normal" normal
echo "$widget // a" >>flutter/lib/cardio/cardio_screen.dart; expect "one screen file is quick" quick
echo "$widget // a" >>flutter/lib/cardio/cardio_screen.dart; mkdir -p flutter/test/cardio/goldens; echo x >flutter/test/cardio/goldens/c.png; echo "$widget // b" >>flutter/lib/cardio/week_bars.dart; expect "two widget files and a golden are quick" quick
echo "$widget // a" >>flutter/lib/ui/theme.dart; expect "the theme is normal" normal
echo "int x = 2;" >flutter/lib/cardio/cardio_math.dart; expect "math with no widgets is normal" normal
echo "version: 2" >>flutter/pubspec.yaml; expect "pubspec is normal" normal
echo "$widget" >flutter/lib/cardio/new_a.dart; echo "$widget" >flutter/lib/cardio/new_b.dart; echo "$widget //" >>flutter/lib/cardio/week_bars.dart; expect "three files are normal" normal
echo "$widget // a" >>flutter/lib/cardio/cardio_screen.dart; git commit -qam one; echo "$widget // b" >>flutter/lib/cardio/week_bars.dart; expect "a committed tweak counts" quick
git reset -q --hard origin/kotlintodart

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
