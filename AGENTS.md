# Repsilon for coding agents

Repsilon is a Flutter app (Android and iOS) for lifting, cardio, stretching, body weight, food and water. The app is in `flutter/`. Everything the user does is saved as events in a log file on the phone, and every screen is computed from that log.

## Where to change what

| Task | Files |
|---|---|
| Add a training plan | `flutter/lib/engine/presets.dart` (add to `Programs.all`; every picker lists it by itself) and its row in `flutter/test/settings_ui/day_focus_test.dart` |
| Write a plan the user imports in the app, with no code change | a JSON file in the format of `docs/plan-format.md` |
| Add an exercise | `Catalog.added` in `flutter/lib/engine/programs.dart`, its muscles in `flutter/lib/log/muscles.dart`, its text in `flutter/lib/exercises/descriptions.dart`, its figure in `flutter/lib/form/accessories.dart` (a hold: `holds.dart`), and for a bodyweight one its load in `flutter/lib/log/load.dart` (on a bar, rings or wheel: `needsApparatus` in `flutter/lib/settings_ui/day_planner.dart`) |
| Add a screen | a file in its feature's folder in `flutter/lib/`, opened from `flutter/lib/app/pages.dart` (settings pages: `flutter/lib/settings_ui/settings_nav.dart`), and a layout test like `flutter/test/home/fit_test.dart` |
| Change a color | `Palettes` and `Tint` in `flutter/lib/ui/theme.dart` |
| Change the app's name or ID | `flutter/app.properties`, which the Android and iOS builds and the release read (a fork: `docs/releasing.md`) |

## Add a plan

Append this to `Programs.all`:

```dart
Program('machine-cable', 'Machines and cables', [
  _day('a', 'Full body A', ['leg_press', 'machine_chest_press', 'machine_row']),
  _day('b', 'Full body B', ['leg_curl', 'machine_shoulder_press', 'cable_curl']),
  _day('c', 'Full body C', ['hack_squat', 'lat_pulldown', 'tricep_pushdown']),
]),
```

- The plan's ID has a hyphen: without one it could hide a program the user made with the same name.
- `_day` gives each exercise 3 sets of 12 one workout, 3 of 10 the next, then 3 of 8, heavier each time; the app calls these weeks. For other sets and reps, use `ProgramDay` with `Slot(id, Tier.custom, Wave(3, [8, 8, 8]), RepsPlan(12, 5))`: 3 sets of 8, up to 12 reps, then 5 lb more. A user can swap such an exercise during a workout, but not take it out of the plan's day.
- List the exercise IDs by equipment instead of reading the catalog (`bodyweight` is every exercise with no `equipment`):
  `perl -0777 -ne 'while (/Move\(\s*.(\w+).,(.*?)\),?\n/gs) { $i = $1; $e = $2 =~ /Equipment\.(\w+)/ ? $1 : "bodyweight"; $h{$e} .= " $i" } print "$_:$h{$_}\n" for sort keys %h' flutter/lib/engine/programs.dart`
- Cover chest, back, shoulders, arms and legs across the days, as every preset does.
- Check it: `tools/check.sh test/engine test/settings_ui test/onboarding`. These are the tests a new plan can break most easily; CI runs them all.

## Set up and check

Needs Flutter at the version in `flutter/pubspec.yaml`; a build also needs JDK 21 and the Android SDK, or Xcode.

- `tools/check.sh <test paths>`: packages, format, analyze, design check and those tests. With no path it runs every test, which takes minutes. It prints only what fails. Fix format with `dart format lib test` in `flutter/`.
- `cd flutter && flutter run --debug`: the app on a phone or emulator, beside the released one.

## Do not open

Generated or huge: `flutter/lib/ui/muscle_paths.dart`, `flutter/lib/engine/strength_norms.dart`, `flutter/assets/`, `flutter/test/fixtures/`, `flutter/pubspec.lock`.

## Rules

- Saved logs must stay readable. Never rename or remove an event, a field, or the ID of a plan, day or exercise. A new event field is optional, and an old log without it reads as before (`flutter/lib/log/events.dart`).
- Colors, text styles, spacing, corners and controls come from `flutter/lib/ui/`: `theme.dart`, `components.dart` and `sheets.dart`. No numbers or Material colors of your own.
- Look at every changed screen in light and dark, and at 320 dp wide with 200% text. Nothing may be cut off or overlap.
- A bug fix or new logic comes with a test. No em dash in code or text.
