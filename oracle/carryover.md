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

## Phone checks (G5)

Robolectric proves the alarms, notifications and the boot receiver on the JVM (`flutter/android/app/src/test/kotlin/dev/gzclp/tracker/RestAlarmTest.kt`, `RemindersTest.kt`, `CardioNoticeTest.kt`). These checks need a phone, because only a phone dozes, reboots and shows the permission prompt. They run once the workout, cardio and Settings screens call `Alarms` (`flutter/lib/platform/alarms.dart`). Use the Flutter debug app with synthetic data only.

The update itself:

1. With the Kotlin debug app's weigh-in reminder on, install the Flutter debug app over it (step 4 above). `adb shell dumpsys alarm | grep -A3 dev.gzclp.tracker.debug` shows no `WeighInReceiver` alarm left from the Kotlin app until the Flutter app schedules its own.

Screen-off rest alarm:

1. Start a workout and log a set whose rest is 1:00 or more. The shade shows "Resting" with the set's label and a countdown.
2. Turn the screen off and leave the phone face down, unplugged, until the rest ends. To force Doze, run `adb shell dumpsys deviceidle force-idle` after the screen goes off.
3. At the rest's end the phone vibrates 450-200-450-200-450 ms with no sound, and the lock screen shows "Rest over" "Start the next set." in place of the countdown. A tap opens the app and clears it.
4. Start another rest, then clear the set that started it. The countdown leaves the shade and nothing fires at its end.

Reboot, then a reminder:

1. Turn the stretch reminder on with its time 5 minutes ahead.
2. Reboot the phone and do not open the app.
3. Within 10 minutes of the set time, "No stretch today" "Start a stretch routine." posts with the stretch mark in the status bar.
4. Repeat with a cardio session running: after the reboot, the cardio notification is back with its clock still counting from the logged start, before the app is opened.
5. Change the phone's time zone with a reminder pending. The reminder fires at the same clock time in the new zone.

Tapping a notification:

1. With the app open on a pushed page, tap the weigh-in reminder. The same app instance comes forward (the recent apps list shows one Repsilon), the page closes, and Log weight opens over Home once.
2. With the app in the background and cardio running, tap Stop on the cardio notification. The same instance comes forward on the stop sheet, and nothing is logged until Save cardio. Repeat with the app swiped away: it starts fresh on the stop sheet.
3. During a rest, tap the "Resting" notification, then "Rest over". Each opens the workout in progress, and the second does not stack a second workout page.
4. Open the app from the weigh-in reminder, let Android kill it in the background (Developer options, "Don't keep activities"), and come back. Log weight does not open a second time.

Notification permission:

1. Android 13 or later, fresh install: turning a reminder on shows the system prompt. Allow it, and the reminder's notifications post. Deny it, and nothing else changes.
2. Android 13 or later, denied twice: the prompt no longer shows. `openNotificationSettings` opens the app's notification page in system Settings.
3. Android 12: no prompt exists and notifications start on. With them turned off in Settings, `requestNotifications` returns false without a prompt, and `openNotificationSettings` opens the same page.
4. Android 12: the rest alarm fires on time with exact alarms granted (`SCHEDULE_EXACT_ALARM`). With "Alarms & reminders" turned off for the app, it still fires, within a few minutes.

## Food classifier on a phone (lead, with a phone)

Robolectric cannot load LiteRT's JNI library, so the host proves only that both apps feed the model the same tensor (`oracle/cases/classifier.json`) and rank an embedding the same way (`classifier_scores.json`). The model's output itself needs a phone. The Kotlin app runs LiteRT 1.4.2, the Flutter app `flutter_litert` (LiteRT 2.3.2), both through XNNPACK on four threads.

Same top three is not a fair test on these photos. They are synthetic, so every label scores within a few hundredths. On the host, LiteRT's built-in kernels against XNNPACK keep the same top three, in order, on 7 of the 50 photos and the same first label on 27, with scores up to 0.036 apart, though the embeddings keep a cosine of 0.976 or more. Two different photos reach 0.908. The XNNPACK thread count does not matter: 1, 2 and 4 threads agree to a cosine of 0.9999999. The first CI run gave a different top three from the pin made on a Ryzen 5 1600 for every photo, cause not reproduced locally. So the phone compares embeddings.

This needs the Flutter app to confirm a meal's guess, which this task does not build. Both debug apps are `dev.gzclp.tracker.debug`, and the Flutter one keeps the Kotlin one's `filesDir`.

1. Copy the 50 synthetic JPEGs in `oracle/cases/classifier/` to the phone.
2. In the Kotlin debug app, add each photo as a meal and confirm its first guess, so it stores the photo's embedding in `food-memory.bin`.
3. Pull that file now, before the Flutter app replaces it: `adb shell run-as dev.gzclp.tracker.debug cat files/food-memory.bin > kotlin-memory.bin`. Then delete it on the phone: `adb shell run-as dev.gzclp.tracker.debug rm files/food-memory.bin`.
4. Install the Flutter debug app over it, repeat step 2 there, and pull its file as `flutter-memory.bin`.
5. Read both with `FoodMemory` in a Dart test. Each photo's two embeddings must have a cosine of 0.95 or more. Look hardest at photos 44 to 48, the EXIF-turned ones: on ARM, Skia turns and scales them through a different bilinear path than on the x86 host, so their tensors may differ by a few levels.

## Cutover

Cutover is the merge of `kotlintodart` into `main`, and only the owner approves it (ADR 37). After it, `flutter/` needs nothing outside itself except `oracle/`, which stays: the golden log (`oracle/fixtures/`), the cases and the scripts. CI checks this on every run. Each `flutter` shard runs `tools/cutover.sh` in a scratch worktree, then its share of `flutter test` there, and shard 0 also runs `flutter analyze` there. The tests that compare against the Kotlin app's sources skip in that tree, with the reason `withoutKotlin` gives (`flutter/test/kotlin_app.dart`).

Do the steps in this order, on a branch from `kotlintodart`:

1. Finish the phone checks in this file while the Kotlin app still builds from the tree, because a rollback needs it.
2. Settle what the Kotlin tree still generates, because step 3 deletes it:
   - `tools/body-mesh.py` and `FigureBake` write the six `figure-<body>.bin` meshes. Move the bake to Dart, or keep the last Kotlin bake runnable from a tag.
   - `oracle/norms-dart.sh` writes `flutter/lib/engine/strength_norms.dart` from the Kotlin app's `strength-norms.txt`. After cutover the Dart file is the table.
3. From the repository root, run `tools/cutover.sh .`. It does three things:
   - It replaces two symlinks with real copies of their folders. `flutter/assets/food` points to `app/src/main/assets/food` (the model, labels, text table and calories). `flutter/assets/form` points to `app/src/main/resources/dev/gzclp/tracker/form` (the six baked bodies, see NOTICE).
   - It deletes `app/` and `desktop/`.
   - It fails if a symlink under `flutter/` is left dangling.
4. Run `cd flutter && flutter analyze && flutter test`. The Kotlin comparisons skip, and every other test passes.
5. Remove what only built or checked the Kotlin app:
   - the root Gradle build (`settings.gradle.kts`, `build.gradle.kts`, `gradlew`, `gradle/`);
   - in `ci.yml`, the `test` and `screenshots` jobs, the `kotlin` output of `changes`, the Kotlin step of `database`, and the cutover step itself;
   - in `release.yml`, the Kotlin build, which becomes the Flutter release build with the version code rule above;
   - the README's sections on the Kotlin and desktop apps.
6. Stage with `git add -A`, so the copies replace the symlinks in the index. Open the PR into `main`. It merges on the owner's approval.

## Account on a phone (lead, with a phone)

The host proves the account's requests byte for byte against Kotlin (`oracle/cases/account.json`) and runs backup and restore on the local stack (`flutter/test/account/local_stack_test.dart`, in CI's database job). Two things need a phone: Google's sheet, and the real project. Use a Google account made for testing, never the account that holds the real backup.

Google sign-in (debug app, local stack):

1. Start the local stack with Google sign-in enabled and an emulator or phone that reaches `10.0.2.2:54321`, as the Kotlin debug app needs.
2. Install the Flutter debug app. On Settings, Account, tap "Sign in with Google". The account sheet shows; picking the test account signs in, and the row shows its name over its email.
3. On a phone with no Google account offered (`filterByAuthorizedAccounts=false` finds none), the full "Sign in with Google" screen shows instead. Backing out of it shows no notice.
4. Turn the network off and sign in: "No connection, so you are not signed in."
5. Sign out, then sign in again: the account sheet asks again, as `clearCredentialState` cleared the choice.

The carried session (release, at cutover rehearsal):

1. With the Kotlin release app signed in to the test account and backed up, install the Flutter release over it.
2. Settings, Account shows the same account without signing in, and "Last backed up" is the Kotlin app's time. Log a set: within a minute the line backs up, and Account shows the new time.
3. Social shows the same friends and friend code. A friend on the Kotlin app sees the new set within a minute of the backup.

Restore from the real project (release, test account):

1. On a second phone, or after clearing the app's data, install the Flutter release and sign in to the test account at the first-run "Have a log already?" step.
2. It offers Start fresh and Restore backup. Restore backup: "Restored N log entries from your backup." with N the backup's entry count, and the setup ends.
3. History, the lift pages and Strength match the first phone's. Settings, Account shows "Last backed up" and no notice.
