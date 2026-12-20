#!/usr/bin/env bash
set -uo pipefail

usage="usage: tools/check.sh [--base <branch>] [--no-analyze] [test files under flutter/test ...]
Runs dart format (check only), flutter analyze and flutter test in one go and prints
one line per step plus the tail of each failure. With no test files it runs the tests
this branch changed against origin/<base> (default kotlintodart). Exit 1 if any step failed."

base=kotlintodart analyze=1 tests=()
while [ $# -gt 0 ]; do
  case "$1" in
    --base) base="$2"; shift 2 ;;
    --no-analyze) analyze=0; shift ;;
    -h|--help) echo "$usage"; exit 0 ;;
    *) tests+=("${1#flutter/}"); shift ;;
  esac
done

top="$(git rev-parse --show-toplevel)" || exit 2
cd "$top"
command -v flutter >/dev/null || eval "$(mise env -s bash)"
changed="$(git diff --name-only --diff-filter=d "$(git merge-base "origin/$base" HEAD)" -- flutter; git ls-files -mo --exclude-standard -- flutter)"
mapfile -t dart < <(grep -E '^flutter/(lib|test|tool)/.*\.dart$' <<<"$changed" | sed 's#^flutter/##' | sort -u)
[ ${#tests[@]} -gt 0 ] || mapfile -t tests < <(grep -E '^flutter/test/.*_test\.dart$' <<<"$changed" | sed 's#^flutter/##' | sort -u)
cd flutter

failed=0 log="$(mktemp)"
trap 'rm -f "$log"' EXIT
step() {
  local name="$1"; shift
  local t0=$SECONDS
  if "$@" >"$log" 2>&1; then
    echo "PASS $name ($((SECONDS - t0)) s)"
  else
    echo "FAIL $name ($((SECONDS - t0)) s)"; grep -vE '^\s*$' "$log" | tail -40 | sed 's/^/  /'; failed=1
  fi
}

if [ ${#dart[@]} -gt 0 ]; then step "format (${#dart[@]} files)" dart format --output=none --set-exit-if-changed "${dart[@]}"; else echo "SKIP format (no changed Dart files)"; fi
if [ "$analyze" = 1 ]; then step analyze flutter analyze --no-pub; fi
if [ ${#tests[@]} -gt 0 ]; then step "test (${#tests[@]} files)" flutter test --reporter failures-only "${tests[@]}"; else echo "SKIP test (no changed tests; pass test files to run some)"; fi
exit "$failed"
