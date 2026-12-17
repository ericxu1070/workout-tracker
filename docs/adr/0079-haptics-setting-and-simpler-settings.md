# 79. One Haptics switch turns every haptic off, and Settings' root is three short groups

Status: Accepted. Flutter port only (Eric, 2026-12-16); the Kotlin app keeps its Settings.

## Context

Eric, on 2026-12-16, after using the Wave 9 build: "there should be an option in settings overall for haptics, make the settings menu more streamlined and easy as well". The port played haptics from ten files, each calling Flutter's `HapticFeedback` itself, and the only switch was Stretching's, which covers the stretch coach's cues alone. Settings' root held seven groups, most of them one row, with Account first and Program, the page used most, second.

## Decision

- **One helper plays every haptic.** `flutter/lib/ui/haptics.dart` holds `Haptics`, one method for each of Flutter's (`lightImpact`, `mediumImpact`, `heavyImpact`, `selectionClick`, `vibrate`), so each call site keeps the haptic it played, and `heavyClick` for the + menu's release (ADR 49). Each plays nothing while `Haptics.on` is false. `flutter/test/ui/haptics_test.dart` fails on any `HapticFeedback` in `flutter/lib` outside that file, and a second test feeds the same scan a raw call to show it fails.
- **The setting.** `Prefs.haptics`, under `haptics`, on by default, is a key only the Flutter app writes, like `quick_log` (ADR 56). `AppModel` copies it into `Haptics.on` when it starts and on every settings change, as it sets the figure's shape from Appearance. The Stretching page's Haptics switch stays: the stretch coach plays its cues only while both are on.
- **What it does not silence.** The rest-over alarm's vibration (`RestAlarm.kt`) is an alarm the phone plays when the app may be closed, not a touch haptic, so it keeps playing with Haptics off.
- **Settings' root.** Three groups under headers, the most used first, then one row on its own:
  - Training: Program, Lifting, Stretching, Goals. Program shows before any workout too, as after a skipped onboarding (Eric, 2026-12-16: "I cant open setting program without clicking start workout first"): its page writes the same `chooseProgram` the onboarding's Program step writes before a start, and the Starting weights screen starts from the program chosen.
  - App: Reminders, Appearance, and Haptics, a switch with no page of its own. Allow notifications, only while not allowed, is a one-row group right under it, as its accent text has no glyph to line up with.
  - Backup and sync: Account, Advanced (where the sync folder exists).
  - The science behind Repsilon.
  Every page and every row on it is where it was. Advanced keeps its name and its place behind a row (`DESIGN.md` rule 2).
- **Lifting.** The rest timer comes first, then Warm-up sets and Auto-adapt weights, then the bar and plates, the longest group and the least often changed.

## Consequences

- A new haptic is written as `Haptics.<kind>()`; a raw `HapticFeedback` call fails `haptics_test`.
- `Haptics.on` is a static, as `Figure.shape` is: a test that turns it off resets it in `addTearDown`.
- The release on a + menu bubble is the heavier click of ADR 49.
