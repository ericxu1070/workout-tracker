#!/usr/bin/env bash
# Format, analyze, the design check, then tests: those at the paths given
# (from the repo root or from flutter/), all of them with none.
# Prints a line per passed step, and the output of a step only when it fails.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd) || exit 2
tests=()
for path in "$@"; do
  path=${path#"$root"/}
  path=${path#./}
  path=${path#flutter/}
  [ -e "$root/flutter/$path" ] || { echo "No such test path: $path"; exit 2; }
  tests+=("$path")
done
cd "$root/flutter" || exit 2
log=$(mktemp) || exit 2
trap 'rm -f "$log"' EXIT
failed=0

step() {
  local name=$1
  shift
  if "$@" >"$log" 2>&1; then
    echo "ok    $name"
  else
    echo "FAIL  $name: $*"
    cat "$log"
    failed=1
  fi
}

step packages flutter pub get
step format dart format --output=none --set-exit-if-changed lib test
step analyze flutter analyze --no-pub
step design ../tools/check-design.sh
# The guard keeps an empty list from being an error in the bash 3.2 of macOS.
step "tests ${*:-(all)}" flutter test --no-pub -r failures-only ${tests[@]+"${tests[@]}"}
exit "$failed"
