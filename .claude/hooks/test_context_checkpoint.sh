#!/usr/bin/env bash
set -uo pipefail
hook="$(git rev-parse --show-toplevel)/.claude/hooks/context-checkpoint.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
fails=0

line() { printf '{"message":{"role":"assistant","content":[{"type":"text"}],"usage":{"input_tokens":2,"cache_read_input_tokens":%d,"cache_creation_input_tokens":0}},"type":"assistant"}\n' "$1" >>"$tmp/t.jsonl"; }
run() { jq -n --arg t "$tmp/t.jsonl" '{session_id: "s1", transcript_path: $t}' | "$hook"; }
expect() {
  local name="$1" want="$2" out
  out="$(run)"
  if { [ "$want" = warn ] && grep -q "Context checkpoint" <<<"$out"; } || { [ "$want" = quiet ] && [ -z "$out" ]; }; then
    echo "ok   $name"
  else
    echo "FAIL $name: want $want, got: $out"; fails=$((fails + 1))
  fi
}

run >/dev/null; echo "ok   a missing transcript passes"
line 60000; expect "under 100K is quiet" quiet
printf '{"type":"user","message":{"content":"x"}}\n' >>"$tmp/t.jsonl"; expect "a user line after it is skipped" quiet
line 101000; expect "crossing 100K warns" warn
line 120000; expect "the same band warns once" quiet
line 151000; expect "crossing 150K warns again" warn
line 152000; expect "and once" quiet

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
