# Agent rules for this repo

## Before pushing

Every failed CI run emails Eric, so a branch reaches GitHub only once it passes what CI runs.

- `scripts/comments.py check .` must pass. The pre-push hook (`tools/pre-push`, installed by `tools/worktree-setup.sh`) runs it for you; never skip it with `--no-verify`.
- Run the unit tests your change touches before the first push, for example `./gradlew :app:testDebugUnitTest --tests '*ExerciseTest'`. Run the whole `./gradlew :app:testDebugUnitTest` when the change touches shared UI, navigation, or the model.
- Push finished work, not every step: each push to a PR starts a new CI run.
- If CI fails on a test your change did not touch, do not push again or re-run the job to get a green run. Reproduce it locally (`--tests` on that class, a few times with `--rerun`), then fix the test or report it as flaky with the run link.
