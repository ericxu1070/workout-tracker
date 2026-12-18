#!/usr/bin/env bash
set -uo pipefail
top="$(git rev-parse --show-toplevel)"
hook="$top/.claude/hooks/pre-push-checks.sh"
tmp="$(mktemp -d)"
fails=0
trees=()
cleanup() { for t in "${trees[@]}"; do git -C "$top" worktree remove --force "$t" >/dev/null 2>&1; done; rm -rf "$tmp"; }
trap cleanup EXIT

tree() {
  wt="$tmp/$1"
  git -C "$top" worktree add -q --detach "$wt" "$2" && trees+=("$wt")
}
run() {
  jq -n --arg c "$2" --arg d "$1" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | "$hook" >"$tmp/out" 2>&1
}
expect() {
  local name="$1" want="$2" got="$3" grep_for="${4:-}"
  if [ "$got" -ne "$want" ] || { [ -n "$grep_for" ] && ! grep -q "$grep_for" "$tmp/out"; }; then
    echo "FAIL $name: exit $got, want $want${grep_for:+ and \"$grep_for\"}"; sed 's/^/  /' "$tmp/out" | tail -15; fails=$((fails + 1))
  else
    echo "ok   $name"
  fi
}

run "$top" "git status"; expect "a command that is not a push passes" 0 $?
run "$top" "git push --dry-run origin HEAD"; expect "a dry run is not checked" 0 $?
run "$top" "git commit -m 'then git push it'"; expect "a commit message that names git push is not checked" 0 $?

tree clean HEAD; clean="$wt"
run "$clean" "git push -u origin HEAD"; expect "this branch pushes" 0 $?

base="$(git -C "$top" merge-base HEAD origin/kotlintodart)"
old="$(git -C "$top" rev-list -n1 "$base" -- flutter/lib | xargs -I{} git -C "$top" rev-parse {}~1)"
tree stale "$old"; stale="$wt"
echo "class Probe {}" >"$stale/flutter/lib/zz_probe.dart"
git -C "$stale" add -A && git -C "$stale" commit -qm probe
run "$stale" "cd $stale && git push origin HEAD"; expect "a branch behind the base's Flutter changes is stopped" 2 $? "git merge origin/kotlintodart"
run "$stale" "git push -u origin HEAD 2>&1 | tail -n 3"; expect "a push piped into tail -n is still checked" 2 $? "git merge origin/kotlintodart"

tree fmt HEAD; fmt="$wt"
printf 'class   Probe{int x=1;}\n' >"$fmt/flutter/lib/zz_probe.dart"
git -C "$fmt" add -A && git -C "$fmt" commit -qm probe
run "$fmt" "git push origin HEAD"; expect "an unformatted Dart file is stopped" 2 $? "dart format"

tree red HEAD; red="$wt"
printf "import 'package:flutter_test/flutter_test.dart';\n\nvoid main() {\n  test('probe', () => expect(1, 2));\n}\n" >"$red/flutter/test/zz_probe_test.dart"
git -C "$red" add -A && git -C "$red" commit -qm probe
(cd "$red/flutter" && flutter pub get >/dev/null 2>&1)
run "$red" "git -C $red push origin HEAD"; expect "a failing changed test is stopped" 2 $? "fail locally"

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
