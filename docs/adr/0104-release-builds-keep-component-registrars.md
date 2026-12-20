# 104. Release builds keep ML Kit's component registrars, and a release-mode playtest proves it

Status: Accepted (2026-12-20). Flutter port only. Builds on ADR 55 (gym pass and food scanning) and ADR 84 (play data for test builds).

## Context

On Eric's phone the Flutter release 4.0.0-rc2 showed "The scanner could not start on this phone, so type the number instead" on both the gym pass and Food barcode scanners, while the debug build scanned. The failure was silent: `BarcodeScanner.kt` answered `cannot_start` with the exception's message and `scanner.dart` dropped it, so nothing reached logcat and finding the cause took a day.

Once logged, the release build threw `NullPointerException` in `GmsBarcodeScanning.getClient`: ML Kit's `SharedPrefManager` was null. ML Kit finds its parts through `MlKitComponentDiscoveryService`, whose manifest meta-data names `CommonComponentRegistrar` and `VisionCommonRegistrar`, and creates each by reflection through its no-argument constructor. The only keep rule for them, from `firebase-components` 16.1.0, is `-keep class * implements com.google.firebase.components.ComponentRegistrar` with no members. R8 in full mode (the default since AGP 8) keeps a class named that way but not its constructor, so `usage.txt` listed both registrars' `<init>()` as removed, discovery found nothing, and the scanner could not start. The debug build does not run R8, so it never showed the bug.

## Decision

- **The keep rule.** `flutter/android/app/proguard-rules.pro` keeps the constructor of every `ComponentRegistrar`. Flutter's Gradle plugin adds that file to the release and profile builds on its own.
- **A release-mode playtest.** `-PgzclpPlaytest` also gives the release and profile build types the id `dev.gzclp.tracker.playtest`, and always signs them with the debug key, even when `RELEASE_KEYSTORE` is exported, so a playtest APK never carries the release signature (`flutter/android/app/build.gradle.kts`). `tools/playtest-apk.sh release` builds it with R8 on and refuses an APK whose package is not `dev.gzclp.tracker.playtest`, so a shrinker bug can be reproduced on the phone without touching the release app. It is not debuggable, so `repsilon.py reset` cannot copy its log: clear it with `adb shell pm clear dev.gzclp.tracker.playtest` and start it with `repsilon.py launch`.
- **A failed scan is logged.** `BarcodeScanner.kt` logs the exception with its stack under the tag `BarcodeScanner`, and answers `cannot_start` with its class and message. `scanner.dart` prints that answer with `debugPrint`, which reaches logcat in release builds too. A release stack trace reads back with `retrace` and `flutter/build/app/outputs/mapping/release/mapping.txt`.
- **The check.** CI's `release-keep` job builds the release playtest APK and runs `tools/check-release-keep.sh`, which reads every registrar the merged manifest names and fails if R8's `usage.txt` lists its constructor or the whole class as removed, or if `usage.txt` is missing or empty, so a build that wrote no report cannot pass. It runs on every push to `main` and on pull requests that change `flutter/android/`, `flutter/pubspec.yaml`, `flutter/pubspec.lock`, the script or `ci.yml`, because only those can change what R8 keeps here. It costs about 10 minutes of one runner on those runs and nothing on the rest.

## Consequences

- A new library that is found by reflection the same way is kept by the same rule. One found another way needs its own rule and, if it can fail silently, its own line in the check.
- A release-only failure is reproduced with `tools/playtest-apk.sh release` on the phone first, never by installing over `dev.gzclp.tracker`.

## Code paths

- `flutter/android/app/proguard-rules.pro`, `flutter/android/app/build.gradle.kts`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/BarcodeScanner.kt`, `flutter/lib/food/scanner.dart`, `flutter/test/food/scanner_test.dart`
- `tools/playtest-apk.sh`, `tools/check-release-keep.sh`, `.github/workflows/ci.yml` (`release-keep`)
