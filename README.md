<h1 align="center">Repsilon</h1>

<p align="center"><b>The workout tracker you can make your own.</b></p>

<p align="center">Lifting, cardio, stretching, food and water. No account needed.</p>

<p align="center">
  <a href="https://github.com/ericxu1070/workout-tracker/actions/workflows/ci.yml?query=branch%3Amain"><img src="https://img.shields.io/github/actions/workflow/status/ericxu1070/workout-tracker/ci.yml?branch=main&label=CI" alt="CI"></a>
  <a href="https://github.com/ericxu1070/workout-tracker/releases/latest"><img src="https://img.shields.io/github/v/release/ericxu1070/workout-tracker?label=release" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://cdn.jsdelivr.net/gh/ericxu1070/workout-tracker@main/docs/film.mp4"><img src="docs/images/film.webp" width="95%" alt="Play the Repsilon film, 70 seconds with sound"></a>
</p>

<!-- hero: start -->
<p align="center">
  <img src="docs/images/performance/muscle-map.webp" width="31%" alt="The Exercises tab: the muscles worked this week on a body map">
  <img src="docs/images/performance/exercise.webp" width="31%" alt="The Squat page: its figure, how to do it, and the muscles it works">
  <img src="docs/images/performance/library.webp" width="31%" alt="The Exercises tab scrolled to its lifts, each with its figure and best set">
</p>
<!-- hero: end -->

**[Download for Android](https://github.com/ericxu1070/workout-tracker/releases/latest)** · **[Make it yours](#make-it-yours)** · **[Screens](docs/screens.md)**

Needs Android 12 or later on a 64-bit ARM phone. Download the APK from the release and open it. To get updates, add `https://github.com/ericxu1070/workout-tracker` in [Obtainium](https://github.com/ImranR98/Obtainium/releases). An app installed as GZCLP or Plateline updates in place and keeps its log.

There is no App Store release. To use Repsilon on an iPhone, [build it](#build) with Xcode.

## What it does

- **Lifting.** Pick a training plan or build your own. The app sets the weight for each set and shows the plates per side.
- **Cardio and stretching.** Log cardio against a weekly goal, and follow a stretching routine, built in or your own.
- **Food, water and body weight.** Log a meal from a photo or a barcode, water by the cup, and your weight as a 7-day average.
- **Progress.** See each week and month, your sets by muscle group, and how your lifts rank against powerlifting meet results.
- **Your data.** Your log is a file on your phone. Signing in is optional, and adds a backup and friends.

Weights are in pounds. The app does not have kilograms.

<p align="center">
  <a href="docs/screens.md"><img src="docs/images/themes/dark-pine.webp" width="150" alt="Home: the next workout with its lifts, and Start workout"></a>
  <a href="docs/screens.md"><img src="docs/images/performance/history-week.webp" width="150" alt="Progress, Week: time by kind against last week, the calendar, and sets by muscle group"></a>
  <a href="docs/screens.md"><img src="docs/images/performance/stretching.webp" width="150" alt="Stretching: your routines and the built-in ones"></a>
  <a href="docs/screens.md"><img src="docs/images/performance/water.webp" width="150" alt="Water: the cup at its size, the day's total against its goal, and the log"></a>
</p>

## Make it yours

There are two ways to give Repsilon your own training plan, which the app calls a program. The first needs no code and no build.

### Import a plan

Plan import is not in v4.1.1. It needs a newer release, or [your own build](#build).

1. Give this prompt to any AI agent that can open links:

   ```text
   Read https://github.com/ericxu1070/workout-tracker/blob/main/docs/plan-format.md
   Ask me about my goals, training days and equipment,
   then write my plan as a JSON file in that format.
   ```

2. Save the file on your phone. Its name must end in `.json` or `.txt`.
3. In the app, open **Settings**, **Program**, **New program**, **Import a plan**, and pick the file.
4. Check the plan, then tap **Save program**.
5. Pick your new program on the **Program** page. Until then, the app keeps the one you had.

A file can be up to 64 KB, with 1 to 7 workouts and about 150 exercises in all. If it names weekdays, it must name one for each workout. The [plan file format](docs/plan-format.md) lists every field and exercise ID, so you can also write the file by hand.

### Fork the app

Change anything: the plans, the exercises, the screens, the colors.

1. Clone the repo. To keep your changes on GitHub, fork it first and clone your fork instead.

   ```bash
   git clone --depth 1 https://github.com/ericxu1070/workout-tracker.git
   cd workout-tracker
   ```

2. Open the folder in a coding agent and paste this prompt:

   ```text
   Read AGENTS.md.
   Ask me about my goals, training days and equipment,
   then add my plan and run the checks.
   ```

3. [Build it](#build) and run it on your phone.

To publish your fork, give it its own [name, ID, signing key and server](docs/releasing.md#release-a-fork).

## Build

You need Flutter at the version in `flutter/pubspec.yaml`. For Android, add JDK 21 and an Android SDK. The Android app runs only on 64-bit ARM. For an iPhone, add Xcode on a Mac.

With a phone connected, or an emulator or simulator open:

```bash
cd flutter
flutter pub get
flutter run --debug
```

To run it on a real iPhone, set `IOS_APP_ID` in `flutter/app.properties` to an ID of your own, then pick your signing team in Xcode.

On Android this installs "Repsilon test" (`dev.gzclp.tracker.debug`) beside the released app, with a log of its own. **Load play data** on the first screen fills it with made-up training.

> [!WARNING]
> Do not pick your real sync folder in a debug build. The debug build writes test workouts into it.

To try a debug build with your own log on Android, copy `gzclp-log.jsonl` from the sync folder into a new folder. Then tap **Restore from a sync folder** on the first screen and pick the new folder.

## How it's organized

Everything you do is saved as an event in one log file, and every screen is computed from that log. The app is in `flutter/`:

| Folder | What is in it |
|---|---|
| `lib/engine/` | Training plans, exercises, and the rules that set the next weight |
| `lib/log/` | The events, and what the app computes from them |
| `lib/form/` | The 3D figures that show each exercise |
| `lib/ui/` | Colors, text styles and shared controls |
| `lib/workout/`, `lib/cardio/`, `lib/food_ui/` and the rest | The screens, one folder per feature |
| `test/` | Tests, in the same folders as `lib/` |

[AGENTS.md](AGENTS.md) says which file to change for a plan, an exercise, a screen or a color.

## Contributing

Report a bug or suggest an idea in the [issues](https://github.com/ericxu1070/workout-tracker/issues). For code, read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## License

[MIT](LICENSE). Third-party code, models and data keep their own licenses, listed in [NOTICE](NOTICE) and [flutter/assets/food/LICENSES.md](flutter/assets/food/LICENSES.md).
