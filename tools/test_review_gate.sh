#!/usr/bin/env bash
set -uo pipefail
gate="$(git rev-parse --show-toplevel)/tools/review-gate.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0

cd "$tmp"
git init -q -b main . && git config user.email t@t && git config user.name t
mkdir -p .github supabase/migrations flutter/lib/cardio flutter/lib/app
printf '.github/protected-paths\nsupabase/migrations/\nflutter/lib/app/log_file.dart\n' >.github/protected-paths
echo a >supabase/migrations/1.sql
echo a >flutter/lib/app/log_file.dart
echo a >flutter/lib/app/log_file_test_helper.dart
echo a >flutter/lib/cardio/cardio_screen.dart
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD

expect() {
  local name="$1" want="$2" out code
  out="$("$gate" 2>&1)"; code=$?
  case "$want:$code" in green:0 | review:1) ;; *) out="exit $code: $out" ;; esac
  if [ "${out%%:*}" = "$want" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: want $want, got $out"; fails=$((fails + 1))
  fi
  git reset -q --hard origin/main && git clean -qfd
}

expect "no change is green" green
echo b >>flutter/lib/cardio/cardio_screen.dart; expect "screen code is green" green
echo b >>flutter/lib/app/log_file_test_helper.dart; expect "a file that only starts like a protected one is green" green
echo b >>flutter/lib/app/log_file.dart; expect "a protected file needs review" review
echo b >supabase/migrations/2.sql; expect "a new file in a protected folder needs review" review
git mv supabase/migrations/1.sql flutter/lib/cardio/1.sql; git commit -qm move; expect "moving a file out of a protected folder needs review" review
git rm -q flutter/lib/app/log_file.dart; expect "deleting a protected file needs review" review
: >.github/protected-paths; git commit -qam unprotect; echo b >>flutter/lib/app/log_file.dart; expect "emptying the list on the branch still needs review" review
git rm -q .github/protected-paths; git commit -qm drop; git update-ref refs/remotes/origin/main HEAD; echo b >>flutter/lib/cardio/cardio_screen.dart; expect "no list anywhere needs review" review
"$gate" --base nope >/dev/null 2>&1; [ $? -eq 1 ] && echo "ok   an unknown base needs review" || { echo "FAIL an unknown base"; fails=$((fails + 1)); }
"$gate" --bogus >/dev/null 2>&1; [ $? -eq 2 ] && echo "ok   a bad flag is a usage error" || { echo "FAIL a bad flag"; fails=$((fails + 1)); }

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
