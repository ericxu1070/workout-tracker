#!/usr/bin/env bash
set -uo pipefail

input="$(cat)"
transcript="$(jq -r '.transcript_path // empty' <<<"$input")"
session="$(jq -r '.session_id // empty' <<<"$input")"
[ -f "$transcript" ] && [ -n "$session" ] || exit 0

ctx="$(tac "$transcript" | grep -m1 '"type":"assistant"[,}].*' | grep '"usage"' |
  jq -r '.message.usage | (.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0)' 2>/dev/null)"
[[ "$ctx" =~ ^[0-9]+$ ]] || exit 0

first="${CONTEXT_CHECKPOINT_TOKENS:-100000}"
step="${CONTEXT_CHECKPOINT_STEP:-50000}"
[ "$ctx" -ge "$first" ] || exit 0
level=$(((ctx - first) / step))
state="${TMPDIR:-/tmp}/context-checkpoint-$session"
last="$(cat "$state" 2>/dev/null || echo -1)"
[ "$level" -gt "$last" ] || exit 0
echo "$level" >"$state"

msg="Context checkpoint: this session is at $((ctx / 1000))K tokens (target average 80K, checkpoint 100K; every later call re-reads all of it). Finish the step you are on, then wrap up: if the bounded task is done, report it with the compact handoff in .claude/skills/lean-fleet/SKILL.md. If it is not, do not start another subtask here: write that handoff (branch, head, diff summary, evidence, the open issue and next step) so a fresh worker continues from it. A lead writes its ledger and hands the wave to a fresh lead."
jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $m}}'
