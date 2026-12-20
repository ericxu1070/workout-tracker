# 102. Small UI tweaks take a quick lane: one subagent, hot reload, one PR per batch

Status: Accepted (2026-12-20). Builds on ADR 96 (checks before a push) and the `lean-fleet` skill. Amended by ADR 109: outside protected paths, normal-tier work also merges on green CI without a reviewer worker.

## Context

A font size, a padding or a color on one screen went through the same path as a feature: an Orca worker in a fresh worktree, then a reviewer worker, then CI. From 2026-12-12 to 12-19 a merged PR cost 224 calls and $33.46 at a 213K average context, and a one-line tweak paid most of that. Each tweak also started its own CI run.

## Decision

Eric decided three things on 2026-12-20:

1. **The quick tier skips the reviewer worker.** Green CI plus Eric's look at the before and after stills is the review.
2. **Quick tweaks batch per session.** One branch, `tweaks/<date>`, gets one PR and one CI run when Eric says "ship", or after a long idle gap.
3. **The proof of a tweak is stills of the changed screen only**, before and after, at the default size and at 320 dp with 200% text. They come from the golden harness (`flutter/test/**/goldens`, `test/history/shots.dart`), not from the desktop window. Repo rule 5 still applies: they go under `pr-shots/`, linked by commit sha, and are removed before the merge.

How it runs:

- `tools/tier.sh` decides the tier from the diff: quick only for at most 2 changed files, all Dart under `flutter/lib` that imports Flutter's widgets, outside `ui/` (theme and shared components), `log/`, `engine/`, `settings/`, `platform/`, the app shell and navigation files, models, math and stores, and never `pubspec`. Regenerated goldens and `pr-shots/` do not count. Everything else is normal. `tools/test_tier.sh` covers both sides.
- The cap is per tweak: the subagent runs `tools/tier.sh --base HEAD` on each uncommitted tweak before it commits it, so a batch of several small tweaks stays quick.
- `.claude/agents/quick-tweak.md` is a sonnet subagent the lead starts with the Agent tool, not an Orca worker. It keeps the app running with `tools/tweak.sh` (`flutter run --pid-file`, SIGUSR1 to hot reload), edits, reloads and looks at a screenshot until the tweak is right.
- Feature and migration work keep the worker and reviewer path unchanged.

## Consequences

- A tweak that turns out to touch shared design files, logic or navigation is stopped by `tier.sh` and goes the normal path.
- Nobody but Eric reviews the code of a quick tweak. The tier rules keep it to screen code, and CI still runs every test.
- After about 5 tweaks, `~/Projects/claude-config/agent-usage.py` per merged PR is compared with the baseline above. The lane stays only if it is clearly lower.
- On Linux, `main.dart` runs the desktop dashboard (`runDesk`), so the live loop reaches phone screens only on a phone. Without one, the subagent tweaks a phone screen through its golden render.
- `tools/tweak.sh shot` on Linux captures the window by its toplevel handle (`grim -T`), so another window over it does not spoil the shot. The phone path (`adb exec-out screencap`) was not exercised when the lane was built.
