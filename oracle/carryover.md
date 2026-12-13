# Settings carry-over from the Kotlin app

At cutover the Flutter release installs over the Kotlin app: same `applicationId` (`dev.gzclp.tracker`), same release key, higher `versionCode`. Android keeps the app's data directory, so the log and food files in `filesDir` carry over by themselves. Settings do not, because the `shared_preferences` plugin keeps its own store and never reads the Kotlin app's SharedPreferences files.

## What carries over

On the first launch, `carryOver` (`flutter/lib/settings/carryover.dart`) asks the platform channel `dev.gzclp.tracker/legacy_prefs` for each of the Kotlin app's three files, writes what it gets into the Flutter store, and then writes the `migrated` marker. A later launch sees the marker and asks nothing.

| Kotlin file | Written by | Dart model |
|---|---|---|
| `gzclp` | `Prefs.kt` | `Prefs` |
| `account` | `account/Account.kt`, `account/AccountModel.kt`, `account/Lifts.kt`, `account/SocialModel.kt` | `AccountPrefs` |
| `celebrations` | `ui/Celebration.kt` (`Celebrations`) | `CelebrationPrefs` |

- **Typed values.** The Android handler (`flutter/android/app/src/main/kotlin/dev/gzclp/tracker/LegacyPrefs.kt`) sends each value as `[type, value]`, with the type one of `String`, `Boolean`, `Int`, `Long`, `Float` and `StringSet`. The message codec alone would lose two things: Int and Long both arrive as a Dart `int`, and a Set cannot be sent at all.
- **What is skipped.** A key with no Dart setting, or a value whose type differs from the Kotlin getter's, is skipped and named in the result. A file that does not exist is counted as missing.
- **A failed read.** When the channel fails (no handler, for example in an engine started without `MainActivity`, or a `PlatformException`), the carry-over writes nothing, not even the marker, and names the file under `failed`. The next launch tries again. None of these cases crash.
- **Values kept as they are.** Values outside a settings row's range are not clamped, because the Kotlin getters do not clamp either.
- **Older keys.** These are turned into current ones the way the Kotlin `Prefs` would:
  - `theme` and `laptop_theme` become `mode` and `tint` through `Palettes.migrate`. Releases up to v3.4 wrote them.
  - `cardio_mode` becomes `workout_mode`.
  - `water_goal_ml` becomes `water_goal_override_ml`, where 2500 means no override.
  - When `save_to_gallery` is absent, it is decided as on a first read: on only if the Kotlin file was empty.
- **The Kotlin files are never changed.** The handler only calls `getSharedPreferences(name).all`. It first checks that `shared_prefs/NAME.xml` exists, so a missing file is never created. A rollback reinstalls the Kotlin app, and it finds its files as it left them.

### Sign-in

`Account` keeps the Supabase session in the `account` file, under the key `session`, as JSON. It sits in plain SharedPreferences, with no EncryptedSharedPreferences and no Keystore. The carry-over copies it as an opaque string, so the user stays signed in. The backup state carries over with it: `backup`, `backupSeq`, `lastBackup`, `autoBackup`, `backupWaitUntil`, `liftsFull`, `liftsSent` and `socialSentTo`.

### Backup rules

The Kotlin app sets `allowBackup="false"` and keeps only `account.xml` out of cloud backup and device transfer, so its settings move to a new phone. The Flutter app does the same:

- The session and the backup state (`AccountPrefs`) live in their own SharedPreferences file, `shared_prefs/repsilon_account.xml` (`accountFile` in `store.dart`).
- Every other setting stays in the plugin's default store, `files/datastore/FlutterSharedPreferences.preferences_pb`, and moves to a new phone.
- The rules exclude exactly `account.xml`, which stays on disk after cutover, and `repsilon_account.xml`. `test/settings/backup_rules_test.dart` fails if they exclude anything else.

The file name is set through `SharedPreferencesAsyncAndroidOptions`. It comes from `shared_preferences_android`, which `pubspec.yaml` therefore names as a direct dependency; `shared_preferences` alone puts every key in one file.

## Version code

`flutter/android/app/build.gradle.kts` sets `versionCode = 100_000 + VERSION_CODE`, with `VERSION_CODE` defaulting to 2. This is the Kotlin rule (`app/build.gradle.kts`, where `release.yml` exports `git rev-list --count HEAD`) plus a fixed offset.

The offset lifts every Flutter build above every Kotlin build ever made from this repository. The repository had 214 commits in its first month, so 100,000 leaves decades of headroom. It also covers a Flutter build cut from a branch with fewer commits than the last Kotlin tag. It stays far below Android's limit of 2,100,000,000.

Local builds follow the same rule. A Kotlin debug build is code 2 and a Flutter debug build is 100,002, so the rehearsal below installs without a downgrade.

**Rollback.** Android refuses a lower `versionCode` over a higher one, except by uninstalling, which deletes `filesDir`. A rollback Kotlin release must therefore be built with `VERSION_CODE` above the live Flutter code, for example `100_000 + commit count + 1`. A debug rollback can use `adb install -r -d`. If the Flutter app refreshed the session, the refresh token in the Kotlin `account.xml` is stale, so after a rollback the user signs in again.

## On-device rehearsal (lead, with a phone)

Use synthetic settings only, on a phone without the real log, or with the release app left alone: the debug apps are `dev.gzclp.tracker.debug` and never touch it. Both debug builds must be signed with the same debug keystore (`~/.android/debug.keystore`) on the same machine, or Android refuses the update.

1. `./gradlew :app:installDebug` (the Kotlin debug app, "Repsilon test", version code 2).
2. Open it. Change settings that cover every type and file:
   - Appearance: Light and Teal.
   - Lifting: T1 rest 4:00, bar 35 lb, one more 2.5 lb pair, Warm-up sets off.
   - Goals: cardio 300 min, water 3,200 ml.
   - Reminders: Stretching on at 21:30.
   - Strength: birth year set.
   - Finish the first-run setup.
   - If the local Supabase stack runs, sign in as the debug test user.
3. Note the values. Optionally pull the files with `adb shell run-as dev.gzclp.tracker.debug cat shared_prefs/gzclp.xml`, and do the same for `account.xml` and `celebrations.xml`.
4. `cd flutter && flutter build apk --debug && adb install -r build/app/outputs/flutter-apk/app-debug.apk`. It must install as an update, not as a second app. The launcher still shows one "Repsilon test".
5. Open the Flutter app. Check these things:
   - The carry-over ran once. Its result shows `carried` above 0, `skipped` holds only keys the Kotlin app no longer uses, `failed` is empty, and `missing` is empty, or holds `account` when you did not sign in.
   - Every setting from step 2 reads back through `Prefs`.
   - `AccountPrefs.session` equals the Kotlin `session` string.
   - `adb shell run-as dev.gzclp.tracker.debug cat shared_prefs/repsilon_account.xml` holds the session, and `files/datastore/FlutterSharedPreferences.preferences_pb` does not.
6. Run `adb shell run-as dev.gzclp.tracker.debug cat shared_prefs/gzclp.xml` again. It must match step 3 byte for byte.
7. Relaunch the Flutter app. The carry-over returns null, and changed settings stay changed.
8. Rollback check: `adb install -r -d` the Kotlin debug APK from step 1. It opens with the step 2 settings and the same log.

The carry-over runs only when the app calls it. Wiring `carryOver(await openStores())` into `main()` comes before step 5.
