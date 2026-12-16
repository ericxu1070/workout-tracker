# 78. Onboarding asks less, once, and the first workout asks only for the weights

Status: Accepted. Flutter port (Eric, 2026-12-16). Amends ADR 29 (a saved step this version no longer has) and the Kotlin first-run setup.

## Context

On the Wave 9 build Eric wrote: "if starting weights not entered in onboarding it says it will ask in the first workout, but once finishing the onboarding without entering the weight, it automatically bombards me with program and starting weights again." He also asked for a birth year that can be held and typed, body goals beside the lifting ones, fewer words, bigger pictures, and a monkey test of the whole flow.

Skipping Starting weights left the log without a program start. Home's Start then opened the Starting weights page, which asked for the four 5RMs and for the program again, though onboarding had just asked it.

## Decision

- **The first workout asks only for the weights.** While the log has no program start, Start opens "First workout": the four 5RM rows under the program already chosen (its name and `DayStrip`), never the program picker. The program is chosen in onboarding or in Settings. Start program writes `Commands.setup` as before, so the log is unchanged.
- **Considered: asking each lift's weight inside the workout.** A program start with no 5RMs folds the same in Kotlin and Dart (oracle run over all seven programs, 0 differ), but `started` is `fiveRm.isNotEmpty` on both sides, so such a log never starts and its workout cannot begin. Asking lift by lift needs a new event shape that Kotlin cannot read, so it is left out.
- **A step moves on once.** `Onboarding.next(from)` moves only from the step its button belongs to. A second tap on a button that is sliding away used to skip the next step, and on the last step ended setup.
- **Appearance is cut.** The app does not need a theme to start, and Settings, Appearance keeps it. Reminders ends the setup with "Finish setup". A saved "Look" (a setup killed on Appearance) resumes as done, since Appearance was the last step; any other unknown name still restarts (ADR 29). Reminders stays: the weigh-in and meal reminders are on by default, and the step is where a new user sees that.
- **Birth year.** The year is a field between steppers. A typed year saves as soon as it lies 13 to 90 years back; until then "Enter a year from FIRST to LAST." shows under it, and leaving the field puts the saved year back. Empty is not a year: Clear birth year clears it. Onboarding and the Strength page share the row.
- **Held steppers speed up.** Every repeating stepper fires every 70 ms after a 400 ms hold, as in Kotlin, then every 35 ms after 13 repeats (`Motion.repeatFaster`, `Motion.repeatFast`), so 60 years takes about 3 s.
- **Body goal.** One choice, optional: "Get stronger", "Lose weight" (a cut), "Recomp", "Bulk", each led by a glyph. It is a device setting (`body_goal`, empty until chosen), not a log event, so the log format is unchanged. Goals in Settings shows the same rows. It changes nothing else in the app yet: the app has no calorie or protein target, and `docs/formulas.md` gives no rule a goal would change. A goal that changes advice needs its own sourced formula first.
- **5RM fields keep a decimal as typed.** The fields used to drop every non-digit, so "22.5" read as 225 and could start the program ten times too heavy. A "." or "," now stays, the row does not parse, and Continue or Start program waits. Onboarding says "Enter all four 5RMs to continue." once a field is typed and not all parse.
- **Fewer words.** Each step's line is one short clause.

## Consequences

- The Kotlin app still asks the program again on its Starting weights screen and still has the Appearance step; parity marks both changed.
- A body goal is stored but unused. A later change that uses it must name its source in `docs/formulas.md`.
- Below 320 dp (280 dp at 200% text) the Goals rows and "Bodybuilder" do not fit; 320 dp is the floor (`DESIGN.md`).

## Code paths

- `flutter/lib/onboarding/onboarding.dart`, `onboarding_screen.dart`
- `flutter/lib/settings_ui/setup_screen.dart` (`SetupScreen`, `FiveRmRows`), `settings_screen.dart` (`BodyGoal`, `BodyGoalRows`)
- `flutter/lib/strength_ui/strength_screen.dart` (`birthYearRows`, `BirthYear`)
- `flutter/lib/ui/components.dart` (`Pressable`, `MiniStep`), `flutter/lib/ui/theme.dart` (`Motion`)
- `flutter/lib/settings/prefs.dart` (`bodyGoal`)
- `flutter/test/onboarding/onboarding_test.dart`, `onboarding_golden_test.dart`, `flutter/test/settings_ui/setup_test.dart`, `flutter/test/ui/controls_test.dart`, `flutter/test/platform/ios_test.dart`
