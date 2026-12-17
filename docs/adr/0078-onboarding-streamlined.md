# 78. Onboarding asks less and once, goals come first, and no numbers are needed to start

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

Then, on the same build: "the fact you have to input 5rm to start is not good, what if the person has never worked out, make them choose their goals first, then based on that offer splits, or also a button to show all splits, or create their own split before they even start their first workout."

## Decision

- **No numbers are needed to start.**
  - Skip on Starting weights writes `Commands.setupLight`: the same `program_start`, `increments` and `exercise_define` lines as `Commands.setup`, then a `progression` `initial` line for every exercise of every day of the program, through `Commands.startingWeight`. No new event shape.
  - The first weights (`Commands.firstWeight`): 45 lb, the empty bar, on a barbell lift; 95 lb on the deadlift; no added weight on a bodyweight move; 10 lb on anything else. They are a light start the program raises, not a measured load (`docs/formulas.md` section 28).
  - `started` is `fiveRm.isNotEmpty` on both sides, so the four main lifts' first weights stand in their 5RMs in `program_start`. An oracle run over a light start of every preset and a copied program, each followed by `session_start`, found 0 differences, with `started=true` and the workout active in Kotlin too.
  - The first workout then opens with nothing asked: no 5RM, and no starting-weight sheet, since every exercise has a weight.
  - Someone who knows their numbers types their 5RMs, any of them (Eric 2026-12-16). Continue and Start program write `Commands.startProgram`: `Commands.setup`'s lines for the lifts typed, then a `progression` `initial` line for every exercise of the program, from its lift's 5RM where one was typed (`Commands.fromFiveRm`) and its first weight otherwise. So no workout asks a weight, accessories included, and the workout starts at the weights the rows showed. A lift left empty writes its first weight as its 5RM in `program_start`, as a light start does. With four 5RMs typed this writes `Commands.setup`'s lines plus the accessories' `initial` lines.
  - The rows are only the lifts the program's days use: a built program of squat, bench press and deadlift asks three, a program with none of the four main lifts asks none. Under each typed row the weights it gives each of its exercises: "T1 190 lb · T2 145 lb" on GZCLP, "3×5 at 205 lb" for a built program's exercise, "Week 1 at 145 lb" on a 3-week cycle. Before, a built program's rows said nothing, and its workout asked each weight again at 45 lb.
  - Setup left before Starting weights still meets Starting weights at the first workout. Start program there now also works with every field empty, as a light start.
  - A program picked on the Program step after the start (Back from a later step) writes `Commands.chooseLight`, which gives the new program's exercises their first weights too.
- **Goals come before Program.**
  - The steps run Account, Goals, Program, Starting weights, Your body, Body weight, Reminders. Saved step names are unchanged, so a carried-over setup resumes where it stood.
  - Before the start, a body goal picked on Goals chooses that goal's first suggested program, so the Program step opens on it.
- **The Program step suggests.**
  - Two presets for the goal, each with its day figures and a one-line reason: Get stronger, GZCLP and Full body; Lose weight and Recomp, Full body and Upper, lower; Bulk, Upper, lower and Push, pull, legs; no goal, Full body and GZCLP. The reasons restate how often each trains a muscle (`docs/formulas.md` sections 22 and 28); which goal gets which program has no source and is a choice for Eric.
  - "Show all programs" opens the full picker in place.
  - "Build your own program" opens the program builder before the start, through `SettingsNav.buildProgram`, which completes with the program made, now the one in use. W10-E replaces what is behind it and keeps that signature.
  - Programs of the user's own are listed first.
- **Setup left early meets Starting weights once, without the program asked again.** While the log has no program start, Start still opens Starting weights: the four 5RM rows, then the program already chosen as one row (its name and `DayStrip`). A tap on the row opens the picker in place. The program is shown, not asked again.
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
  - Apart from the programs the setup suggests for it, it changes nothing in the app yet. The app has no calorie or protein target, and `docs/formulas.md` has no other rule a goal would change. A goal that changes advice needs its own sourced formula first.
- **The first weigh-in is a weight, not a guess.** With no weigh-in today, the scale starts at 170 lb. "Save 170.0 lb" now waits until the weight is moved. One tap on the primary button used to log the guess.
- **5RM fields keep a decimal as typed.**
  - The fields used to drop every non-digit, so "22.5" read as 225 and could start the program ten times too heavy.
  - A "." or "," now stays in the field, the row does not parse, and Continue and Start program wait.
  - A typed field that does not parse says "A 5RM is 20 to 1500 lb." (Eric 2026-12-16; it said "Enter all four 5RMs to continue.").
- **Fewer words.**
  - Each step's line is one short clause.
  - Program's "You can build your own program once you have started." is gone: the step offers it.

## Consequences

- The Kotlin app still needs four 5RMs to start, and asks every one of them whatever the program, still asks for the program again on its Starting weights screen, still has the Appearance step and still saves a guessed weigh-in. Parity marks each as changed. It reads a light start's log as Dart does.
- A light start's `program_start` holds first weights where a 5RM would be. Nothing reads them but `started`, the digest and Starting weights' read-only list, which shows them as the weights the lifts started at.
- A body goal is stored and used only to order the setup's program suggestions. A later change that uses it must name its source in `docs/formulas.md`.
- Below 320 dp (280 dp at 200% text), the Goals rows and "Bodybuilder" do not fit. 320 dp is the floor (`DESIGN.md`).

## Code paths

- `flutter/lib/onboarding/onboarding.dart`, `onboarding_screen.dart`
- `flutter/lib/log/commands.dart` (`setupLight`, `startProgram`, `fromFiveRm`, `chooseLight`, `lightWeights`, `firstWeight`), `flutter/lib/settings_ui/setup_screen.dart` (`programLifts`, `typedFiveRms`, `FiveRmRows`)
- `flutter/lib/settings_ui/setup_screen.dart` (`SetupScreen`, `FiveRmRows`), `body_goal.dart` (`BodyGoal`, `BodyGoalTiles`, `programReasons`), `settings_nav.dart` (`buildProgram`), `settings_screen.dart` (Goals page)
- `flutter/lib/settings/science.dart`, `docs/formulas.md` section 28
- `flutter/lib/strength_ui/strength_screen.dart` (`birthYearRows`, `BirthYear`)
- `flutter/lib/ui/components.dart` (`Pressable`, `MiniStep`, `VisualTile`), `flutter/lib/ui/theme.dart` (`Motion`)
- `flutter/lib/settings/prefs.dart` (`bodyGoal`)
- `flutter/test/log/setup_light_test.dart`, `flutter/test/onboarding/onboarding_test.dart`, `onboarding_golden_test.dart`, `flutter/test/settings_ui/setup_test.dart`, `flutter/test/strength_ui/strength_screen_test.dart`, `flutter/test/ui/controls_test.dart`, `flutter/test/platform/ios_test.dart`
