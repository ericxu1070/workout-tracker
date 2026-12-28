# Repsilon

Repsilon is an Android app for lifting, cardio, stretching, body weight, food and water. It runs your program, logs every set, and keeps everything on your phone.

## Install

Android 12 or later, on a 64-bit ARM phone. Download the APK from the [latest release](https://github.com/ericxu1070/workout-tracker/releases/latest) and open it. For updates, add `https://github.com/ericxu1070/workout-tracker` in [Obtainium](https://github.com/ImranR98/Obtainium/releases). An app installed as GZCLP or Plateline updates in place, with its log intact.

What changed in each version is on the [releases page](https://github.com/ericxu1070/workout-tracker/releases).

## Screens

The tabs are Home, Progress, Exercises and Account. The Track button opens Cardio, Stretch, Workout (Quick log, Program, Top sets), Food and Weight. Progress has Week, Month and All.

These come from the app with play data loaded.

| Home | Track menu | In progress | Progress week |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/workout.webp" width="190" alt="Home: today done, the day streak, Finish your profile and this week"> | <img src="docs/images/performance/start-menu.webp" width="190" alt="The Track menu with Workout open: Quick log, Program and Top sets"> | <img src="docs/images/performance/sets.webp" width="190" alt="A workout in progress: sets, plates per side, Swap and Show form"> | <img src="docs/images/performance/history-week.webp" width="190" alt="Progress, Week: time by kind against last week, the calendar, sets by muscle group"> |

| Exercises | Exercise page | Muscles worked | Strength |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/library.webp" width="190" alt="The Exercises tab scrolled to its lifts: each with its figure and best set"> | <img src="docs/images/performance/exercise.webp" width="190" alt="Squat: its figure, how to do it, and the muscles it works"> | <img src="docs/images/performance/muscle-map.webp" width="190" alt="The Exercises tab: the week's sets by muscle on the body map"> | <img src="docs/images/performance/strength.webp" width="190" alt="Strength: the total's percentile on its curve and each lift's percentile"> |

| Cardio | Stretching | Side plank | Body weight |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/cardio.webp" width="190" alt="Cardio: this week's time against its goal, the last four weeks, and quick starts"> | <img src="docs/images/performance/stretching.webp" width="190" alt="Stretching: your routines and the built-in ones"> | <img src="docs/images/performance/side-plank.webp" width="190" alt="Side plank: its figure, how to hold it, and the muscles it works"> | <img src="docs/images/performance/body-weight.webp" width="190" alt="Body weight: the 7-day average, its chart, and the weigh-ins"> |

| Food | Water | Onboarding | Settings |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/food.webp" width="190" alt="Food: water intake, Scan barcode and today's meals"> | <img src="docs/images/performance/water.webp" width="190" alt="Water: the cup at its size, the day's ring against its goal, and the log"> | <img src="docs/images/performance/onboarding.webp" width="190" alt="Onboarding's first step: restore a log, load play data, sign in or start fresh"> | <img src="docs/images/performance/settings.webp" width="190" alt="Settings root list"> |

| Dark, Pine | Dark, Azure | Light, Azure | Light, Pine |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/themes/dark-pine.webp" width="150" alt="Home in Dark with the Pine color"> | <img src="docs/images/themes/dark-graphite.webp" width="150" alt="Home in Dark with the Azure color"> | <img src="docs/images/themes/light-graphite.webp" width="150" alt="Home in Light with the Azure color"> | <img src="docs/images/themes/light-pine.webp" width="150" alt="Home in Light with the Pine color"> |

## Build

Needs Flutter (version pinned in `flutter/pubspec.yaml`), JDK 21 and an Android SDK.

```bash
cd flutter
flutter pub get
flutter run --debug  # installs Repsilon test (dev.gzclp.tracker.debug) beside the release app
```

To try one with your log, copy `gzclp-log.jsonl` from the sync folder into a new folder, then pick that folder with Restore from a sync folder on the first screen. Do not pick the real sync folder: the debug build writes test workouts into it.

## Release

Push a tag: `git tag v4.1.0 origin/main && git push origin v4.1.0`. `.github/workflows/release.yml` builds the signed APK and publishes a GitHub Release, with notes from `docs/release-notes/<tag>.md`. The signing key lives in `~/.local/share/workout-tracker-release/` and in the Actions secrets `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD`, `RELEASE_KEY_ALIAS` and `RELEASE_KEY_PASSWORD`. Back it up: a lost key means every user must uninstall to update.

## Fork

A fork is its own app: its own ID, name, signing key and, if you want accounts, its own server.

1. Edit `flutter/app.properties`: `APP_ID` (Android), `IOS_APP_ID`, `APP_NAME`, `APK_NAME` (the release file's name) and `RELEASE_CERT_SHA256`, your key's fingerprint in lowercase without colons (`apksigner verify --print-certs <apk>` prints it).
2. Add your key as the four `RELEASE_*` Actions secrets above, then push a tag.
3. Optional: for sign-in, backups and friends, set the Actions variables `SUPABASE_URL`, `SUPABASE_KEY` (the publishable one), `GOOGLE_CLIENT_ID` and `GOOGLE_IOS_CLIENT_ID` to your own. Without them the release hides all three and never contacts our server. The database schema is not in this repo.

A release build on your machine takes the same four as `--dart-define=<name>=<value>`. A debug build talks to a local Supabase stack (`SUPABASE_DEBUG_URL`), and signs in with our Google client IDs unless you pass yours.

## License

MIT (`LICENSE`). Third-party code, models and data keep their own licenses, listed in `NOTICE` and `flutter/assets/food/LICENSES.md`.
