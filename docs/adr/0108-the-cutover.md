# 108. The cutover: the repository holds only the Flutter app

Status: Accepted (Eric, 2026-12-20). Supersedes ADR 101.

## Context

The Flutter app in `flutter/` replaces the Kotlin app on Eric's phone as `dev.gzclp.tracker` (ADR 37, ADR 81, ADR 101). Every feature in the parity ledgers was ported; the rows that were ported but never tried on the phone (about 20, plus TalkBack audio) moved to issue #371. Eric asked that once Kotlin was fully ported, everything stale from it leave the repository, so only the Dart app, its tests, CI and its tooling stay.

## Decision

- **Removed.** The Kotlin app (`app/`), the desktop app (`desktop/`), the root Gradle build (`gradle/`, `gradlew`, `gradlew.bat`, `settings.gradle.kts`, `gradle.properties`, `build.gradle.kts`), the parity ledgers (`oracle/parity/`), the Kotlin oracle runner (`oracle/run.sh`, `flutter/tool/oracle_digest.dart`), the tests that read Kotlin source (`flutter/test/kotlin_app.dart` and its users), `tools/cutover.sh`, `tools/body-mesh.py` and `.github/workflows/release-cutover.yml`. CI loses its Kotlin `test` and `screenshots` jobs.
- **Kept as frozen fixtures.** The Kotlin app's recorded output stays, because it guards data the Kotlin app wrote on the phone and the behavior the port matched: `oracle/cases` moved to `flutter/test/fixtures/cases`, `oracle/fixtures` to `flutter/test/fixtures/logs`, `oracle/scripts` to `flutter/test/fixtures/scripts`, and the oracle README to `flutter/test/fixtures/README.md`. No tool can rewrite the Kotlin files any more; a change on purpose still goes in a `_changed.json` file (ADR 41, ADR 59). `oracle/carryover.md` moved to `docs/carryover.md`. `LegacyPrefs.kt` and the migration tests stay.
- **Kept generated assets.** The figure meshes (`flutter/assets/form/figure-*.bin`) and the strength norms are frozen. The norms' source moved to `flutter/tool/strength-norms.txt` with `flutter/tool/norms-dart.sh`, which writes `flutter/lib/engine/strength_norms.dart`. Rebuilding the meshes needs `tools/body-mesh.py` from the rollback commit below.
- **Kept.** `flutter/android/**` (Kotlin and Gradle that are the Flutter app's own platform code), `supabase/`, `proofs/` (Lean, with its own `proofs.yml`; nothing in it reads Kotlin), `tools/gradle-mirror.init.gradle` (CI's Android unit tests use it) and every ADR. ADRs whose subject was deleted say so in their status line.
- **`flutter/` stays where it is.** Moving it to the repository root would rewrite every path in CI, tools, docs, skills, ADR citations and issue history, and the root already holds `supabase/`, `proofs/`, `tools/` and `scripts/` beside it. The `flutter/` prefix costs one `cd`.
- **Release builds.** `release.yml` builds the Flutter app on a `v*` tag with the release key, `versionCode` 100000 plus `git rev-list --count HEAD`, and refuses an APK whose package or signer is wrong (`tools/release-cert.sh`). The asset keeps its `plateline-<tag>.apk` name, because Obtainium may match it (ADR 31). The release job no longer runs the tests: the tagged commit on `main` already passed CI.
- **`main` receives `kotlintodart` by a merge commit, never a squash.** `versionCode` counts commits, and the Flutter build on the phone was numbered from `kotlintodart`'s count. A squash would drop the count below that build, and Android refuses to install a lower `versionCode` over it.

## Rollback

`f2ccf4f243cbbdc94a51ad7558081895992aa632` is the last `kotlintodart` commit that holds `app/`, the base of the cutover (its `app/` is the same at its parent `3451fe533`). A tag push runs the workflow file at the tagged commit, so `release-cutover.yml` still builds the Kotlin app from there:

```
git tag kotlin-rollback-N f2ccf4f243cbbdc94a51ad7558081895992aa632
git push origin kotlin-rollback-N
```

`N` must be above the installed Flutter build's `versionCode`: 100000 plus the commit count of its tag, plus one. The next Flutter release then needs a `versionCode` above `N`.

## Consequences

- The Kotlin app can no longer check its frozen output; a fixture that turns out wrong is fixed in a `_changed.json` file with its source and date.
- `main`'s ruleset should require the Flutter jobs in place of `test (debug)` and `test (release)`, which no longer run: `comments`, `database`, `flutter (0)`, `flutter (1)`, `flutter (2)`.
- Restoring a deleted tool or test means reading it from the rollback commit.
