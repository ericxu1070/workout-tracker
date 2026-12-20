# Agent rules for this repo

## Before pushing

Every failed CI run emails Eric, so push a branch only once it passes what CI runs, and push finished work, not each step (every push starts a run).

- The pre-push hook (`tools/pre-push`) runs CI's comment ratchet. Never skip it with `--no-verify`.
- A Claude Code hook (`.claude/hooks/pre-push-checks.sh`) stops a `git push` that touches `flutter/` while the branch lacks the base's Flutter changes, has unformatted Dart, or has a changed test that fails. Do what its message says (ADR 96).
- Before the first push, run the tests your change touches with `tools/check.sh <test files>` (paths under `flutter/test`): it formats, analyzes and runs them in one call. Run all of `cd flutter && flutter test` when the change touches shared UI, navigation, or the model.
- The whole suite takes about 25 minutes on a 12-thread Linux desktop, and slows every other build while it runs. Agents that share a machine take turns: `cd flutter && flock /tmp/repsilon-full-suite.lock flutter test`.
- If CI fails on a test your change did not touch, do not push again or re-run the job to get a green run. Reproduce it locally (`flutter test <that file>`, a few times), then fix the test or report it as flaky with the run link.

## Review by path

`tools/review-gate.sh` says whether a change needs an independent reviewer (ADR 109). It prints `review` when the change touches a path in `.github/protected-paths` (Supabase migrations, code that stores the user's data and photos, release and CI), and `green` otherwise. CI posts the same verdict as the `independent-review` status on the PR head: `success` for green, `pending` for review.

- `green`: merge on green CI. No reviewer worker.
- `review`: a worker that did not write the PR reviews its exact head, then signs off with `gh api -X POST repos/ericxu1070/workout-tracker/statuses/<head sha> -f state=success -f context=independent-review -f description="<reviewer workspace>: approved"`. A new push needs a new sign-off. Never sign off a PR you wrote.
- A path joins the list through a PR that a reviewer signs off, like any protected change.

## How work is trusted here

Agents copy what the repo already does. So each rule names the thing that enforces it, and a correction adds to those things before it adds to this list.

1. **Leave nothing behind that should not be copied.** Delete the code a change replaces, in the same PR. A workaround that stays gets an issue labeled `tech-debt`, a non-obvious decision goes in `docs/adr/`, and neither becomes a comment: new comments fail CI (`scripts/comments.py`, README "Comments"). Before changing a file, search `docs/adr/` for its name (`grep -rl <file name> docs/adr`): the decisions behind it live there.
2. **A correction becomes a check.** If a review comment could apply to the next PR too, turn it into a test, a ratchet or a hook that fails, as the comment ratchet and `tools/pre-push` do. A sentence in this file is the last resort, because it only works when it is read.
3. **Make the mistake impossible to write.** When the same mistake shows up twice, give the job one shared way that cannot go wrong and move every caller to it. Colors, type, spacing and controls come only from `flutter/lib/ui/theme.dart`, `flutter/lib/ui/components.dart` (and `components/`) and `flutter/lib/ui/sheets.dart` (`DESIGN.md`). A widget test that waits on the account or an animation waits with its harness's `settle(tester)` (`test/account/keep_fixtures.dart`, `test/onboarding/harness.dart`, `test/settings_ui/harness.dart`), never with a sleep.
4. **Run it and look.** `tools/worktree-setup.sh` prepares a worktree. `tools/emu.sh start` boots that worktree's own emulator. `cd flutter && flutter run --debug` installs and runs the debug app (`dev.gzclp.tracker.debug`) beside the release one. Golden tests (`golden()` in `flutter/test/history/shots.dart`) render screens in Dark and Blue and in Light and Graphite, at 360 dp and at 320 dp with 200% text; `flutter test --update-goldens <test>` rerenders them. Call screens and things by the names in `README.md` and the term table in `DESIGN.md`.
5. **Show the behavior, not an explanation of it.** A bug fix starts with a test that fails on `origin/main`. A visible change shows before and after stills in the PR body, the left one rendered from `origin/main`: commit them under `pr-shots/`, link them by commit sha, and remove `pr-shots/` before the merge. Report a test run by its own exit code and counts.
6. **Check the whole range, not a sample.** `sweep` in `flutter/test/workout/fit_test.dart` lays out the workout at every width from 320 to 440 dp at six text sizes and two densities, because a test of four sampled widths passed while the row was wrong at others. Render a screen at 320 dp and 200% text before calling it done (`DESIGN.md`).
7. **Automation comes last.** A step runs unattended (an auto-merge, a scheduled fix) only after its checks have caught real failures here. Until then a merge follows green checks on the exact head, and a red run is reproduced, never re-run.
