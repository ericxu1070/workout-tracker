#!/usr/bin/env bash
set -uo pipefail

input="$(cat)"
cmd="$(jq -r '.tool_input.command // empty' <<<"$input")"
seg="$(sed -E 's/&&|\|\||[;|&(){}]/\n/g' <<<"$cmd" | grep -E '^[[:space:]]*git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+push([[:space:]]|$)' | head -1)"
[ -n "$seg" ] || exit 0
grep -qE -- '--delete|--dry-run|(^|[[:space:]])-n([[:space:]]|$)' <<<"$seg" && exit 0

cwd="$(jq -r '.cwd // empty' <<<"$input")"
cd "${cwd:-.}" 2>/dev/null || exit 0
dir="$(sed -nE 's/.*git[[:space:]]+-C[[:space:]]+([^[:space:]]+)[[:space:]]+push.*/\1/p' <<<"$seg")"
[ -n "$dir" ] && { cd "$dir" 2>/dev/null || exit 0; }
top="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
cd "$top"
[ -f flutter/pubspec.yaml ] && [ -f tools/cutover.sh ] || exit 0

block() { echo "pre-push check: $*" >&2; exit 2; }

base="" best=""
for b in kotlintodart main; do
  git rev-parse -q --verify "origin/$b" >/dev/null || continue
  n="$(git rev-list --count "origin/$b..HEAD")"
  if [ -z "$best" ] || [ "$n" -lt "$best" ]; then base="$b" best="$n"; fi
done
[ -n "$base" ] || exit 0
timeout 30 git fetch -q origin "$base" 2>/dev/null

changed="$(git diff --name-only --diff-filter=d "origin/$base...HEAD")"
grep -q '^flutter/' <<<"$changed" || exit 0

if ! git merge-base --is-ancestor "origin/$base" HEAD && ! git diff --quiet "HEAD...origin/$base" -- flutter; then
  block "origin/$base has Flutter changes this branch lacks, and CI tests the branch merged into it. Run \`git merge origin/$base\`, fix what breaks, then push again."
fi

dart_files="$(grep -E '^flutter/(lib|test|tool)/.*\.dart$' <<<"$changed" | sed 's#^flutter/##')"
tests="$(grep -E '^flutter/test/.*_test\.dart$' <<<"$changed" | sed 's#^flutter/##')"
cd flutter

if [ -n "$dart_files" ]; then
  mapfile -t files <<<"$dart_files"
  out="$(dart format --output=none --set-exit-if-changed "${files[@]}" 2>&1)" ||
    block "dart format would change files, and CI's Formatted step fails on that. Run \`cd flutter && dart format lib test tool\`, commit, then push again.
$out"
fi

[ -n "$tests" ] || exit 0
budget="${PRE_PUSH_TEST_SECONDS:-480}"
mapfile -t files <<<"$tests"
out="$(timeout "$budget" flutter test --reporter compact "${files[@]}" 2>&1)"
status=$?
if [ "$status" -eq 124 ]; then
  jq -n --arg m "pre-push check: the changed Flutter tests did not finish in ${budget} s, so the push goes ahead untested. Run them yourself: cd flutter && flutter test ${files[*]}" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", additionalContext: $m}}'
  exit 0
fi
[ "$status" -eq 0 ] || block "changed Flutter tests fail locally, so CI would fail too. Fix them, then push again.
$(tail -40 <<<"$out")"
exit 0
