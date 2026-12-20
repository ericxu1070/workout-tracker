# 101. Cutover release builds

Status: Superseded by ADR 108 (the cutover): release.yml builds the Flutter app; release-cutover.yml was deleted

## Context

Eric, 2026-12-19, approved the cutover: the Flutter app replaces the Kotlin app on his phone as `dev.gzclp.tracker` (ADR 37, ADR 81). It must install over the Kotlin release and keep its files, so it needs the release key, which lives only in the repository's secrets; `release.yml` builds only the Kotlin app on a `v*` tag. Android refuses to install a lower `versionCode` over a release app, so a rollback to Kotlin needs a Kotlin build numbered above the Flutter one, and that build has to be possible before the cutover, not invented after a failure.

## Decision

`.github/workflows/release-cutover.yml` builds on two tag shapes and makes only draft releases, installed by hand:

- `flutter-vX.Y.Z` builds the Flutter app in release mode with the release key, `versionCode` 100000 plus the commit count (`flutter/android/app/build.gradle.kts`), above every Kotlin release.
- `kotlin-rollback-N` builds the Kotlin app in `app/` with the release key and `versionCode` N, for a rollback over a Flutter build numbered below N.

Both refuse an APK whose package is not `dev.gzclp.tracker` or whose signer is not the Kotlin releases' certificate (`tools/release-cert.sh`, its SHA-256 pinned in the workflow).

## Consequences

- `release.yml` and its `v*` tags are unchanged until the merge into `main`.
- After a rollback to `kotlin-rollback-N`, the next Flutter build needs a `versionCode` above N.
- Removed at the cutover merge, when `release.yml` builds the Flutter app.
