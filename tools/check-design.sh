#!/usr/bin/env bash
set -uo pipefail
cd "${1:-$(dirname "$0")/..}" || exit 2
[ -d flutter/lib ] || { echo "::error::No flutter/lib in $PWD."; exit 2; }
status=0
no() {
  local why="$1" pattern="$2" hits
  shift 2
  hits=$(git grep -nIP "$pattern" -- "$@")
  case $? in
    0) echo "$hits"; echo "::error::$why"; status=1 ;;
    1) ;;
    *) echo "::error::git grep failed for: $pattern"; exit 2 ;;
  esac
}
app=('flutter/lib/*.dart' ':!flutter/lib/ui/theme.dart')
no 'A corner radius is a number: use Radii (flutter/lib/ui/theme.dart).' '^(?!\s*//).*(Radius|BorderRadius)\.circular\(\s*[0-9]' "${app[@]}"
no 'A text size is a number: use the type styles (flutter/lib/ui/theme.dart).' '^(?!\s*//).*\bfontSize:\s*[0-9]' "${app[@]}"
no 'A Material color: use the palette (flutter/lib/ui/theme.dart).' '^(?!\s*//).*\bColors\.(?!transparent\b)[a-z]' "${app[@]}"
no 'An em dash: rewrite the sentence.' '\x{2014}' flutter/lib flutter/test flutter/ios flutter/android tools .github README.md
exit "$status"
