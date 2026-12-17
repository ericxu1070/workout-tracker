# 84. Test builds can load a made-up year of play data

Status: Accepted (Eric, 2026-12-16). Flutter port only.

## Context

Eric, after the Wave 9 build: "also add some actual play data for all the features for the test folder", then "for the past year". A fresh test build opens empty, so playtests and stills showed empty screens or a few hand-typed entries.

`demoLog` (`flutter/lib/demo/demo_log.dart`) already writes a made-up log: four weeks of hand-built `set` lines with no `progression` lines, so it shows no stage change, reset or custom cycle. About 15 test files and the goldens fold it, so its bytes stay as they are.

## Decision

- **The history.** `playLog(now)` (`flutter/lib/demo/play_log.dart`) writes a year up to `now` as ordinary log-format v2 lines. Every tap goes through `Commands` on a `Store`, as `ScriptRunner` plays scripts, so the progression lines are the ones the app writes. Water, meals, stretch sessions and three session shapes older versions wrote (no `mode`, `open`, `quick`) are written as raw lines. A seeded `Random(84)` and a simple strength model make each run of the same `now` write the same bytes. It holds:
  - GZCLP three evenings a week with progressions, failed stages and resets; a holiday gap, a three-week lapse in the summer and a deload of every T1 and T2 weight to 85% after it;
  - eight weeks of a custom copy of Upper, lower (one wave changed, one exercise removed), then back to GZCLP;
  - top-sets Fridays, a swap, a set cleared and logged again;
  - quick logs at lunch, and Train at home moves on Sundays and in the lapse: diamond push-ups and bodyweight squats, plank and side plank holds, single-leg calf raises left and right;
  - built-in stretch routines, a custom routine, runs and walks, one live bike ride, one run logged twice and deleted;
  - weigh-ins (one typo deleted), water and meal estimates.
- **Only moves that fold the same in Kotlin.** Push-up, single-leg glute bridge, inverted row and Bulgarian split squat, among others, have load factors the port changed on purpose (ADR 70), so the history leaves them out and its digest equals Kotlin's.
- **The fixture.** `oracle/fixtures/play-log.jsonl` is `playLog` at 2026-12-16 20:00 -08:00 (US Pacific offsets, `pacific`). `play-log.digest.txt` is the Kotlin digest at 2026-12-16, written by `oracle/run.sh` (`OracleDigestTest`), never by hand. `flutter/test/demo/play_data_test.dart` checks that the generator still writes the fixture, that the Dart digest equals Kotlin's with no undecodable line and no `threw`, that the fixture still holds each feature, and that no main lift's chart (its 14-day best) falls under 70% of its best of the 8 weeks before. That last check came from the playtest of 2026-12-16: a split chosen mid-year started squat at 60% of the setup 5RM, so the chart fell from about 350 lb to 170 lb and back. A lift new to a program now starts at what the app's start flow offers, `Commands.estimate` from its last workout. `PLAY_LOG_UPDATE=1` on that test rewrites the jsonl; the digest then comes from `oracle/run.sh` again.
- **The loader.** `loadPlayData` writes the year up to the phone's clock through `AppModel.restoreText`, sets goals (Get stronger among them, so Goals shows one chosen) and reminders, adds two made-up gym passes (a Code 128 and a QR), and paints photos on the phone with `dart:ui` (no camera, no stock photo): one per meal of the last 14 days, and every other week for ten weeks into the progress groups Front and Side. A log that has started is left alone, so loading twice writes nothing.
- **The gate.** The first setup step, "Have a log already?", shows "Load play data" only when the running package is `dev.gzclp.tracker.debug` or `dev.gzclp.tracker.playtest` (`playDataAllowed`), read through the files channel's `packageName`. The release app and `dev.gzclp.tracker.flutter` never show it. Test builds keep their photos in `Pictures/Repsilon Playtest` (ADR 75), so painted photos never reach the app in use.
- **The build.** `-PgzclpPlaytest` gives the debug and profile builds the id `dev.gzclp.tracker.playtest` and the label "Repsilon Playtest":

  ```bash
  cd flutter && flutter build apk --debug --android-project-arg=gzclpPlaytest=1
  ```

- **Social is left out.** A friend needs a signed-in account and Supabase; nothing fakes them in the app.

## Consequences

- Loading: install a `.playtest` or `.debug` build fresh, open it, and tap "Load play data" on the first setup step. Setup ends and Home opens on the year.
- A change to what `Commands` writes fails the fixture test; regenerate the jsonl and the Kotlin digest together.
- The fixture is about 1 MB.

## Code paths

- `flutter/lib/demo/play_log.dart`, `flutter/lib/demo/play_data.dart`, `flutter/lib/demo/demo_log.dart` (`photoName`)
- `flutter/lib/onboarding/onboarding_screen.dart` (`_AccountStep`), `flutter/lib/main.dart`, `flutter/lib/food/gallery.dart` (`galleryRootOf`)
- `flutter/android/app/build.gradle.kts`, `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Files.kt` (`packageName`)
- `oracle/fixtures/play-log.jsonl`, `oracle/fixtures/play-log.digest.txt`, `flutter/test/demo/play_data_test.dart`
