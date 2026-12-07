# Agent rules for this repo

## Before pushing

Every failed CI run emails Eric, so push a branch only once it passes what CI runs, and push finished work, not each step (every push starts a run).

- The pre-push hook (`tools/pre-push`) runs CI's comment ratchet. Never skip it with `--no-verify`.
- Before the first push, run the unit tests your change touches, e.g. `./gradlew :app:testDebugUnitTest --tests '*ExerciseAuditTest'`. Run all of `:app:testDebugUnitTest` when the change touches shared UI, navigation, or the model.
- If CI fails on a test your change did not touch, do not push again or re-run the job to get a green run. Reproduce it locally (`--tests` on that class, a few times with `--rerun`), then fix the test or report it as flaky with the run link.
