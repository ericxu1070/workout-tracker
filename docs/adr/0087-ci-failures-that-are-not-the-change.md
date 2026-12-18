# 87. CI fails only for the change: starved iOS runners, Maven Central for `io.flutter`, and checks before a push

Status: Accepted (2026-12-17). Builds on ADR 31 (CI) and ADR 47 (the Gradle mirror).

## Context

From 2026-12-04 to 2026-12-17 Eric got 67 "run failed" emails for this repository. Cancelled runs send none. Three causes in them recurred and were not the change under test:

- **The iOS job never got a runner (17 emails, 11 runs).** Each time, the `ios` job ended as cancelled after 15 min 2 s with no steps. Its annotation read "The job was not acquired by Runner of type hosted even after multiple attempts" and "jobs targeting macOS arm64 runners may experience longer queue times". GitHub tries to place a job three times, 5 minutes apart. Successful iOS jobs often waited 5.1 or 10.1 min first, so arm64 macOS capacity was short, not the job's time. `timeout-minutes` counts only from the job's start, so the 40 minutes of #316 could not help. Re-running failed the same way: one commit was starved three times in a row.
- **`flutter (0)` failed while resolving the Flutter engine jars (9 emails since 2026-12-12).** Its "Android unit tests" step builds the Android project. The Flutter Gradle plugin adds `download.flutter.io` to each project's repositories, after the `google()`, mirror and `mavenCentral()` entries in `flutter/android/build.gradle.kts`. Gradle so asked `repo.maven.apache.org` for `io.flutter:*_debug`. Central answered GitHub's runners with HTTP 429, and as ADR 47 describes, Gradle then disables that repository and stops the search, so Flutter's own repository was never asked. `--refresh-dependencies --info` showed the order: Google, the mirror, Central, then `download.flutter.io`.
- **Flutter tests failed on a pushed branch (7 emails).** Three were untested pushes: `dart format` (1), and a changed test that failed (`classifier_test`, `golden_test`). Four passed on the branch and failed only on the merge into a `kotlintodart` that had moved on (`fill_order_test`, `exercises_ahead_test`, `track_golden_test`, `notice_action_test`). The branch's next push was a merge of `origin/kotlintodart` that went green. CI tests the pull request's merge commit, so a branch behind its base is tested against code its author never ran.

## Decision

- **A starved iOS job does not fail the run; an iOS job that ran and failed still does.** The `ios` job has `continue-on-error: true`. Its first step sets the job output `started`, and its last step sets `passed`. The `ios-result` job on Ubuntu reads both: it passes when `passed` is set, fails when `started` is set without `passed`, and passes with a warning when neither is set (no runner ever took the job). Without `continue-on-error`, a cancel that GitHub makes would fail the run whatever a later job says. Without the outputs, `continue-on-error` would hide a real iOS failure. Moving to another runner pool was rejected: the Intel images are being retired, and their queues are no less shared.
- **Flutter's engine group skips Maven Central.** In `flutter/android/build.gradle.kts`, `google()`, the mirror and `mavenCentral()` each exclude the group `io.flutter`, which none of them hosts, so Gradle asks `download.flutter.io` first. With `--refresh-dependencies --info`, the `io.flutter` jars are requested only from `storage.googleapis.com/download.flutter.io`.
- **A Claude Code hook checks a push before it leaves the machine.** `.claude/settings.json` runs `.claude/hooks/pre-push-checks.sh` before every Bash call; it acts only on `git push`. When the branch changes `flutter/`, it blocks the push (exit 2, with the reason) if:
  1. `origin/<base>` (`kotlintodart` or `main`, whichever the branch is closer to) has Flutter changes the branch lacks. The fix is `git merge origin/<base>`, after which the same tests run on the tree CI tests.
  2. `dart format` would change a Dart file the branch changed.
  3. A `*_test.dart` file the branch changed fails under `flutter test`. A run past `PRE_PUSH_TEST_SECONDS` (default 480) lets the push go and tells the agent to run them itself, because a busy shared machine must not wedge every push.

  It runs only the tests the branch changed: one directory of golden tests took over 10 minutes on a loaded racktop. `tools/pre-push` keeps the comment ratchet, as a git hook any pusher runs. `.claude/hooks/test_pre_push_checks.sh` drives the hook on throwaway worktrees: a non-push, a clean push, a stale branch, an unformatted file and a failing test.

## Consequences

- A run in which no macOS runner took the iOS job is green, but iOS went untested. Its `ios-result` warning says so, and the next run that touches `flutter/` tests iOS again. Whether `continue-on-error` keeps the run green for GitHub's own cancel was not reproducible on demand. The first starved run on this workflow settles it: the run should be green, with the warning on `ios-result`.
- A branch behind its base must merge it before every push that touches `flutter/`. This is the merge CI would test anyway.
- The hook does not catch a test that fails only because of a test the base added (`fill_order_test`). That needs the whole suite, which stays CI's job.
- Left alone, because each has stopped: Robolectric's runtime download from Central (11 emails, ended by #188 on 2026-12-06), the Supabase stack losing its port (3, ended by #273 on 2026-12-13), the Android Gradle plugin marker through the plugin portal (#274, ended by #280 on 2026-12-13), Kotlin UI flakes in `MonkeyTest`, `ChallengesAppTest`, `AccountUiTest` and the zoom tests (17, none since 2026-12-07), and the comment ratchet (1, before `tools/pre-push`).
