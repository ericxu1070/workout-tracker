# Agent rules for this repo

## Before pushing

Every failed CI run emails Eric, so push a branch only once it passes what CI runs, and push finished work, not each step (every push starts a run).

- The pre-push hook (`tools/pre-push`) runs CI's comment ratchet. Never skip it with `--no-verify`.
- A Claude Code hook (`.claude/hooks/pre-push-checks.sh`) stops a `git push` that touches `flutter/` while the branch lacks the base's Flutter changes, has unformatted Dart, or has a changed test that fails. Do what its message says (ADR 96).
- Before the first push, run the unit tests your change touches, e.g. `./gradlew :app:testDebugUnitTest --tests '*ExerciseAuditTest'`. Run all of `:app:testDebugUnitTest` when the change touches shared UI, navigation, or the model.
- The whole suite takes about 16 minutes on Linux, where its temp files sit in RAM (`testTmp` in `app/build.gradle.kts`). Agents that share a machine take turns: `flock /tmp/repsilon-full-suite.lock ./gradlew :app:testDebugUnitTest`. Never run `./gradlew --stop`: it stops every agent's Gradle daemon and kills their builds.
- If CI fails on a test your change did not touch, do not push again or re-run the job to get a green run. Reproduce it locally (`--tests` on that class, a few times with `--rerun`), then fix the test or report it as flaky with the run link.

## How work is trusted here

Agents copy what the repo already does. So each rule names the thing that enforces it, and a correction adds to those things before it adds to this list.

1. **Leave nothing behind that should not be copied.** Delete the code a change replaces, in the same PR. A workaround that stays gets an issue labeled `tech-debt`, a non-obvious decision goes in `docs/adr/`, and neither becomes a comment: new comments fail CI (`scripts/comments.py`, README "Comments"). Before changing a file, search `docs/adr/` for its name (`grep -rl <file name> docs/adr`): the decisions behind it live there.
2. **A correction becomes a check.** If a review comment could apply to the next PR too, turn it into a test, a ratchet or a hook that fails, as the comment ratchet and `tools/pre-push` do. A sentence in this file is the last resort, because it only works when it is read.
3. **Make the mistake impossible to write.** When the same mistake shows up twice, give the job one shared way that cannot go wrong and move every caller to it. Colors, type, spacing and controls come only from `ui/Theme.kt`, `ui/Components.kt` and `ui/Sheets.kt` (`DESIGN.md`). A test that waits on the account waits with `settle`, never with a sleep: `AccountModel.settle` in model tests, `ComposeTestRule.settle` in UI tests (each in a `Settle.kt`).
4. **Run it and look.** `tools/worktree-setup.sh` prepares a worktree. `tools/emu.sh start` boots that worktree's own emulator. `./gradlew installDebug` installs the debug app (`dev.gzclp.tracker.debug`) beside the release one. `./gradlew recordRoborazziDebug -PgzclpShots=<dir>` renders every screen in every theme, and `-PgzclpFontScale=1.3` renders them at that text size. Call screens and things by the names in `README.md` and the term table in `DESIGN.md`.
5. **Show the behavior, not an explanation of it.** A bug fix starts with a test that fails on `origin/main`. A visible change shows before and after stills in the PR body, the left one rendered from `origin/main`: commit them under `pr-shots/`, link them by commit sha, and remove `pr-shots/` before the merge. Report a test run by its own exit code and counts.
6. **Check the whole range, not a sample.** `SetRowCheckTest` lays out every width from 320 to 440 dp at six text sizes and two densities, because a test of four sampled widths passed while the row was wrong at others. Render a screen at 320 dp and 200% text before calling it done (`DESIGN.md`).
7. **Automation comes last.** A step runs unattended (an auto-merge, a scheduled fix) only after its checks have caught real failures here. Until then a merge follows green checks on the exact head, and a red run is reproduced, never re-run.
