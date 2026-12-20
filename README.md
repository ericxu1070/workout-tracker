# Repsilon

Repsilon is an Android app for lifting, cardio, stretching, body weight, food and water. It runs your program, logs every set, and keeps everything on your phone.

## Install

Android 12 or later. Download the APK from the [latest release](https://github.com/ericxu1070/workout-tracker/releases/latest) and open it. For updates, add `https://github.com/ericxu1070/workout-tracker` in [Obtainium](https://github.com/ImranR98/Obtainium/releases). An app installed as GZCLP or Plateline updates in place, with its log intact.

What changed in each version is on the [releases page](https://github.com/ericxu1070/workout-tracker/releases).

## Screens

The tabs are Home, Progress, Exercises and Account. The Track button opens Cardio, Stretch, Workout (Quick log, Program, Top sets), Food and Weight. Progress has Week, Month and All.

These images come from the Kotlin app, before the cutover to Flutter (ADR 108), so some names in them are old. Issue #231 tracks rendering them again.

| Workout | Start or log | In progress | History week |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/workout.webp" width="190" alt="The Workout tab: the next workout under its day streak"> | <img src="docs/images/performance/start-menu.webp" width="190" alt="The Start or log menu: Quick log, Log top sets, Start workout"> | <img src="docs/images/performance/sets.webp" width="190" alt="A workout in progress: sets, plates per side, and the rest timer"> | <img src="docs/images/performance/history-week.webp" width="190" alt="History week: time by kind, the calendar, sets by muscle group"> |
| <img src="docs/images/loaded/workout.webp" width="190" alt="The Workout tab: the next workout under its day streak in Liquid Glass"> | <img src="docs/images/loaded/start-menu.webp" width="190" alt="The Start or log menu: Quick log, Log top sets, Start workout in Liquid Glass"> | <img src="docs/images/loaded/sets.webp" width="190" alt="A workout in progress: sets, plates per side, and the rest timer in Liquid Glass"> | <img src="docs/images/loaded/history-week.webp" width="190" alt="History week: time by kind, the calendar, sets by muscle group in Liquid Glass"> |

| Exercise library | Exercise page | Muscles worked | Strength |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/library.webp" width="190" alt="Exercises tab scrolled to its lifts: each with its figure, best set and estimated 1RM"> | <img src="docs/images/performance/exercise.webp" width="190" alt="Squat: estimated and tested 1RM, and the chart of both"> | <img src="docs/images/performance/muscle-map.webp" width="190" alt="The Exercises tab: the week's sets by muscle on the body map"> | <img src="docs/images/performance/strength.webp" width="190" alt="Strength: the total's percentile on its curve, each lift's percentile, and who you are compared as"> |
| <img src="docs/images/loaded/library.webp" width="190" alt="Exercises tab scrolled to its lifts: each with its figure, best set and estimated 1RM in Liquid Glass"> | <img src="docs/images/loaded/exercise.webp" width="190" alt="Squat: estimated and tested 1RM, and the chart of both in Liquid Glass"> | <img src="docs/images/loaded/muscle-map.webp" width="190" alt="The Exercises tab: the week's sets by muscle on the body map in Liquid Glass"> | <img src="docs/images/loaded/strength.webp" width="190" alt="Strength: the total's percentile on its curve, each lift's percentile, and who you are compared as in Liquid Glass"> |

| Cardio | Stretching | Side plank | Body weight |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/cardio.webp" width="190" alt="Cardio: this week's time against its goal, the last four weeks, quick starts, and this week's sessions"> | <img src="docs/images/performance/stretching.webp" width="190" alt="The stretch player in Bedtime wind-down: the move's figure, its how-to, and the hold counting down"> | <img src="docs/images/performance/side-plank.webp" width="190" alt="A side plank in a workout: a timer for each side, the left one running at 32 seconds"> | <img src="docs/images/performance/body-weight.webp" width="190" alt="Body weight: the 7-day average, its chart since June, and the weigh-ins"> |
| <img src="docs/images/loaded/cardio.webp" width="190" alt="Cardio: this week's time against its goal, the last four weeks, quick starts, and this week's sessions in Liquid Glass"> | <img src="docs/images/loaded/stretching.webp" width="190" alt="The stretch player in Bedtime wind-down: the move's figure, its how-to, and the hold counting down in Liquid Glass"> | <img src="docs/images/loaded/side-plank.webp" width="190" alt="A side plank in a workout: a timer for each side, the left one running at 32 seconds in Liquid Glass"> | <img src="docs/images/loaded/body-weight.webp" width="190" alt="Body weight: the 7-day average, its chart since June, and the weigh-ins in Liquid Glass"> |

| Food | Water | Meal guesses | Onboarding | Settings |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/food.webp" width="150" alt="Food: water intake and today's meal photos"> | <img src="docs/images/performance/water.webp" width="150" alt="Water: the cup full at its size, the day's ring past its goal, and the log"> | <img src="docs/images/performance/meal.webp" width="150" alt="A meal's sheet with the three guesses and their calorie ranges"> | <img src="docs/images/performance/onboarding.webp" width="150" alt="Onboarding's first step: sign in to restore a backup, or skip"> | <img src="docs/images/performance/settings.webp" width="150" alt="Settings root list"> |
| <img src="docs/images/loaded/food.webp" width="150" alt="Food: water intake and today's meal photos in Liquid Glass"> | <img src="docs/images/loaded/water.webp" width="150" alt="Water: the cup full at its size, the day's ring past its goal, and the log in Liquid Glass"> | <img src="docs/images/loaded/meal.webp" width="150" alt="A meal's sheet with the three guesses and their calorie ranges in Liquid Glass"> | <img src="docs/images/loaded/onboarding.webp" width="150" alt="Onboarding's first step: sign in to restore a backup, or skip in Liquid Glass"> | <img src="docs/images/loaded/settings.webp" width="150" alt="Settings root list in Liquid Glass"> |

| Dark, Green | Dark, Graphite | Light, Graphite | Light, Orange | Dark, Purple, Liquid Glass |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/images/themes/dark-green.webp" width="150" alt="Workout tab in Dark with the Green color"> | <img src="docs/images/themes/dark-graphite.webp" width="150" alt="Workout tab in Dark with the Graphite color"> | <img src="docs/images/themes/light-graphite.webp" width="150" alt="Workout tab in Light with the Graphite color"> | <img src="docs/images/themes/light-orange.webp" width="150" alt="Workout tab in Light with the Orange color"> | <img src="docs/images/themes/dark-purple-glass.webp" width="150" alt="Workout tab in Dark with the Purple color and Liquid Glass"> |

## Build

Needs Flutter (version pinned in `flutter/pubspec.yaml`), JDK 21 and an Android SDK.

```bash
cd flutter
flutter pub get
flutter test
flutter run --debug          # installs Repsilon test (dev.gzclp.tracker.debug) beside the release app
flutter run -d linux         # desktop dashboard; reads ~/GZCLP/gzclp-log.jsonl
tools/check.sh <test files>  # from the repo root: format, analyze and the named tests
```

To try one with your log, copy `gzclp-log.jsonl` from the sync folder into a new folder, then pick that folder with Restore from a sync folder on the first screen. Do not pick the real sync folder: the debug build writes test workouts into it.

In a worktree, run `tools/worktree-setup.sh` first. `tools/emu.sh start|serial|stop|view` gives each worktree its own emulator.

## Release

Push a tag: `git tag v4.1.0 origin/main && git push origin v4.1.0`. `.github/workflows/release.yml` builds the signed APK and publishes a GitHub Release, with notes from `docs/release-notes/<tag>.md`. The signing key lives in `~/.local/share/workout-tracker-release/` and in the Actions secrets `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD`, `RELEASE_KEY_ALIAS` and `RELEASE_KEY_PASSWORD`. Back it up: a lost key means every user must uninstall to update.

## Docs

- `DESIGN.md`: the design rules and the term for each thing.
- `docs/adr/`: why things are the way they are.
- `docs/log-format.md`: the log file.
- `supabase/README.md`: the account backend.

## Comments

New code comments fail CI. `scripts/comments.py check .` compares each file's comment count with `.comment-baseline.json` and fails when one rises. After deleting comments, run `scripts/comments.py check . --update` and commit the lower baseline. Put a non-obvious decision in `docs/adr/` and a known hack in an issue labeled `tech-debt`. Doc comments (`/** */`), lint suppressions and license headers do not count.

## License

MIT (`LICENSE`). Third-party code, models and data keep their own licenses, listed in `NOTICE` and `flutter/assets/food/LICENSES.md`.
