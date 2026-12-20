# Repsilon

Repsilon is an Android app for lifting, cardio, stretching, body weight, food and water. It runs your program, logs every set, and keeps everything on your phone.

<p>
<img src="docs/images/performance/workout.webp" width="200" alt="Workout tab: the next workout with its lifts and weights, under a day streak line">
<img src="docs/images/loaded/sets.webp" width="200" alt="A workout in progress in Liquid Glass: sets, plates per side, and the rest timer">
<img src="docs/images/performance/history-week.webp" width="200" alt="History week: time by kind, the week's calendar, and sets by muscle group">
<img src="docs/images/loaded/exercise.webp" width="200" alt="Squat's page in Liquid Glass: estimated and tested 1RM and their chart">
</p>

## New in 3.6

- **Holds.** Ten holds, from the plank to the L-sit, log a weight and the seconds held, with a timer on the set.
- **One-sided moves.** Thirteen moves done one side at a time log the reps on the left and on the right, and the side plank gets a timer for each side.
- **Figures that light the muscles a move works,** brightening as the rep reaches its far end.
- **Back returns to where you were.** History, Workout, Social, Settings and a lift's page keep their scroll and search.
- **Reminders** each have their own mark in the status bar: meals, water and stretching no longer show the weigh-in's weight.
- **Small phones and large text.** Labels at 320 dp and 200% text stack or wrap at a word, and every set row's check keeps its 44 dp.

The full list is in `docs/release-notes/v3.6.md`.

## New in 3.5

- **Barcode scanner.** Scan a packaged food's barcode on the Food tab and log it with its calories per serving, looked up on Open Food Facts.
- **Meals with several photos, and guesses that learn.** One meal holds the plate, the drink and the dessert. A photo that looks like three you confirmed gets that food first.
- **Exercises.** Pinned search with muscle and equipment filters, 31 more gym moves (pec deck and cable rear delt fly among them), and 22 calisthenics moves with six ladders to learn them from.
- **One estimated 1RM.** Every screen scores a set the same way, bodyweight moves count your body weight, and cardio sessions show estimated calories.
- **Appearance.** Light, Dark or System in one of seven colors you pick by swatch.
- **Undo** for a cleared set, a deleted weigh-in and a deleted cardio session.
- **Small phones and large text.** More screens hold at 320 dp wide and 200% text.

The full list is in `docs/release-notes/v3.5.md`.

## New in 3.0

Plateline is now Repsilon, with a new icon, a new name, and a launch animation. Updating keeps your log.

- **Stretching.** The third part of the Workout tab's switch. A live player with a get-ready countdown, a continuous timer, paced reps for dynamic moves, and spoken cues. Famous routines (Limber 11, Simple 6, Starting to Stretch, Sun salutation A) and 52 animated moves. Build your own routines, or copy and edit a built-in one.
- **Workout.** Lifting, Cardio and Stretching sit in one segment you can switch mid-lift. Each part's main action and the rest timer live in the bottom bar, so logging a set moves nothing. A pill behind the current set springs to the next one.
- **Upcoming** opens from a row under the day's lifts on the Workout tab. It leads with your next workout and the day it will likely fall on.
- **History.** Week, Month and All. The calendar marks each day with a dot per kind of training, weeks start on Monday, and Month adds sessions per week and the average session of each kind.
- **Exercises.** A muscle map of the day, week or month, a library of gym and bodyweight exercises (each with a how-to and a form figure) found by search or by muscle and equipment, and a 3D form viewer with male and female bodies in athletic, bodybuilder and normal builds (Settings › Appearance › Gender and Build).
- **Swipe left to delete** workouts, cardio, exercises and weigh-ins. Weigh-ins get a Saved · Undo bar.
- **Water goal** follows your body weight and the day's lifting and cardio.
- **Settings** is a short list with sub-pages. Exercises per workout gets an edit mode, and Show plates hides the per-side plate lines.
- **Appearance.** Light, Dark or System, in one of seven colors that tint every page and set the accent: Graphite (plain), Blue, Purple, Pink, Orange, Green and Teal. The tab bar floats as a Liquid Glass capsule.
- **Feel.** A tab bar pill you can hold and drag, swipeable pages, sheets that follow your finger and settle by momentum, and Back that swipes a screen out under your finger. Remove animations in Android turns the motion off.
- **Readability.** Text at 4.5:1 and controls at 3:1 contrast in every theme, and screen reader names on every icon button.

## Features

### Programs
Seven programs: GZCLP (4 days, A1, B1, A2, B2), Bro split (5 days), Push, pull, legs (6 days), Upper, lower (4 days), Full body (3 days), Chest, back, legs (3 days), and Chest and back, arms, legs (3 days). GZCLP runs its T1, T2, and T3 progression with stage changes and resets. Every other program runs a 3-week cycle per exercise: 3×12, then 3×10 one step heavier, then 3×8 two steps heavier, then back to 3×12 at 5 lb over the last cycle's base if every heavy set reached 8.

The app logs a weight and reps for every set, shows plates per side and warm-ups, charts each exercise's top set and estimated 1RM, and runs a rest timer that vibrates with the screen off.

### Adaptive strength and calisthenics
- **Adaptive strength**: tracks estimated 1RM (Epley with RIR) across logged sets of 12 reps or fewer with an asymmetric exponential moving average (α_up = 0.4, α_down = 0.15). Manual weight edits act as strong observations (α = 0.6). When an exercise is updated in one tier (e.g. T2 OHP), suggested weights propagate to sibling tiers (e.g. T1 OHP). A suggestion is one sentence with a Use button, or turn on "Auto-adapt weights" in Settings to apply it at session start. Suggestions only ever raise a weight, after sets that beat the plan; a weak session never lowers one.
- **Calisthenics**: 56 catalog exercises and variations (pull-ups, chin-ups, dips, push-ups, inverted rows, pistol squats, muscle-ups, handstand presses, Nordic curls, hanging raises, one-arm push-ups and pull-ups, and holds such as the plank, side plank, wall sit, dead hang and L-sit). A move on a ladder shows it on its page, easiest to hardest, each step a tap away. Effective load is `factor × bodyweight + addedWeight` (1.0 for pull-ups, 0.95 for dips, 0.65 for push-ups, 0.5 for inverted rows, 0.8 for pistol squats, 0.9 for handstand presses). Progression adds reps up to 3×12, then 5 lb (5 lb less help for an assisted move) or the next harder variation. Charts show absolute e1RM and relative strength (× body weight).
- **One-sided moves**: pistol squats (with their weighted and assisted variants), shrimp squats, Bulgarian split squats, the single-leg deadlift and the single-leg calf raise are done one leg at a time, the side plank is held one side at a time, and the one-arm push-up and pull-up and the single-arm raises, flys and curls one arm at a time. Each set takes one weight and the reps (a side plank's seconds) on the left and on the right, the right starting from the left's, and prints as "25 lb × 10 L, 8 R". Estimated 1RM, records, percentiles and weight suggestions score the lower side, and the muscle map and streak count the set once. An exercise you add yourself stays an ordinary set.
- **Holds**: the plank, side plank, wall sit, dead hang, flexed-arm hang, L-sit, hollow hold, superman hold, wall handstand hold and glute bridge hold are held, not repeated. Each set takes a weight (for a plank, what is added, 0 by default) and the seconds held, typed or timed: tap the timer on the set, feel a buzz at the target, tap again and the seconds fill in. The side plank has a timer for each side; one runs at a time. It prints as "25 lb × 45 s". A hold has no estimated 1RM; its record is a hold no earlier one matched for weight and time, and its chart plots the longest hold of each workout. In a split its weeks are seconds at one weight, and holding every heavy-week target adds weight.

### Top sets
Tap Start or log, then Log top sets, to write a day down as one line per exercise: the weight and reps of your best set, and how many sets you did. The lines start from the plan, so a day that went to plan is one tap per exercise, and you can add any other exercise. No clock runs. Finish asks how long the workout took, starting from an estimate based on the sets you entered. A top set that meets the plan moves that exercise on as a full workout would. The exercise chart draws these days as rings on the same lines, and the muscle map counts every set of each line.

### Quick log
Tap Start or log, then Quick log, for exercise done on a whim, such as push-ups or curls at home: pick an exercise from your recent ones or the list (or type a new one), then sets, reps and an optional weight, filled in from last time. It starts and ends nothing, so it works during a workout too. A bodyweight move counts your body weight as the load, plus anything added; Handstand press is in the list. It is dated now and shows in History as its own small entry, in the exercise chart, estimated 1RM, the muscle map and weekly volume, and it marks the day trained on your streak. It is not a workout, so the week's workout count and gym time leave it out. It never changes your program: no weight goes up, misses or resets, the rotation stays where it was, and it feeds no weight suggestion.

### Strength percentiles
Squat, bench press and deadlift each get a Percentile view, and Exercises › Strength ranks their sum as a competition total: where your best estimated 1RM of the last 90 days falls among lifters of your gender, body weight and age. The curve is the real spread of those lifters, with the share you are ahead of filled in and the 10th, median and 90th marked. Hold and drag along it to read any percentile's weight and its multiple of body weight.

<p>
<img src="docs/images/performance/strength.webp" width="200" alt="Strength: the total's percentile on its curve, each lift's percentile, and who you are compared as">
<img src="docs/images/performance/percentile.webp" width="200" alt="Bench press, Percentile view: the estimated 1RM on the curve of lifters like you">
</p>

The comparison group is each lifter's first raw, drug-tested full meet since 2015 in [OpenPowerlifting](https://www.openpowerlifting.org) (public domain), about 244,000 people. They are people who chose to compete, lifting judged singles, so a gym lifter's estimated 1RM ranks lower here than it would among gym-goers. Body weight is your 7-day average, age comes from a birth year you set on the Strength page (ages 24 to 34 until you do), and height is not used because no meet records it. `tools/strength-norms.py` rebuilds the shipped table from a checkout of the project's data; nothing is fetched by the app.

### Weekly volume
History's week shows volume bars by muscle group (Chest, Back, Quads, Hamstrings, Shoulders, Arms, Core) against weekly targets.

### Cardio
Start one of 59 cardio activities, or one you type in, from a searchable list, or tap one of your last three. A big clock counts up, and an ongoing notification shows the time on the lock screen; the clock runs from the start time in the log, so locking the phone, closing the app, or rebooting keeps the session. Stop opens a sheet to fix the duration and add an optional distance, RPE, and notes. The Cardio page shows this week's total against a weekly goal (2 hr 30 min unless you change it), the last four weeks as bars, quick-start rows, and each session with its pace or speed. Each session and the week also show estimated calories, MET (2024 Compendium of Physical Activities, by speed band for walking, running and cycling with a distance) times your body weight that day in kg times hours, rounded to 10 ("about 370 kcal"); they need a weigh-in on or before that day, custom activities get none, and the estimate is never stored or set against food calories. Log a session you forgot to start with Log past session, and tap any session to edit or delete it.

### History
History opens on a Monday to Sunday week you can page back through: lifting, cardio and stretching time with their split, the days you trained, sets by muscle group, each lift against the same slot last cycle, the body-weight average, and the meal count, each against the week before. Month shows a month of those days and its averages. All lists every workout and cardio session, newest first. Open a workout to see its sets, each with the time since the set before it. Tap Duration to type how long it really took, or pick its end time.

### Body weight, food and water
- **Body weight**: each morning's first weigh-in, a 7-day average, and a daily reminder. Each lift can chart its estimated 1RM as a multiple of body weight.
- **Photo food log**: take one or more photos of each meal (the plate, the drink, the dessert) or pick several from your gallery at once, saved at the earliest photo's capture time. Each photo gets its own guesses, and the meal's calories add them up. The guesses learn your foods: when a new photo looks like three you confirmed, that food comes first and says how often you logged it, including foods you typed yourself. What it learns (each confirmed photo's embedding, capped at 1,000 photos, oldest dropped first) stays in a private file on the phone, never in the log, the backup or the gallery. An on-device model on LiteRT (Meta's PE-Core-T16-384, Apache 2.0) offers its top three of 312 plain foods and dishes for each photo, each with a rough per-serving calorie range by food category (hand-assigned; only the lowest ranges are checked against USDA FoodData Central). It runs offline; photos never leave the phone.
- **Barcode scanner**: Scan barcode, under Packaged food, reads a packaged food's barcode with Google's code scanner (no camera permission) and looks it up on [Open Food Facts](https://world.openfoodfacts.org) (ODbL, see `NOTICE`): its name, brand and calories per serving, with a servings stepper. Saving logs it with its exact calories, in the log, so it survives a restore from the backup.
- **Gallery export**: optionally save a copy of meal photos to `Pictures/Food` (MediaStore, no extra permissions). Deleting a meal removes the gallery copy. Photos in the gallery may be backed up by Google Photos or another backup service on your phone.
- **Water**: a cup you drag to fill, with a live wave, preset amounts, and pace reminders against the day's goal.

### Reminders
Weekday-aware reminders learn your habits with an EMA anchored to minutes since 4:00 AM (so midnight never wraps) and Bayesian shrinkage toward the all-days mean. They nudge you to weigh in, stretch, and log meals (up to 4 meal slots per weekday, 20 minutes after your usual time if no photo is logged). They use fixed times until at least 3 events are recorded.

### Your data
All data stays on the phone, except what you choose to back up to your account, and the barcodes you scan: each scan sends the barcode's digits, and nothing else, to Open Food Facts to look the product up. Optionally, the app also mirrors its log to a folder you share with Syncthing (Settings › Advanced › Sync folder). `docs/log-format.md` describes that log (version 2) for the desktop analysis app.

## Screenshots

These images were rendered from demo data by the Kotlin app's Roborazzi test before the cutover to Flutter (ADR 108). Each screen is in Dark and Blue with Performance motion, then in Liquid Glass with Loaded motion. The Flutter app's goldens live in `flutter/test/*/goldens`; `cd flutter && flutter test --update-goldens <test>` rerenders them.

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

More themes: the Workout tab in other modes and colors.

| Dark, Green | Dark, Graphite | Light, Graphite | Light, Orange | Dark, Purple, Liquid Glass |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/images/themes/dark-green.webp" width="150" alt="Workout tab in Dark with the Green color"> | <img src="docs/images/themes/dark-graphite.webp" width="150" alt="Workout tab in Dark with the Graphite color"> | <img src="docs/images/themes/light-graphite.webp" width="150" alt="Workout tab in Light with the Graphite color"> | <img src="docs/images/themes/light-orange.webp" width="150" alt="Workout tab in Light with the Orange color"> | <img src="docs/images/themes/dark-purple-glass.webp" width="150" alt="Workout tab in Dark with the Purple color and Liquid Glass"> |

The desktop app is the Flutter Linux dashboard (`flutter/lib/desktop`). Run it with `cd flutter && flutter run -d linux`. It reads `~/GZCLP/gzclp-log.jsonl`, or the log you give as its first argument, in the live Omarchy theme. The image shows the earlier Qt app:

<img src="docs/images/desktop.png" alt="Repsilon on the desktop: the Lifting tab with estimated 1RM, weekly volume, stalls, and workout charts under a frosted tab bar">

## Build

Requirements: Flutter (the version is pinned in `flutter/pubspec.yaml`; `mise use -g flutter@3.50.3`), JDK 21 and an Android SDK.

```bash
cd flutter
flutter pub get
flutter test                           # every test
flutter analyze
dart format lib test tool
flutter build apk --debug              # flutter/build/app/outputs/flutter-apk/app-debug.apk
tools/check.sh <test files>            # from the repo root: format, analyze and the named tests in one call
```

Debug builds install as Repsilon test (`dev.gzclp.tracker.debug`) next to the release app, with their own data. Run `cd flutter && flutter run --debug`, or build and then `adb install -r build/app/outputs/flutter-apk/app-debug.apk`. To try one with your log, copy `gzclp-log.jsonl` from the sync folder into a new folder and pick that folder with Restore from a sync folder on the first screen. Picking the real sync folder makes the debug build write its test workouts into it.

For agents working in parallel worktrees: `tools/worktree-setup.sh` prepares a fresh worktree (Orca runs it from `orca.yaml`): it installs the pre-push hook and runs `flutter pub get`, which also writes `flutter/android/local.properties`. `tools/emu.sh` gives each worktree its own emulator, at most `EMU_SLOTS` (default 2) at once:

```bash
tools/emu.sh start    # boot this worktree's AVD (waits for a free slot), print its serial
tools/emu.sh serial   # print the serial of this worktree's running emulator
tools/emu.sh stop     # shut it down and free the slot
tools/emu.sh view     # watch every worktree emulator, view-only (scrcpy)
```

## Comments

New code comments fail CI. `scripts/comments.py check .` compares each file's comment count with `.comment-baseline.json` and fails when one rises. After deleting comments, run `scripts/comments.py check . --update` and commit the lower baseline. Record a non-obvious decision in `docs/adr/`, and file a known hack as an issue labeled `tech-debt`. Doc comments (`/** */`), lint suppressions and license headers don't count.

## Install for friends

No cable or computer needed. The app needs Android 12 or later.

1. Install [Obtainium](https://github.com/ImranR98/Obtainium/releases) (download the APK from its releases page and open it; allow installs from your browser when asked).
2. In Obtainium, tap Add App, paste `https://github.com/ericxu1070/workout-tracker`, and tap Add. Then tap Install.
3. Obtainium checks for new versions and offers each update; tap Update to install it.

The app was called GZCLP before v2.2, then Plateline. If you installed it under either name, keep your setup: the next update installs over it under the new name, Repsilon, with your log intact.

Without Obtainium, download the APK from [Releases](https://github.com/ericxu1070/workout-tracker/releases) and open it; you then install updates by hand the same way.

On first launch, enter your 5-rep maxes and pick a program (see First run below). The sync folder (Settings › Advanced) is optional: without it everything stays on your phone and works the same. A sync folder only matters if you want a copy of your log on a computer through Syncthing.

## Release

Pushing a tag like `v2.1` runs `.github/workflows/release.yml`: it builds the Flutter app (`cd flutter && flutter build apk --release`) signed with the release key, sets `versionName` from the tag and `versionCode` from the commit count through the `VERSION_NAME` and `VERSION_CODE` environment variables (so every later tag on `main` is a higher version; local builds keep the defaults: the pubspec version name and versionCode 100002; the versionCode is 100000 plus the commit count, see `flutter/android/app/build.gradle.kts`), and publishes a GitHub Release with the APK attached. Merging to `main` publishes nothing.

```bash
git tag v2.1 origin/main && git push origin v2.1
```

The key lives in `~/.local/share/workout-tracker-release/` (keystore, password, notes) and in the repository's Actions secrets `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD`, `RELEASE_KEY_ALIAS`, and `RELEASE_KEY_PASSWORD`. Back that folder up: Android installs an update only when it is signed with the same key, so a lost key means everyone uninstalls and starts over. To publish into another repo, set the repository variable `RELEASE_REPO` to `owner/name` and the secret `RELEASE_TOKEN` to a token that can write that repo's contents.

To build a signed APK locally, set `RELEASE_KEYSTORE` to the keystore path and the three other variables to the same values, then run `cd flutter && flutter build apk --release`. Without `RELEASE_KEYSTORE`, release builds are unsigned and debug builds are unchanged.

## Install from a computer

Enable USB debugging on the phone, connect it, then:

```bash
adb install -r flutter/build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -n dev.gzclp.tracker/.MainActivity
```

## First run

1. Enter a 5-rep max for each main lift and pick a program. GZCLP starts T1 at 85% and T2 at 65%; the cycle programs start week 1 at 65%. All rounded to 5 lb. Other exercises ask for a starting weight the first time they come up.
2. Optional: to keep a copy of the log on a computer, choose a sync folder under Settings › Advanced (for example `Documents/GZCLP`) and share it with Syncthing. The app writes `gzclp-log.jsonl` there.
3. Allow notifications when asked, so the rest timer can alert you with the screen off and the 7:00 AM weigh-in reminder can reach you.

After a reinstall, sign in on the first screen and restore your backup. With only a Syncthing copy, tap Restore from a sync folder on that screen and pick the same folder.

In Settings you can switch programs (history and each exercise's progress carry over), add or remove exercises per workout, and change the cycle steps (5 lb upper body, 10 lb lower body, 5 lb per new cycle by default), and set your bar and plates (a 45 lb bar; pairs of 45, 35, 25, 10, 5, and 2.5 lb plates by default). Barbell lifts round each target to the nearest weight those plates make, and every set shows the plates for one side. Progression still counts from the program's own weight.

Version 2 reads only version 2 logs. On first launch it sets an older local log aside as `gzclp-log.jsonl.old`; uninstall first for a clean start.

## Layout

The Flutter app is in `flutter/`. Its code is in `flutter/lib/`:

- `main.dart` starts the app. `app/` holds the app model, the log file, the shell navigation and startup.
- `engine/` holds the program table, the GZCLP progression, the 3-week cycle, plates, and the exercise, activity, MET and strength norm catalogs as pure Dart.
- `log/` holds the event log, its codec, the state fold, the commands that turn taps into events, and per-exercise stats, streaks and goals.
- `account/` holds the Supabase account: Google sign-in, the backup, and lifts shared with friends. `social/` holds the Social screens.
- `home/` and `workout/` hold the Workout tab: the day's plan, the set rows, top sets, quick logs and the rest timer.
- `exercises/` holds the exercise library, each lift's page and the body weight page. `strength_ui/` holds the percentile screens.
- `history/` holds the week, month and all views.
- `cardio/` holds the cardio screen and its math.
- `stretch/` holds the stretching moves, routines, timing and spoken cues; `stretch_ui/` holds the player and its screens.
- `food/` holds the on-device food classifier, calorie estimates, the foods you confirmed and barcode lookups; `food_ui/` holds the camera, the Food tab and the scan sheet.
- `water/` holds the water cup and its screen.
- `form/` holds the 3D figure: its rig and mesh, the pose of each exercise and stretch, and the muscles each works; `form_ui/` draws it.
- `remind/` holds the weekday-aware habit reminders.
- `settings/` holds the saved settings and the carry-over of the old Android preferences; `settings_ui/` holds the Settings pages and the program builder.
- `onboarding/` holds the first-run setup.
- `ui/` holds the shared components, formats, icons, the muscle map and the palettes.
- `platform/` holds the calls into Android: alarms, home-screen widgets, links and sharing.
- `demo/` holds the demo and play histories.
- `desktop/` holds the Linux dashboard.

Beside it, `flutter/android` and `flutter/ios` hold the platform glue (widgets, alarms, legacy preferences). `supabase/` holds the backend. `tools/` holds the scripts.

## License

Repsilon is released under the MIT License (see `LICENSE`). Third-party code, models and data keep their own licenses, listed in `NOTICE` and `flutter/assets/food/LICENSES.md`.
