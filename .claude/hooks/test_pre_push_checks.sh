#!/usr/bin/env bash
set -uo pipefail
hook="$(cd "$(dirname "$0")" && pwd)/pre-push-checks.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
export GIT_AUTHOR_NAME=probe GIT_AUTHOR_EMAIL=probe@example.com GIT_COMMITTER_NAME=probe GIT_COMMITTER_EMAIL=probe@example.com

remote="$tmp/remote.git"
seed="$tmp/seed"
git init -q --bare -b main "$remote"
git init -q -b main "$seed"
mkdir -p "$seed/flutter/lib"
printf 'name: probe\nenvironment:\n  sdk: ^3.14.3\ndev_dependencies:\n  flutter_test:\n    sdk: flutter\n' >"$seed/flutter/pubspec.yaml"
printf 'class A {}\n' >"$seed/flutter/lib/a.dart"
git -C "$seed" add -A && git -C "$seed" commit -qm first
first="$(git -C "$seed" rev-parse HEAD)"
printf 'class C {}\n' >"$seed/flutter/lib/c.dart"
git -C "$seed" add -A && git -C "$seed" commit -qm second
git -C "$seed" remote add origin "$remote"
git -C "$seed" push -q origin main

clone() {
  wt="$tmp/$1"
  git clone -q "$remote" "$wt" && git -C "$wt" checkout -q -b "$1" "${2:-origin/main}"
}
commit() {
  git -C "$1" add -A && git -C "$1" commit -qm probe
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

clone clean; clean="$wt"
printf 'class B {}\n' >"$clean/flutter/lib/b.dart"
commit "$clean"
run "$clean" "git status"; expect "a command that is not a push passes" 0 $?
run "$clean" "git push --dry-run origin HEAD"; expect "a dry run is not checked" 0 $?
run "$clean" "git commit -m 'then git push it'"; expect "a commit message that names git push is not checked" 0 $?
run "$clean" "git push -u origin HEAD"; expect "a formatted change pushes" 0 $?

clone stale "$first"; stale="$wt"
echo "class Probe {}" >"$stale/flutter/lib/zz_probe.dart"
commit "$stale"
run "$stale" "cd $stale && git push origin HEAD"; expect "a branch behind the base's Flutter changes is stopped" 2 $? "git merge origin/main"
run "$stale" "git push -u origin HEAD 2>&1 | tail -n 3"; expect "a push piped into tail -n is still checked" 2 $? "git merge origin/main"
run "$stale" $'cat > notes.md <<\'EOF\'\nthen git push\ngit push origin HEAD\nEOF'; expect "git push in a heredoc body is not checked" 0 $?
run "$stale" $'cat <<-EOF > notes.md\n\tgit push\n\tEOF'; expect "git push in a tab-stripped heredoc body is not checked" 0 $?
run "$stale" 'echo "done; git push origin HEAD"'; expect "git push in an echoed string is not checked" 0 $?
run "$stale" 'gh pr create --body "tests pass && git push origin HEAD"'; expect "git push in a PR body is not checked" 0 $?
run "$stale" "grep -n 'x|git push origin' notes.md"; expect "git push in a grep pattern is not checked" 0 $?
run "$stale" 'echo "git push"'; expect "a quoted git push is not checked" 0 $?
run "$stale" 'gh pr create --body "run git push"'; expect "a PR body naming git push is not checked" 0 $?
run "$stale" 'grep "git push" notes.md'; expect "grep for git push is not checked" 0 $?
msg=$'git commit -m "$(cat <<\'EOF\'\nDon\'t `git push` yet; git push origin HEAD later.\nEOF\n)"'
run "$stale" "$msg"; expect "a commit message heredoc naming git push is not checked" 0 $?
run "$stale" "$msg && git push origin HEAD"; expect "a push after a commit message heredoc is checked" 2 $? "git merge origin/main"
run "$stale" 'echo "$(git push origin HEAD 2>&1 | tail -3)"'; expect "a push in a quoted command substitution is checked" 2 $? "git merge origin/main"
run "$stale" $'echo $\'a\\\'b\' && git push origin HEAD'; expect "a push after an ANSI-C quote is checked" 2 $? "git merge origin/main"
run "$stale" 'echo $((1 << 3)) && git push origin HEAD'; expect "a push after a shift is checked" 2 $? "git merge origin/main"
run "$stale" 'a=(1); echo ${#a[@]}; git push origin HEAD'; expect "a push after an array length is checked" 2 $? "git merge origin/main"
run "$stale" "bash -c 'git push origin HEAD | tail -n 3'"; expect "bash -c with a push piped into tail -n is checked" 2 $? "git merge origin/main"
run "$stale" "git push"; expect "a bare push is checked" 2 $? "git merge origin/main"
run "$stale" "git push -u origin x"; expect "a push with arguments is checked" 2 $? "git merge origin/main"
run "$stale" "FOO=1 git push origin HEAD"; expect "a push after an env assignment is checked" 2 $? "git merge origin/main"
run "$stale" "command git push origin HEAD"; expect "a push behind command is checked" 2 $? "git merge origin/main"
run "$stale" "ls; git push origin HEAD"; expect "a push after a semicolon is checked" 2 $? "git merge origin/main"
run "$tmp" "git -C $stale push origin HEAD"; expect "git -C dir push is checked" 2 $? "git merge origin/main"
run "$stale" $'cat > notes.md <<\'EOF\'\nhi\nEOF\ngit push origin HEAD'; expect "a push after a heredoc is checked" 2 $? "git merge origin/main"
run "$stale" "bash -c 'git push origin HEAD'"; expect "a push inside bash -c is checked" 2 $? "git merge origin/main"

clone fmt; fmt="$wt"
printf 'class   Probe{int x=1;}\n' >"$fmt/flutter/lib/zz_probe.dart"
commit "$fmt"
run "$fmt" "git push origin HEAD"; expect "an unformatted Dart file is stopped" 2 $? "dart format"

clone red; red="$wt"
mkdir -p "$red/flutter/test"
printf "import 'package:flutter_test/flutter_test.dart';\n\nvoid main() {\n  test('probe', () => expect(1, 2));\n}\n" >"$red/flutter/test/zz_probe_test.dart"
commit "$red"
(cd "$red/flutter" && flutter pub get --offline >/dev/null 2>&1)
run "$tmp" "git -C $red push origin HEAD"; expect "a failing changed test is stopped" 2 $? "fail locally"

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
