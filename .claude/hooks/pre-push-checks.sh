#!/usr/bin/env bash
set -uo pipefail

input="$(cat)"
cmd="$(jq -r '.tool_input.command // empty' <<<"$input")"
segments() {
  awk -v sq="'" '
    { s = s $0 "\n" }
    END {
      mask = "[ \t\n;&|(){}`<>]"; std = "[\"\\\\$`]"; sta = "[\\\\" sq "]"
      n = split(s, A, ""); q = ""; i = 1; nh = 0; sp = 0
      while (i <= n) {
        c = A[i]
        if (q == "\"" && (c == "`" || (c == "$" && A[i + 1] == "("))) {
          st[++sp] = c == "`" ? "B" : q; q = ""; out = out "\n"; i += c == "`" ? 1 : 2; continue
        }
        if (q != "") {
          t = substr(s, i, 4096)
          m = q == sq ? index(t, sq) : match(t, q == "a" ? sta : std)
          if (m != 1) {
            if (!m) m = length(t) + 1
            t = substr(t, 1, m - 1); gsub(mask, "\001", t); out = out t; i += m - 1; continue
          }
          if (c == (q == "a" ? sq : q)) q = ""
          else if (q != sq && c == "\\") { out = out "\001"; i++ }
          else out = out (c ~ mask ? "\001" : c)
          i++; continue
        }
        if (c == "`" && sp && st[sp] == "B") { sp--; q = "\""; out = out "\n"; i++; continue }
        if (c == "$" && A[i + 1] == sq) { q = "a"; i += 2; continue }
        if (c == sq || c == "\"") { q = c; i++; continue }
        if (c == "\\") { out = out (A[i + 1] == "\n" ? " " : A[i + 1]); i += 2; continue }
        if (c == "(") st[++sp] = ""
        if (c == ")" && sp) q = st[sp--]
        if (sp && c == "c" && substr(s, i, 5) ~ /^case[ \t]/ && (i == 1 || A[i - 1] ~ /[ \t\n;&|()]/)) exit 1
        if (c == "#" && (i == 1 || A[i - 1] ~ /[ \t\n;&|()]/)) { while (i <= n && A[i] != "\n") i++; continue }
        if (c == "<" && A[i + 1] == "<" && A[i + 2] != "<") {
          i += 2; if (A[i] == "-") i++
          while (A[i] ~ /[ \t]/) i++
          d = ""
          while (i <= n && A[i] !~ /[ \t\n;&|<>()]/) { d = d A[i]; i++ }
          raw = d; gsub(/["\\]/, "", d); gsub(sq, "", d)
          if (d != "") { hd[++nh] = d; live[nh] = raw == d }
          out = out " "; continue
        }
        if (c == "\n") {
          out = out "\n"; i++
          for (k = 1; k <= nh; k++) {
            found = 0; sub_ = 0; gp = 0
            while (i <= n && !found) {
              j = i; while (j <= n && A[j] != "\n") j++
              line = substr(s, i, j - i); i = j + 1
              if (line ~ /\$\(|`/) sub_ = 1
              if (line ~ /git.*push/) gp = 1
              sub(/^[ \t]+/, "", line)
              found = line == hd[k]
            }
            if (!found) exit 1
            if (live[k] && sub_ && gp) out = out "git push\n"
          }
          nh = 0; continue
        }
        out = out (c ~ /[;&|(){}`\n]/ ? "\n" : c); i++
      }
      printf "%s", out
      if (q != "" || nh) exit 1
    }'
}
gitpush='(^|[[:space:]/\\])(git|\$[A-Za-z_][A-Za-z0-9_]*)([[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]]|$)'
loose() { [[ $cmd == *git*push* ]] || exit 0; seg="git push"; }
if ! segs="$(segments <<<"$cmd")"; then
  loose
elif hits="$(grep -E "$gitpush" <<<"$segs")"; then
  seg="$(grep -vE -- '(^|[[:space:]])(--dry-run|--delete|-n)([[:space:]]|=|$)' <<<"$hits" | head -1)"
  [ -n "$seg" ] || exit 0
elif grep -qE '^[[:space:]]*(bash|sh|zsh|dash|ksh|eval|source)([[:space:]]|$)' <<<"$segs"; then
  loose
else
  exit 0
fi

cwd="$(jq -r '.cwd // empty' <<<"$input")"
cd "${cwd:-.}" 2>/dev/null || exit 0
dir="$(sed -nE 's/.*git[[:space:]]+-C[[:space:]]+([^[:space:]]+)[[:space:]]+push.*/\1/p' <<<"$seg" | tr '\001' ' ')"
case $dir in "~" | "~/"*) dir="$HOME${dir:1}" ;; *'$'*) dir= ;; esac
[ -n "$dir" ] && { cd "$dir" 2>/dev/null || exit 0; }
top="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
cd "$top"
[ -f flutter/pubspec.yaml ] || exit 0

block() { echo "pre-push check: $*" >&2; exit 2; }

base=main
git rev-parse -q --verify "origin/$base" >/dev/null || exit 0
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
