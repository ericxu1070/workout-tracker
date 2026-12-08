# 31. Builds, CI and releases

Status: Accepted

## Context

The app is built locally by agents in parallel worktrees, in CI on every pull request, and as a signed release from a tag. Usage (commands, variables, secrets) is in the README; this records why the setup is the way it is.

## Decision

- Debug builds install beside the release app, which is signed with another key, under their own id, label and data.
- `android.builder.sdkDownload=false`: builds fail instead of silently downloading SDK packages; only the mise-installed SDK is used.
- CI runs on every pull request and every push to main. The release-variant unit tests run too, because the tag build runs `./gradlew test` and must not be the first place they fail. Debug and release run as parallel jobs, because one job running both took 27 of its 30 minutes. Screenshots are recorded and attached for a reviewer but never compared, because renders differ between hosts (fonts). The smoke test runs even when a database test failed, because the two report different things.
- The release job clones the full history, because `versionCode` is the commit count. The APK keeps its `plateline-` file name, which Obtainium may match on; release notes come from `docs/release-notes/<tag>.md` when that file exists.
- Worktree emulators: one per worktree, at most `EMU_SLOTS` at once for RAM, so parallel agents never share a device. Ownership is checked by AVD name, because once an emulator dies another worktree's can take its port. The emulator process itself holds its slot's lock, so a crash frees the slot. View windows are view-only so clicks never reach an agent's device.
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
