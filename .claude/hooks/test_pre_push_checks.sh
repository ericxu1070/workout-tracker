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
run "$stale" 'git -C "$dir" push origin HEAD'; expect "git -C with a variable checks the current repo" 2 $? "git merge origin/main"
HOME="$tmp" run "$tmp" "git -C ~/stale push origin HEAD"; expect "git -C ~/dir push is checked" 2 $? "git merge origin/main"
run "$stale" 'G=git; $G push origin HEAD'; expect "git in a variable is checked" 2 $? "git merge origin/main"
run "$stale" '"$G" push origin HEAD'; expect "git in a quoted variable is checked" 2 $? "git merge origin/main"
run "$stale" "git push origin feat--dry-run-fix"; expect "a ref named like --dry-run is checked" 2 $? "git merge origin/main"
run "$stale" "git push origin x--delete"; expect "a ref named like --delete is checked" 2 $? "git merge origin/main"
run "$stale" "git push --dry-run=x origin HEAD"; expect "--dry-run= is not checked" 0 $?
run "$stale" 'gh pr create --title "$T push fix"'; expect "a quoted variable before push is not checked" 0 $?
run "$stale" $'cat > notes.md <<\'EOF\'\nhi\nEOF\ngit push origin HEAD'; expect "a push after a heredoc is checked" 2 $? "git merge origin/main"
run "$stale" "bash -c 'git push origin HEAD'"; expect "a push inside bash -c is checked" 2 $? "git merge origin/main"

run "$stale" $'cat > f <<\'EOF\'\nx\nEOF\ngit push origin HEAD'; expect $'a push: heredoc quoted \'EOF\' then push' 2 $? "git merge origin/main"
run "$stale" $'cat > f <<EOF\nx $y\nEOF\ngit push origin HEAD'; expect $'a push: heredoc unquoted then push' 2 $? "git merge origin/main"
run "$stale" $'cat > f <<"EOF"\nx\nEOF\ngit push origin HEAD'; expect $'a push: heredoc "EOF" then push' 2 $? "git merge origin/main"
run "$stale" $'cat > f <<\\EOF\nx\nEOF\ngit push origin HEAD'; expect $'a push: heredoc \\EOF then push' 2 $? "git merge origin/main"
run "$stale" $'cat <<-EOF > f\n\tx\n\tEOF\ngit push origin HEAD'; expect $'a push: <<- tabs then push' 2 $? "git merge origin/main"
run "$stale" $'cat > f <<\'EOF\' && git push origin HEAD\nx\nEOF'; expect $'a push: heredoc push same line after' 2 $? "git merge origin/main"
run "$stale" $'cat <<A <<B\na\nA\nb\nB\ngit push origin HEAD'; expect $'a push: two heredocs one line then push' 2 $? "git merge origin/main"
run "$stale" $'cat <<A <<B\na\nA\ngit push\nB\necho hi'; expect $'not a push: two heredocs, 2nd body has push' 0 $?
run "$stale" $'cat <<EOF\n  EOF\ngit push origin HEAD\nEOF\necho'; expect $'a push: heredoc body line \' EOF\' (indented, plain <<)' 2 $? "git merge origin/main"
run "$stale" $'cat <<EOF\nEOFX\nEOF\ngit push origin HEAD'; expect $'a push: heredoc delim EOFX prefix-line' 2 $? "git merge origin/main"
run "$stale" $'x=$(git push origin HEAD)'; expect $'a push: $(git push) top level' 2 $? "git merge origin/main"
run "$stale" $'x=`git push origin HEAD`'; expect $'a push: backticks top level' 2 $? "git merge origin/main"
run "$stale" $'(git push origin HEAD)'; expect $'a push: subshell (git push)' 2 $? "git merge origin/main"
run "$stale" $'{ git push origin HEAD; }'; expect $'a push: brace group' 2 $? "git merge origin/main"
run "$stale" $'git \\\n  push origin HEAD'; expect $'a push: backslash continuation' 2 $? "git merge origin/main"
run "$stale" $'git push \\\n  origin HEAD'; expect $'a push: continuation after push' 2 $? "git merge origin/main"
run "$stale" $'time git push origin HEAD'; expect $'a push: time git push' 2 $? "git merge origin/main"
run "$stale" $'nohup git push origin HEAD'; expect $'a push: nohup git push' 2 $? "git merge origin/main"
run "$stale" $'echo HEAD | xargs git push origin'; expect $'a push: xargs git push' 2 $? "git merge origin/main"
run "$stale" $'timeout 60 git push origin HEAD'; expect $'a push: timeout 60 git push' 2 $? "git merge origin/main"
run "$stale" $'GIT_X=1 env git push origin HEAD'; expect $'a push: GIT_X=1 env git push' 2 $? "git merge origin/main"
run "$stale" $'env -i PATH=$PATH git push origin HEAD'; expect $'a push: env -i git push' 2 $? "git merge origin/main"
run "$stale" $'git -c k=v push origin HEAD'; expect $'a push: git -c k=v push' 2 $? "git merge origin/main"
run "$stale" $'git --git-dir=.git push origin HEAD'; expect $'a push: git --git-dir=x push' 2 $? "git merge origin/main"
run "$stale" $'git --no-pager push origin HEAD'; expect $'a push: git --no-pager push' 2 $? "git merge origin/main"
run "$stale" $'\\git push origin HEAD'; expect $'a push: \\git push' 2 $? "git merge origin/main"
run "$stale" $'/usr/bin/git push origin HEAD'; expect $'a push: /usr/bin/git push' 2 $? "git merge origin/main"
run "$stale" $'\'git\' push origin HEAD'; expect $'a push: \'git\' push quoted word' 2 $? "git merge origin/main"
run "$stale" $'# don\'t push yet\ngit push origin HEAD'; expect $'a push: comment w/ apostrophe then push' 2 $? "git merge origin/main"
run "$stale" $'ls # it\'s fine\ngit push origin HEAD'; expect $'a push: inline comment apostrophe then push' 2 $? "git merge origin/main"
run "$stale" $'echo "a \\"b\\" c" && git push origin HEAD'; expect $'a push: escaped quotes in dq then push' 2 $? "git merge origin/main"
run "$stale" $'echo "\\"" ; git push origin HEAD'; expect $'a push: escaped dq then push 2' 2 $? "git merge origin/main"
run "$stale" $'echo "a\\\\" && git push origin HEAD'; expect $'a push: dq with backslash at end' 2 $? "git merge origin/main"
run "$stale" $'if true; then git push origin HEAD; fi'; expect $'a push: if then push' 2 $? "git merge origin/main"
run "$stale" $'while false; do :; done; git push origin HEAD'; expect $'a push: while push' 2 $? "git merge origin/main"
run "$stale" $'! git push origin HEAD'; expect $'a push: ! git push' 2 $? "git merge origin/main"
run "$stale" $'exec git push origin HEAD'; expect $'a push: sudo-less: exec git push' 2 $? "git merge origin/main"
run "$stale" $'nice git push origin HEAD'; expect $'a push: nice git push' 2 $? "git merge origin/main"
run "$stale" $'stdbuf -oL git push origin HEAD'; expect $'a push: stdbuf git push' 2 $? "git merge origin/main"
run "$stale" $'2>&1 git push origin HEAD'; expect $'a push: redirect before: 2>&1 git push' 2 $? "git merge origin/main"
run "$stale" $'bash -lc \'git push origin HEAD\''; expect $'a push: bash -lc push' 2 $? "git merge origin/main"
run "$stale" $'sh -c "git push origin HEAD"'; expect $'a push: sh -c dq push' 2 $? "git merge origin/main"
run "$stale" $'eval \'git push origin HEAD\''; expect $'a push: eval push' 2 $? "git merge origin/main"
run "$stale" $'echo "$(cd /x && git push origin HEAD)"'; expect $'a push: cd && push in dq $( )' 2 $? "git merge origin/main"
run "$stale" $'echo "$(echo "a" && git push origin HEAD)"'; expect $'a push: $( ) in dq with nested quote' 2 $? "git merge origin/main"
run "$stale" $'echo $((2*3)); git push origin HEAD'; expect $'a push: arith $(( )) then push' 2 $? "git merge origin/main"
run "$stale" $'case x in x) echo;; esac; git push origin HEAD'; expect $'a push: case then push' 2 $? "git merge origin/main"
run "$stale" $'git push --force origin HEAD'; expect $'a push: push --force' 2 $? "git merge origin/main"
run "$stale" $'git push origin-n HEAD'; expect $'a push: push -n-like origin name' 2 $? "git merge origin/main"
run "$stale" $'git push origin HEAD && echo --delete'; expect $'a push: push with --delete in other seg' 2 $? "git merge origin/main"
run "$stale" $'git push origin feat-n'; expect $'a push: push refspec contains -n' 2 $? "git merge origin/main"
run "$stale" $'git push origin HEAD &'; expect $'a push: & background' 2 $? "git merge origin/main"
run "$stale" $'[[ -n x ]] && git push origin HEAD'; expect $'a push: [[ ]] && push' 2 $? "git merge origin/main"
run "$stale" $'cat <<EOF\ndon\'t\nEOF\ngit push origin HEAD'; expect $'a push: lone apostrophe in heredoc body' 2 $? "git merge origin/main"
run "$stale" $'x="$(cat <<EOF\nhi\nEOF\n)"\ngit push origin HEAD'; expect $'a push: heredoc in $() then later push line' 2 $? "git merge origin/main"
run "$stale" $'echo \'abc\ngit push origin HEAD'; expect $'a push: unclosed quote (fallback)' 2 $? "git merge origin/main"
run "$stale" $'echo $\'it\\\'s\' ; git push origin HEAD'; expect $'a push: ansi-c with escaped quote' 2 $? "git merge origin/main"
run "$stale" $'cat <<< \'x\'; git push origin HEAD'; expect $'a push: <<< herestring then push' 2 $? "git merge origin/main"
run "$stale" $'cat <<EOF; git push origin HEAD\nbody\nEOF'; expect $'a push: <<EOF; on same line with ;' 2 $? "git merge origin/main"
run "$stale" $'for r in a; do git push origin HEAD; done'; expect $'a push: for..do push' 2 $? "git merge origin/main"
run "$stale" $'if false; then :; else git push origin HEAD; fi'; expect $'a push: if..else push' 2 $? "git merge origin/main"
run "$stale" $'if true\nthen\n  git push origin HEAD\nfi'; expect $'a push: if newline then\\n push' 2 $? "git merge origin/main"
run "$stale" $'bash <<EOF\ngit push origin HEAD\nEOF'; expect $'a push: bash <<EOF push' 2 $? "git merge origin/main"
run "$stale" $'bash -s <<\'EOF\'\ngit push origin HEAD\nEOF'; expect $'a push: bash -s heredoc \'EOF\'' 2 $? "git merge origin/main"
run "$stale" $'cat <<EOF\n$(git push origin HEAD)\nEOF'; expect $'a push: unquoted heredoc $(git push)' 2 $? "git merge origin/main"
run "$stale" $'echo \'git push origin HEAD\' | bash'; expect $'a push: echo push | bash' 2 $? "git merge origin/main"
run "$stale" $'echo "$(case x in a) :;; esac; git push origin HEAD)"'; expect $'a push: dq $(case a) ... push)' 2 $? "git merge origin/main"
run "$stale" $'x=$( (cd .; git push origin HEAD) )'; expect $'a push: $( ( ) ) nested top' 2 $? "git merge origin/main"
run "$stale" $'ls &&\ngit push origin HEAD'; expect $'a push: &&\\n push' 2 $? "git merge origin/main"
run "$stale" $'f() { git push origin HEAD; }; f'; expect $'a push: push in func def' 2 $? "git merge origin/main"
run "$stale" $'git  push origin HEAD'; expect $'a push: git  push (2 spaces)' 2 $? "git merge origin/main"
run "$stale" $'git\tpush origin HEAD'; expect $'a push: tab sep' 2 $? "git merge origin/main"
run "$stale" $'cat <(git push origin HEAD)'; expect $'a push: <(...) proc subst' 2 $? "git merge origin/main"
run "$stale" $'echo a#b; git push origin HEAD'; expect $'a push: comment hash mid-word a#b then push' 2 $? "git merge origin/main"
run "$stale" $'echo $#; git push origin HEAD'; expect $'a push: $# then push' 2 $? "git merge origin/main"
run "$stale" $'x=ab; echo ${x#a}; git push origin HEAD'; expect $'a push: ${x#y} then push' 2 $? "git merge origin/main"
run "$stale" $'cat <<END-X\nhi\nEND-X\ngit push origin HEAD'; expect $'a push: heredoc delim with -' 2 $? "git merge origin/main"
run "$stale" $'cat <<EOF>f\nhi\nEOF\ngit push origin HEAD'; expect $'a push: heredoc <<EOF>file nospace' 2 $? "git merge origin/main"
run "$stale" $'cat <<EOF && git push origin HEAD\nhi\nEOF'; expect $'a push: cmd <<EOF && push same line + body' 2 $? "git merge origin/main"
run "$stale" $'cat <<EOF\nhi\ngit push origin HEAD'; expect $'a push: heredoc never closed (fallback)' 2 $? "git merge origin/main"
run "$stale" $'ls # can\'t\ngit push origin HEAD # it\'s'; expect $'a push: apostrophe in comment, push same para' 2 $? "git merge origin/main"
run "$stale" $'git push --dry-run origin HEAD && git push origin HEAD'; expect $'a push: dry-run && real push' 2 $? "git merge origin/main"
run "$stale" $'git push origin --delete old && git push origin HEAD'; expect $'a push: --delete && real push' 2 $? "git merge origin/main"
run "$stale" $'echo "`git push origin HEAD`"'; expect $'a push: backtick inside dq' 2 $? "git merge origin/main"
run "$stale" $'if git push origin HEAD; then :; fi'; expect $'a push: if git push; then' 2 $? "git merge origin/main"
run "$stale" $'while ! git push origin HEAD; do sleep 5; done'; expect $'a push: while ! git push' 2 $? "git merge origin/main"
run "$stale" $'until git push origin HEAD; do :; done'; expect $'a push: until git push' 2 $? "git merge origin/main"
run "$stale" $'echo \'x\ngit \\\npush origin HEAD'; expect $'a push: parse-fail + continuation push' 2 $? "git merge origin/main"
run "$stale" $'gh pr comment --body "$(cat f) git push origin HEAD done"'; expect $'not a push: $(cat f) git push in dq' 0 $?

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
