#!/usr/bin/env bash
# Only an open pull request of the owner, from a branch of this repo, may run on the Mac.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/home/repo"
# gh: applies the script's --jq to a made-up pull request, and records every status it is asked to post.
cat > "$t/bin/gh" <<'G'
#!/bin/bash
case $2 in */statuses/*) echo "$*" >> "$T/posted" ;; *) jq -r "$4" "$T/pr.json" ;; esac
G
# git: seeing a fetch means that the script went on to use the code.
printf '#!/bin/bash\ncase "$*" in *fetch*) touch "$T/fetched"; exit 1 ;; esac\n' > "$t/bin/git"
chmod +x "$t"/bin/*
case_() {  # <wanted: runs|skipped> <state> <head repo> <author> [head that git shows]
  rm -f "$t/fetched" "$t/posted"
  printf '{"state":"%s","head":{"sha":"abc12345","repo":%s},"user":{"login":"%s"}}' "$2" "$3" "$4" > "$t/pr.json"
  T=$t MAC_CI_HOME=$t/home PATH=$t/bin:$PATH "$here/mac-ci" check 1 "${5:-abc12345}" >/dev/null 2>&1 || true
  got=skipped; [ ! -e "$t/fetched" ] || got=runs
  [ "$got" = "$1" ] || { echo "FAIL $*: got $got"; exit 1; }
}
mine='{"full_name":"ericxu1070/workout-tracker"}'
case_ runs open "$mine" ericxu1070
case_ skipped open '{"full_name":"stranger/workout-tracker"}' stranger
case_ skipped open '{"full_name":"stranger/workout-tracker"}' ericxu1070
case_ skipped open "$mine" stranger
case_ skipped open null stranger
case_ skipped closed "$mine" ericxu1070
case_ skipped open "$mine" ericxu1070 def67890
echo "ok: only the owner's open pull requests from this repo run on the Mac"
