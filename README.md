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
- **Appearance.** Light, Dark or System, in one of seven colors that tint every page and set the accent: Graphite (plain), Blue, Purple, Pink, Orange, Green and Teal. Motion is Performance (flat and fast, the default) or Loaded: Liquid Glass bars and sheets, plus haptics, a sloshing rest bar, and a pour into the water ring.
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
Tap Start or log, then Quick log, for exercise done on a whim, such as push-ups or curls at home: pick an exercise (or type a new one), then sets, reps and an optional weight. A bodyweight move counts your body weight as the load, plus anything added; Handstand press is in the list. It is dated now and shows in History as its own small entry, in the exercise chart, estimated 1RM, the muscle map and weekly volume. It never changes your program: no weight goes up, misses or resets, the rotation stays where it was, and it feeds no weight suggestion.

### Strength percentiles
Squat, bench press and deadlift each get a Percentile view, and Exercises › Strength ranks their sum as a competition total: where your best estimated 1RM of the last 90 days falls among lifters of your gender, body weight and age. The curve is the real spread of those lifters, with the share you are ahead of filled in and the 10th, median and 90th marked. Hold and drag along it to read any percentile's weight and its multiple of body weight.

<p>
<img src="docs/images/performance/strength.webp" width="200" alt="Strength: the total's percentile on its curve, each lift's percentile, and who you are compared as">
<img src="docs/images/performance/percentile.webp" width="200" alt="Bench press, Percentile view: the estimated 1RM on the curve of lifters like you">
</p>

The comparison group is each lifter's first raw, drug-tested full meet since 2015 in [OpenPowerlifting](https://www.openpowerlifting.org) (public domain), about 244,000 people. They are people who chose to compete, lifting judged singles, so a gym lifter's estimated 1RM ranks lower here than it would among gym-goers. Body weight is your 7-day average, age comes from a birth year you set on the Strength page (ages 24 to 34 until you do), and height is not used because no meet records it. `tools/strength-norms.py` rebuilds the shipped table from a checkout of the project's data; nothing is fetched by the app.

### Open workouts and weekly volume
Tap Start or log, then Open workout, to train freely without advancing your program. Exercises prefill weights from the adaptive model and recalculate the weight when the target reps change. Weekly volume bars by muscle group (Chest, Back, Quads, Hamstrings, Shoulders, Arms, Core) run against weekly targets. At the end, the app asks whether the workout counts toward your program.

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
All data stays on the phone, except what you choose to back up to your account or write to Android Health Connect, and the barcodes you scan: each scan sends the barcode's digits, and nothing else, to Open Food Facts to look the product up. Optionally, the app also mirrors its log to a folder you share with Syncthing (Settings › Advanced › Sync folder). `docs/log-format.md` describes that log (version 2) for the desktop analysis app.

## Screenshots

Rendered by the Roborazzi screenshot test (`ScreenShots.kt`) from its demo data. Each screen in Dark and Blue with Performance motion, then in Liquid Glass with Loaded motion.

| Workout | Start or log | In progress | History week |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/performance/workout.webp" width="190" alt="The Workout tab: the next workout under its day streak"> | <img src="docs/images/performance/start-menu.webp" width="190" alt="The Start or log menu: Quick log, Log top sets, Open workout, Start workout"> | <img src="docs/images/performance/sets.webp" width="190" alt="A workout in progress: sets, plates per side, and the rest timer"> | <img src="docs/images/performance/history-week.webp" width="190" alt="History week: time by kind, the calendar, sets by muscle group"> |
| <img src="docs/images/loaded/workout.webp" width="190" alt="The Workout tab: the next workout under its day streak in Liquid Glass"> | <img src="docs/images/loaded/start-menu.webp" width="190" alt="The Start or log menu: Quick log, Log top sets, Open workout, Start workout in Liquid Glass"> | <img src="docs/images/loaded/sets.webp" width="190" alt="A workout in progress: sets, plates per side, and the rest timer in Liquid Glass"> | <img src="docs/images/loaded/history-week.webp" width="190" alt="History week: time by kind, the calendar, sets by muscle group in Liquid Glass"> |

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

The desktop app (`desktop/`) reads the synced log, in the phone's themes and Liquid Glass:

<img src="docs/images/desktop.png" alt="Repsilon on the desktop: the Lifting tab with estimated 1RM, weekly volume, stalls, and workout charts under a frosted tab bar">

## Build

Requirements: JDK 21 and an Android SDK with `platforms;android-35` and `build-tools;35.0.0`. The Gradle wrapper downloads Gradle itself.

```bash
eval "$(mise env -s bash)"            # sets ANDROID_HOME on this machine
echo "sdk.dir=$ANDROID_HOME" > local.properties
./gradlew testDebugUnitTest            # every unit, Robolectric, and Compose UI test
./gradlew assembleDebug                # app/build/outputs/apk/debug/app-debug.apk
```

While developing, run the debug-variant tasks only. `./gradlew test` also runs `testReleaseUnitTest`, which compiles the app a second time; CI and the release build run it.

Debug builds install as Repsilon test (`dev.gzclp.tracker.debug`) next to the release app, with their own data (`./gradlew installDebug`). To try one with your log, copy `gzclp-log.jsonl` from the sync folder into a new folder and pick that folder with Restore from a sync folder on the first screen. Picking the real sync folder makes the debug build write its test workouts into it.

Screenshots of every screen in every theme:

```bash
./gradlew recordRoborazziDebug -PgzclpShots=/path/to/shots
```

`-PgzclpFontScale=1.3` renders every screenshot at that system font size, to catch truncation. `-PgzclpMonkey=2000` lengthens `MonkeyTest`'s run, and `-PgzclpMonkeyShots=/path` saves every 20th screen of it.

The debug build's `FormBench` activity plays one move full screen and times it (its class comment has the `adb shell am start` lines). `adb logcat -s FormBench` shows the first open split into reading the mesh (none for the pieces) and solving the move.

For agents working in parallel worktrees: `tools/worktree-setup.sh` prepares a fresh worktree (Orca runs it from `orca.yaml`): it writes `local.properties`, installs the pre-push hook, then runs a test compile. `tools/emu.sh` gives each worktree its own emulator, at most `EMU_SLOTS` (default 2) at once:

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

On first launch, enter your 5-rep maxes and pick a program (see First run below). The sync folder (Settings › Advanced) and Health Connect are optional: without them everything stays on your phone and works the same. A sync folder only matters if you want a copy of your log on a computer through Syncthing.

## Release

Pushing a tag like `v2.1` runs `.github/workflows/release.yml`: it builds the release APK signed with the release key, sets `versionName` from the tag and `versionCode` from the commit count through the `VERSION_NAME` and `VERSION_CODE` environment variables (so every later tag on `main` is a higher version; local builds keep the defaults, 2.0 and 2), and publishes a GitHub Release with the APK attached. Merging to `main` publishes nothing.

```bash
git tag v2.1 origin/main && git push origin v2.1
```

The key lives in `~/.local/share/workout-tracker-release/` (keystore, password, notes) and in the repository's Actions secrets `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD`, `RELEASE_KEY_ALIAS`, and `RELEASE_KEY_PASSWORD`. Back that folder up: Android installs an update only when it is signed with the same key, so a lost key means everyone uninstalls and starts over. To publish into another repo, set the repository variable `RELEASE_REPO` to `owner/name` and the secret `RELEASE_TOKEN` to a token that can write that repo's contents.

To build a signed APK locally, set `RELEASE_KEYSTORE` to the keystore path and the three other variables to the same values, then run `./gradlew assembleRelease`. Without `RELEASE_KEYSTORE`, release builds are unsigned and debug builds are unchanged.

## Install from a computer

Enable USB debugging on the phone, connect it, then:

```bash
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n dev.gzclp.tracker/.MainActivity
```

## First run

1. Enter a 5-rep max for each main lift and pick a program. GZCLP starts T1 at 85% and T2 at 65%; the cycle programs start week 1 at 65%. All rounded to 5 lb. Other exercises ask for a starting weight the first time they come up.
2. Optional: to keep a copy of the log on a computer, choose a sync folder under Settings › Advanced (for example `Documents/GZCLP`) and share it with Syncthing. The app writes `gzclp-log.jsonl` there.
3. Allow notifications when asked, so the rest timer can alert you with the screen off and the 7:00 AM weigh-in reminder can reach you.

After a reinstall, sign in on the first screen and restore your backup. With only a Syncthing copy, tap Restore from a sync folder on that screen and pick the same folder.

To send workouts, cardio, and weigh-ins to Health Connect, turn on Health Connect in Settings and allow access. From then on, each finished workout becomes a strength-training session (one segment per set with its reps, every set's weight in the notes), each finished cardio session becomes an exercise session of its activity's type (distance, pace or speed, and RPE in the notes), and each weigh-in becomes a weight record; editing or deleting a cardio session or weigh-in updates Health Connect too. The app only writes and never reads. Workouts, cardio, and weigh-ins from before you turned it on are not sent. Without Health Connect, or with access denied, everything else works the same.

In Settings you can switch programs (history and each exercise's progress carry over), add or remove exercises per workout, and change the cycle steps (5 lb upper body, 10 lb lower body, 5 lb per new cycle by default), and set your bar and plates (a 45 lb bar; pairs of 45, 35, 25, 10, 5, and 2.5 lb plates by default). Barbell lifts round each target to the nearest weight those plates make, and every set shows the plates for one side. Progression still counts from the program's own weight.

Version 2 reads only version 2 logs. On first launch it sets an older local log aside as `gzclp-log.jsonl.old`; uninstall first for a clean start.

## Layout

- `engine/` holds the program table, the GZCLP progression, the 3-week cycle, the adaptive strength model, and the exercise, calisthenics, cardio, and strength norm catalogs as pure Kotlin.
- `log/` holds the event log, its JSON codec, the state fold, commands that turn taps into events, calisthenics effective load scoring, per-exercise stats, weekly volume tracking, streaks, and water goals.
- `sync/` mirrors the log into the shared folder.
- `account/` holds the Supabase account: Google sign-in, the backup, lifts shared with friends, Social, challenges, and push notifications.
- `rest/` holds the rest alarm and its notifications.
- `cardio/` holds the notification for the cardio session in progress.
- `remind/` holds weekday-aware EMA habit reminders for weigh-in, meals, stretching, and water.
- `food/` keeps meal photos in app-private storage, gallery export via MediaStore, on-device LiteRT food classification and calorie estimation, the foods you confirmed, and barcode lookups.
- `form/` holds the 3D figure: its rig and skinned mesh, the pose and motion of each exercise and stretch, where each is felt, and the muscles each works.
- `stretch/` holds 52 stretching moves, routines, the guided player's timing, and its spoken cues, tones, and haptics.
- `health/` turns finished workouts, cardio sessions, and weigh-ins into Health Connect records, and holds the privacy note Health Connect shows.
- `ui/` holds the Compose screens (workouts, open sessions, cardio, water tracker canvas, guided stretching player, history, food log, Social, settings), the figure's renderer, and the light and dark palettes, one per color.
- `desktop/` holds the standalone Qt6/QML desktop app, with Lifting, Cardio, Stretching, and Body tabs.
