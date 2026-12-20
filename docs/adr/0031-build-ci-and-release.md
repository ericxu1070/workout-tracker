# 31. Builds, CI and releases

Status: Superseded by ADR 108 (the cutover): the Kotlin app, its Gradle build and its CI jobs were deleted

## Context

The app is built locally by agents in parallel worktrees, in CI on every pull request, and as a signed release from a tag. Usage (commands, variables, secrets) is in the README; this records why the setup is the way it is.

## Decision

- Debug builds install beside the release app, which is signed with another key, under their own id, label and data.
- `android.builder.sdkDownload=false`: builds fail instead of silently downloading SDK packages; only the mise-installed SDK is used.
- CI runs on every pull request and every push to main. The release-variant unit tests run too, because the tag build runs `./gradlew test` and must not be the first place they fail. Debug and release run as parallel jobs, because one job running both took 27 of its 30 minutes. The release job keeps the whole suite rather than only what differs in release: it is the tag build's own command, it runs beside debug so it adds no wall time, and what differs (BuildConfig values, the application id, debug-only sources and dependencies) reaches tests through any code path, so no subset can be picked mechanically. Screenshots are recorded and attached for a reviewer but never compared, because renders differ between hosts (fonts). They render in their own job, `screenshots`, which is not a required check: on every push to main, and on a pull request only when it changes `ui/` or `form/` in the app, `ui/` in the tests, `res/`, a build script, this workflow or a test that captures. In one JVM on a 12-core desktop the whole suite took 25 minutes recording and 21 without; the required job is faster mainly because it can fork, which a recording run cannot. Every test still runs in `test (debug)`, where `captureRoboImage` returns without rendering; only the tests that skip themselves unless recording (`assumeRecording`) run in `screenshots` alone. The smoke test runs even when a database test failed, because the two report different things.
- The release job clones the full history, because `versionCode` is the commit count. The APK keeps its `plateline-` file name, which Obtainium may match on; release notes come from `docs/release-notes/<tag>.md` when that file exists.
- Worktree emulators: one per worktree, at most `EMU_SLOTS` at once for RAM, so parallel agents never share a device. Ownership is checked by AVD name, because once an emulator dies another worktree's can take its port. The emulator process itself holds its slot's lock, so a crash frees the slot. View windows are view-only so clicks never reach an agent's device.
- Tests run in parallel JVMs: one per core, as many as fit in the memory available when the build starts after the Gradle daemon's heap, at the fork's heap plus a gigabyte each. A core count alone would start twelve 2 GB JVMs on a desktop shared by other agents. They share one temp dir, because every test makes its temp files under unique names. A recording run keeps one JVM: `ScreenShots` peaks near its 2 GB heap, and in a fork beside other classes it ran out.
- Worktree setup warms Gradle with a capped heap and worker count so several worktrees fit in RAM, and a failed warm-up is not fatal because the agent starts beside setup.

## Consequences

Parallel agent work is bounded by RAM, not by contention over devices or Gradle daemons.

## Code paths

- `.github/workflows/ci.yml`
- `.github/workflows/release.yml`
- `app/build.gradle.kts`
- `gradle.properties`
- `tools/emu.sh`
- `tools/worktree-setup.sh`
