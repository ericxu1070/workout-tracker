# 78. Onboarding asks less, once, and the first workout asks only for the weights

Status: Accepted. Flutter port (Eric, 2026-12-16). Amends ADR 29 (a saved step this version no longer has) and the Kotlin first-run setup.

## Context

On the Wave 9 build Eric wrote: "if starting weights not entered in onboarding it says it will ask in the first workout, but once finishing the onboarding without entering the weight, it automatically bombards me with program and starting weights again." He also asked for:

- a birth year that can be held and typed,
- body goals beside the lifting ones,
- fewer words and bigger pictures,
- a monkey test of the whole flow.

Reproduced in widget tests:

1. Skip Starting weights and finish setup. Home shows, so nothing opens at once.
2. Tap Start workout. The Starting weights page opens and asks for the four 5RMs and for the program, in one list. Onboarding had just asked for the program.

## Decision

- **The first workout asks only for the weights.**
  - While the log has no program start, Start opens Starting weights: the four 5RM rows, then the program already chosen as one row (its name and `DayStrip`). A tap on the row opens the picker in place. A pick writes `ProgramChosen` and closes it.
  - The program is shown, not asked again. It can still be changed before the start, which matters because Settings has no Program row until then.
  - Start program writes `Commands.setup` as before, so the log is unchanged.
- **Not done: asking each lift's weight inside the workout.**
  - A program start with no 5RMs folds the same in Kotlin and Dart: an oracle run over all seven programs found 0 differences.
  - But `started` is `fiveRm.isNotEmpty` on both sides, so such a log never starts and its workout cannot begin.
  - Asking lift by lift would need a new event, or a change to what `started` means on both sides. That is a log change for Eric to choose, not part of this fix.
- **A step moves on once.** `Onboarding.next(from)` moves only from the step its button belongs to. A second tap on a button already sliding away used to skip the next step, and on the last step it ended setup.
- **Appearance is cut.**
  - The app does not need a theme to start, and Settings, Appearance keeps it. Reminders now ends setup with "Finish setup".
  - A saved "Look" (setup killed on Appearance) resumes as done, since Appearance was the last step. Any other unknown name still restarts setup (ADR 29).
  - Reminders stays: the weigh-in and meal reminders are on by default, and this step is where a new user sees that.
- **Birth year.**
  - The year is a field between steppers. A typed year saves as soon as it lies 13 to 90 years back.
  - Until then, "Enter a year from FIRST to LAST." shows under it. Leaving the field puts the saved year back.
  - An empty field is not a year: "Clear birth year" clears it.
  - Each step counts from the year it set last, not the one last drawn, so a held stepper never repeats a year when frames come slower than its repeats. Onboarding and the Strength page share the row.
- **Held steppers speed up.** A held repeating stepper fires every 70 ms after a 400 ms hold, as in Kotlin. After 13 repeats it fires every 35 ms (`Motion.repeatFaster`, `Motion.repeatFast`), so 60 years takes about 3 s.
- **Body goal.**
  - One optional choice of four big picture tiles (`VisualTile`, now with `selected`): "Get stronger", "Lose weight" (a cut), "Recomp" and "Bulk".
  - It is saved as a device setting, `body_goal` (empty until chosen), not as a log event, so the log format is unchanged. Settings, Goals shows the same tiles.
  - It changes nothing else in the app yet. The app has no calorie or protein target, and `docs/formulas.md` has no rule a goal would change. A goal that changes advice needs its own sourced formula first.
- **The first weigh-in is a weight, not a guess.** With no weigh-in today, the scale starts at 170 lb. "Save 170.0 lb" now waits until the weight is moved. One tap on the primary button used to log the guess.
- **5RM fields keep a decimal as typed.**
  - The fields used to drop every non-digit, so "22.5" read as 225 and could start the program ten times too heavy.
  - A "." or "," now stays in the field, the row does not parse, and Continue and Start program wait.
  - Onboarding says "Enter all four 5RMs to continue." once a field is typed and not every one parses.
- **Fewer words.**
  - Each step's line is one short clause.
  - Program's "You can build your own program once you have started." shows only before the start.

## Consequences

- The Kotlin app still asks for the program again on its Starting weights screen, still has the Appearance step and still saves a guessed weigh-in. Parity marks each as changed.
- A body goal is stored but not used. A later change that uses it must name its source in `docs/formulas.md`.
- Below 320 dp (280 dp at 200% text), the Goals rows and "Bodybuilder" do not fit. 320 dp is the floor (`DESIGN.md`).

## Code paths

- `flutter/lib/onboarding/onboarding.dart`, `onboarding_screen.dart`
- `flutter/lib/settings_ui/setup_screen.dart` (`SetupScreen`, `FiveRmRows`), `body_goal.dart` (`BodyGoal`, `BodyGoalTiles`), `settings_screen.dart` (Goals page)
- `flutter/lib/strength_ui/strength_screen.dart` (`birthYearRows`, `BirthYear`)
- `flutter/lib/ui/components.dart` (`Pressable`, `MiniStep`, `VisualTile`), `flutter/lib/ui/theme.dart` (`Motion`)
- `flutter/lib/settings/prefs.dart` (`bodyGoal`)
- `flutter/test/onboarding/onboarding_test.dart`, `onboarding_golden_test.dart`, `flutter/test/settings_ui/setup_test.dart`, `flutter/test/strength_ui/strength_screen_test.dart`, `flutter/test/ui/controls_test.dart`, `flutter/test/platform/ios_test.dart`
