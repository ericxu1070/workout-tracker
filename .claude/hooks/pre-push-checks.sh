#!/usr/bin/env bash
set -uo pipefail

input="$(cat)"
cmd="$(jq -r '.tool_input.command // empty' <<<"$input")"
segments() {
  awk -v sq="'" '
    { s = s $0 "\n" }
    END {
      n = length(s); q = ""; i = 1; nh = 0; sp = 0
      while (i <= n) {
        c = substr(s, i, 1)
        if (q == "\"" && substr(s, i, 2) == "$(") { st[++sp] = q; q = ""; out = out "\n"; i += 2; continue }
        if (q != "") {
          if (c == (q == "a" ? sq : q)) q = ""
          else if (q != sq && c == "\\") { out = out " "; i++ }
          else out = out (c ~ /[;&|(){}`\n]/ ? " " : c)
          i++; continue
        }
        if (c == "$" && substr(s, i + 1, 1) == sq) { q = "a"; i += 2; continue }
        if (c == sq || c == "\"") { q = c; i++; continue }
        if (c == "\\") { out = out " "; i += 2; continue }
        if (c == "(") st[++sp] = ""
        if (c == ")" && sp) q = st[sp--]
        if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[ \t\n;&|()]/)) { while (i <= n && substr(s, i, 1) != "\n") i++; continue }
        if (substr(s, i, 2) == "<<" && substr(s, i, 3) != "<<<") {
          i += 2; if (substr(s, i, 1) == "-") i++
          while (substr(s, i, 1) ~ /[ \t]/) i++
          d = ""
          while (i <= n && substr(s, i, 1) !~ /[ \t\n;&|<>()]/) { d = d substr(s, i, 1); i++ }
          gsub(/["\\]/, "", d); gsub(sq, "", d)
          if (d != "") hd[++nh] = d
          out = out " "; continue
        }
        if (c == "\n") {
          out = out "\n"; i++
          for (k = 1; k <= nh; k++) {
            found = 0
            while (i <= n && !found) {
              e = index(substr(s, i), "\n"); if (!e) e = n - i + 2
              line = substr(s, i, e - 1); i += e
              sub(/^[ \t]+/, "", line)
              found = line == hd[k]
            }
            if (!found) exit 1
          }
          nh = 0; continue
        }
        out = out (c ~ /[;&|(){}`\n]/ ? "\n" : c); i++
      }
      printf "%s", out
      if (q != "" || nh) exit 1
    }'
}
lead='^[[:space:]]*((env|command)[[:space:]]+|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*'
push='git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+push([[:space:]]|$)'
segs="$(segments <<<"$cmd")" || segs="$(sed -E 's/&&|\|\||[;|&(){}`]/\n/g' <<<"$cmd")"
seg="$(grep -E "$lead$push" <<<"$segs" | head -1)"
if [ -n "$seg" ]; then
  grep -qE -- '--delete|--dry-run|(^|[[:space:]])-n([[:space:]]|$)' <<<"$seg" && exit 0
else
  seg="$(grep -E '^[[:space:]]*(bash|sh|zsh|eval)[[:space:]].*git[[:space:]].*push' <<<"$segs" | head -1)"
  [ -n "$seg" ] || exit 0
fi

cwd="$(jq -r '.cwd // empty' <<<"$input")"
cd "${cwd:-.}" 2>/dev/null || exit 0
dir="$(sed -nE 's/.*git[[:space:]]+-C[[:space:]]+([^[:space:]]+)[[:space:]]+push.*/\1/p' <<<"$seg")"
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
