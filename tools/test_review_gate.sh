#!/usr/bin/env bash
set -uo pipefail
repo="$(git rev-parse --show-toplevel)"
gate="$repo/tools/review-gate.sh"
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
  shift 2
  out="$("$gate" "$@" 2>&1)"; code=$?
  case "$want:$code" in green:0 | review:1) ;; *) out="exit $code: $out" ;; esac
  if [ "${out%%:*}" = "$want" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: want $want, got $out"; fails=$((fails + 1))
  fi
  git reset -q --hard origin/main && git clean -qfd
}
pr() { git add -A && git commit -qm pr && git branch -qf pr && git reset -q --hard origin/main; }

expect "no change is green" green
echo b >>flutter/lib/cardio/cardio_screen.dart; expect "screen code is green" green
echo b >>flutter/lib/app/log_file_test_helper.dart; expect "a file that only starts like a protected one is green" green
echo b >>flutter/lib/app/log_file.dart; expect "a protected file needs review" review
echo b >supabase/migrations/2.sql; expect "a new file in a protected folder needs review" review
git mv supabase/migrations/1.sql flutter/lib/cardio/1.sql; git commit -qm move; expect "moving a file out of a protected folder needs review" review
git rm -q flutter/lib/app/log_file.dart; expect "deleting a protected file needs review" review
echo b >"supabase/migrations/99 é.sql"; expect "a non-ASCII name in a protected folder needs review" review
echo b >"supabase/migrations/a	tab.sql"; expect "a tab in a protected name needs review" review
echo b >"supabase/migrations/a
newline.sql"; expect "a newline in a protected name needs review" review
echo b >"supabase/migrations/99 é.sql"; git add -A; git commit -qm c; expect "a committed non-ASCII protected name needs review" review
echo b >>flutter/lib/cardio/cardio_screen.dart; pr; expect "--head with screen code is green" green --head pr
echo b >"supabase/migrations/a
b é.sql"; pr; expect "--head with an odd protected name needs review" review --head pr
echo b >>flutter/lib/cardio/cardio_screen.dart; pr; echo b >supabase/migrations/2.sql; expect "--head ignores the worktree" green --head pr
expect "an unknown --head needs review" review --head nope
echo b >>flutter/lib/cardio/cardio_screen.dart; pr; tree="$(git rev-parse pr:flutter/lib/cardio)"; mv ".git/objects/${tree:0:2}/${tree:2}" "$tmp/tree"
"$gate" --head pr >/dev/null 2>&1; [ $? -eq 2 ] && echo "ok   a failing diff is an error, not green" || { echo "FAIL a failing diff"; fails=$((fails + 1)); }
mv "$tmp/tree" ".git/objects/${tree:0:2}/${tree:2}"
: >.github/protected-paths; git commit -qam unprotect; echo b >>flutter/lib/app/log_file.dart; expect "emptying the list on the branch still needs review" review
git rm -q .github/protected-paths; git commit -qm drop; git update-ref refs/remotes/origin/main HEAD; echo b >>flutter/lib/cardio/cardio_screen.dart; expect "no list anywhere needs review" review
"$gate" --base nope >/dev/null 2>&1; [ $? -eq 1 ] && echo "ok   an unknown base needs review" || { echo "FAIL an unknown base"; fails=$((fails + 1)); }
"$gate" --bogus >/dev/null 2>&1; [ $? -eq 2 ] && echo "ok   a bad flag is a usage error" || { echo "FAIL a bad flag"; fails=$((fails + 1)); }

wf="$tmp/wf"; mkdir -p "$wf/bin" && cd "$wf"
git init -q --bare remote.git && git clone -q remote.git ci 2>/dev/null && cd ci
git config user.email t@t && git config user.name t
mkdir -p tools .github && cp "$gate" tools/ && echo supabase/ >.github/protected-paths
git add -A && git commit -qm base && git push -q origin HEAD:main
echo b >screen.dart && git add -A && git commit -qm pr && git push -q origin HEAD:pr
printf '#!/bin/sh\necho "$*" >>"%s/gh.log"\n' "$wf" >"$wf/bin/gh" && chmod +x "$wf/bin/gh"
sed -n '/^        run: |$/,$p' "$repo/.github/workflows/review-gate.yml" | tail -n +2 | sed 's/^          //' >"$wf/run.sh"
PATH="$wf/bin:$PATH" REPO=o/r BASE="$(git rev-parse HEAD^)" HEAD="$(git rev-parse HEAD)" OLD_BASE= bash -e "$wf/run.sh" >/dev/null 2>&1
grep -q "state=success.*description=green:" "$wf/gh.log" && echo "ok   the workflow judges a PR whose refs/pull/<n>/head is not on the remote yet" ||
  { echo "FAIL the workflow before refs/pull/<n>/head exists: $(cat "$wf/gh.log" 2>&1)"; fails=$((fails + 1)); }

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
