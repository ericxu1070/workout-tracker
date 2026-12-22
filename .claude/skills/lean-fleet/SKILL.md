---
name: lean-fleet
description: "How a lead and its workers in this repo keep model calls and context small without losing checks, review or visual standards: worker briefs, the compact handoff, the 100K context checkpoint, batched checks with tools/check.sh, phone checks by replay, screenshots, and the advisor. Load it as a lead before writing worker briefs, and as a worker before starting, before a phone check, and when the context checkpoint fires."
---

# Lean fleet

Every call re-reads the whole context. The baseline is 2026-12-12 to 12-19: 224 calls and $33.46 per merged PR, at a 213K average context (ADR 102). The target is about 80K average and far fewer calls. Nothing here drops a check, a review or a visual standard: it drops repeats.

Measure a wave with `~/Projects/claude-config/agent-usage.py --since <start> --until <end> --by-workspace`. Compare calls, average context, cost and advisor calls per accepted PR against that baseline before calling a change adopted.

## Lead

- Wake only on Orca mail. Never poll: no `check --wait` loops, no `worker-show`/`worker-read`/`worktree ps` to see progress, no `sleep`, no `gh pr checks --watch` in the lead. Read a worker's output only after an escalation or a stop without `worker_done`.
- Do no hands-on work: no Flutter runs, no greps through code, no review comments handled by hand. Anything over a few calls becomes a worker task.
- Keep a ledger file in your workspace (PRs, heads, verdicts, calls made, parked items). When the context checkpoint fires, update the ledger and keep leading: after the context compacts, the ledger is the state.

## Tiers

- A small UI tweak (font size, padding or color on one screen) is the quick tier when `tools/tier.sh` prints `quick`. The lead hands it to the `quick-tweak` subagent with the Agent tool, not an Orca worker, and gets no reviewer worker: green CI and Eric's look at the stills are the review (ADR 102). If `tools/review-gate.sh` prints `review`, the batch still needs a reviewer worker's sign-off (ADR 109): `tier.sh` can call a protected file quick, such as `flutter/lib/account/progress_photos.dart`. This is the one exception to the lead doing no hands-on work.
- Tweaks batch on one `tweaks/<date>` branch until Eric says "ship" (or a long idle gap), then go out as one PR with one CI run.
- Everything else, and any tweak `tier.sh` calls `normal`, takes a worker. It gets a reviewer worker only when `tools/review-gate.sh` prints `review` (a protected path, ADR 109); otherwise it merges on green CI.
- After about 5 quick tweaks, compare `~/Projects/claude-config/agent-usage.py` per merged PR against the baseline above. Keep the lane only if it is clearly lower.

## Worker brief

One bounded task per worker, in a fresh session. The brief holds only:

1. The goal in one sentence and the finish condition.
2. The files to read and the files it may edit (paths, not contents).
3. Decisions already made, each in one line with its ADR or PR.
4. Acceptance checks: the exact commands and the behavior to drive.
5. For a follow-up: the previous handoff (below), not the old transcript.

## Compact handoff

A worker reports once, with `worker_done`, when done or blocked. No status mail. The report is this block and nothing else:

```
status: done | blocked | partial
branch: <name>  head: <sha>  pr: <url or none>
change: <1-3 lines>
checks: tools/check.sh -> PASS format/analyze/test (<n> files); <other command> -> exit <code>
phone: chain.sh <RUN dir> -> PASS | FAIL at <step>; shots reviewed: <paths>
decisions: <one line each, or none>
open: <issue and the next step, or none>
```

## Context checkpoint

`.claude/hooks/context-checkpoint.sh` warns at 100K and every 50K after. On a warning: finish the current step and save the work (commit or push it, and write the block above to `HANDOFF.md` in the workspace; a lead updates its ledger). Then continue in the same session: after the context compacts, read `HANDOFF.md` back and carry on. Report with `worker_done` only when the task is done or blocked.

## Shell work

- Batch reads and searches: one command or one parallel tool turn that greps and reads everything a question needs, not one file per call.
- Run `tools/check.sh [test files]` instead of separate format, analyze and test calls. It prints one line per step and only the failure tails.
- Wait on builds, CI and long tests with Bash `run_in_background`, never `sleep` loops.

## Checks: once per head

- A worker runs `tools/check.sh` on its final head. On a protected path, the reviewer reruns the repo's checks only when the head differs from the one the worker reported, or CI has not passed on that exact head. Green CI on the same sha counts as the rerun.
- The reviewer still drives the changed behavior itself and audits the diff. Independent review is not deduplicated. It ends by setting the `independent-review` status to `success` on the head it reviewed (repo `CLAUDE.md`, Review by path).

## Phone checks

- Routine paths (onboarding, workout, quick log, water, History) run by replay: `.claude/skills/verify-repsilon/scripts/chain.sh`, with zero model calls per step. Inspect only the step that failed: its `.xml` dump first, its screenshot only if the dump does not explain it.
- Explore live only for a new flow or visual polish.
- Intermediate checks read UI dumps (`repsilon.py see`/`dump`), which cost far less than images. Open a screenshot only to judge how something looks. Open each screenshot once.
- Final visual review stays full resolution: every changed screen, 320 dp and 200% text as `DESIGN.md` requires.

## Advisor

Call the advisor for a design choice with no precedent in the repo or its ADRs, or after two failed attempts at the same problem. Call it early, while the context is small: it re-reads the whole transcript. On a protected path the reviewer worker is the independent review, so the worker does not also call the advisor before reporting. Elsewhere green CI is the review.
