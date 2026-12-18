# 78. Onboarding asks less and once, goals come first, and no numbers are needed to start

Status: Accepted. Flutter port (Eric, 2026-12-16). Amends ADR 29 (saved steps this version no longer has) and the Kotlin first-run setup. Amended in place by W11-E (Eric, 2026-12-16): level, goal and time questions, one suggested plan, the profile asked when it matters, and a step log. Amended by W12-A (Eric, 2026-12-17): the one-answer steps' choices are pictured tiles and No goal is a kept pick (ADR 67). Amended in place by W12-C (Eric, 2026-12-17): fixed time spans with warm-ups counted, cardio inside them, No goal as a health mix, the plan's days a week kept in the log, and Your days showing each workout's real muscles. Amended by ADR 88 (Eric, 2026-12-17): setup left early no longer meets Starting weights; the workout starts light.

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
- **One question a screen (W11-E).**
  - The steps run Account (only where sign-in or a sync folder exists), Level, Goal, Time a week, Your plan, Your days, Starting weights, Finish. Back returns to the step before with every answer kept, and each step keeps its own scroll (`PageStorageKey` of the step and its screen; ADR 86). A setup killed on any step resumes on it (ADR 29).
  - **Level**: Noob · Lv 0, Regular · Lv 50, Hacker · Lv 99, each with its one-line meaning. It changes defaults only: Hacker meets the 5RM rows first on Starting weights. Saved as the device setting `level`.
  - **Goal**: Stronger, Bigger, Leaner, written to `body_goal` as `stronger`, `bulk` and `loseWeight`; a saved `recomp` shows as Leaner. "No goal" is a text link under them; since 2026-12-17 it is a pick like them, saved as `none`, that Continue moves on from (ADR 67). Level, Goal and Time a week show their choices as large pictured tiles (ADR 67).
  - **Time a week**: Less (2 to 3 days, 1 to 1.5 hours a week), Normal (4 days, 2 to 3 hours), More (5 to 6 days, 3.5 to 4 hours), one fixed line each for every goal, no day or hour shared between two (W12-C: the lines used to change with the goal, and Less and Normal both held 3 days and 1.5 hours). The days count lifting and cardio days, and the hours whole sessions, each workout's warm-up included (Eric 2026-12-17). Every plan trains on its time's days, and its lifting plus its cardio, rounded to the half hour, falls in its hours (`docs/formulas.md` section 28). Saved as `week_time`.
  - **Your plan**: the preset `planFor` picks for the goal and the time (`docs/formulas.md` section 28), its facts (its days a week and the minutes a workout, how often each muscle is trained a week in whole times, and with cardio its cardio days and their minutes, which with the lifting fit the time chosen: Eric 2026-12-17, "Inside the budget"). Leaner adds a day of 30 minutes; No goal is a health mix of Full body on 2 or 3 days and hard cardio (Eric 2026-12-17, WHO 2020 and its week as days, each with a figure and muscle chips. The plan's days a week are written as `per_week` on the `program` line (`docs/log-format.md`), so Home's Days trained, Upcoming and Your plan read one number (`AppState.workoutsAWeek`); a program picked on Your plan runs on the time's days at the count that best fits its hours beside the cardio (`daysFor`). A plan's cardio minutes a week become the weekly cardio goal; a plan without cardio puts it back to 150. Below it the user's own programs and the goal's other preset; "See other programs" opens the full picker in place, and "Build your own" opens the program builder.
  - **Your days**: the plan's workouts one screen each, its muscles and then each muscle's exercises, on the program builder's screens (`DayPlanner`, `DayPage`, ADR 82). Hacker may leave a workout with no muscles; Noob and Regular get the builder's regular mode, which starts from the plan's exercises. Untouched, the preset stays in use. Changed, the last screen's Continue (or Leave) saves the workouts as a program of the user's own, named "My" and the preset's name (its first letter lowered unless its first word is all capitals: "My full body", "My GZCLP"), puts it in use and keeps the plan's days a week; walking the step again saves it in place and writes nothing when nothing changed. Each workout's screen names it as its Name field does, over "Which muscles?", and starts on every main muscle of its exercises, each exercise checked on each of those muscles' screens; Suggested marks exactly what a screen starts with checked (W12-C, ADR 82).
  - **Starting weights**: Noob and Regular see the light start's weights and "I know my 5RMs", which opens the 5RM rows; Hacker sees the rows first, with Skip for the light start.
  - **Finish**: the first workout's name and weights, "Start first workout", which opens it with nothing asked, and "Later".
- **The profile is asked when it matters (W11-E).** Your body, Body weight and Reminders left the setup. Your body is asked on a lift's Percentile, as a "Your body" row above Strength; Body weight by the weigh-in sheet that already asks it (Track, Home, the weigh-in reminder); Reminders on Home's one optional "Finish your profile" card. The card lists the three still open, each opening its page, and "Not now" hides it. The card and the row show only for a setup finished in this version (`profile_due`), so an install set up before sees nothing new. A setup killed on Body, BodyWeight or Reminders resumes as done.
- **Each step is logged once, beside the log (W11-E).** Every step shown, finished, skipped or left appends one JSON line (`at`, `step`, `mark`, and `level` once chosen) to `onboarding_steps.jsonl` beside the log file. Past 300 lines the oldest are dropped. It is not a log event: Kotlin reads any new log type as undecodable, and the log format stays unchanged.
- **Setup left early meets Starting weights once, without the program asked again.** (Replaced by ADR 88: Start workout starts light, and the Starting weights page is gone.) While the log has no program start, Start still opens Starting weights: the four 5RM rows, then the program already chosen as one row (its name and `DayStrip`). A tap on the row opens the picker in place. The program is shown, not asked again.
- **A step moves on once.** `Onboarding.next(from)` moves only from the step its button belongs to. A second tap on a button already sliding away used to skip the next step, and on the last step it ended setup.
- **Appearance is cut.**
  - The app does not need a theme to start, and Settings, Appearance keeps it.
  - A saved "Look" (setup killed on Appearance) resumes as done. Any other unknown name still restarts setup (ADR 29).
- **Birth year.**
  - The year is a field between steppers. A typed year saves as soon as it lies 13 to 90 years back.
  - Until then, "Enter a year from FIRST to LAST." shows under it. Leaving the field puts the saved year back.
  - An empty field is not a year: "Clear birth year" clears it.
  - Each step counts from the year it set last, not the one last drawn, so a held stepper never repeats a year when frames come slower than its repeats. Onboarding and the Strength page share the row.
- **Held steppers speed up.** A held repeating stepper fires every 70 ms after a 400 ms hold, as in Kotlin. After 13 repeats it fires every 35 ms (`Motion.repeatFaster`, `Motion.repeatFast`), so 60 years takes about 3 s.
- **Body goal.**
  - Settings, Goals offers four big picture tiles (`VisualTile`, with `selected`): "Get stronger", "Lose weight" (a cut), "Recomp" and "Bulk". The setup asks the three of its Goal step.
  - It is saved as a device setting, `body_goal` (empty until chosen), not as a log event, so the log format is unchanged.
  - Apart from the plan the setup suggests for it, it changes nothing in the app yet. The app has no calorie or protein target, and `docs/formulas.md` has no other rule a goal would change. A goal that changes advice needs its own sourced formula first.
- **The first weigh-in is a weight, not a guess.** With no weigh-in today, the weigh-in sheet's scale starts at 170 lb. "Save 170.0 lb" now waits until the weight is moved. One tap on the primary button used to log the guess.
- **5RM fields keep a decimal as typed.**
  - The fields used to drop every non-digit, so "22.5" read as 225 and could start the program ten times too heavy.
  - A "." or "," now stays in the field, the row does not parse, and Continue and Start program wait.
  - A typed field that does not parse says "A 5RM is 20 to 1500 lb." (Eric 2026-12-16; it said "Enter all four 5RMs to continue.").
- **Fewer words.** No step has a line under its title (ADR 85); the level cards keep their meanings and the plan its facts.

## Consequences

- A `program` line may carry `per_week`. Kotlin ignores it as an unknown field and plans the program's own workouts a week, so its Home and Upcoming can differ from Dart's after a setup; the fold digest is the same (`flutter/test/onboarding/plan_test.dart`).

- The Kotlin app still needs four 5RMs to start, and asks every one of them whatever the program, still asks for the program again on its Starting weights screen, still has the Appearance step and still saves a guessed weigh-in. Parity marks each as changed. It reads a light start's log as Dart does.
- A light start's `program_start` holds first weights where a 5RM would be. Nothing reads them but `started`, the digest and Starting weights' read-only list, which shows them as the weights the lifts started at.
- A body goal is stored and used only to pick the setup's plan. A later change that uses it must name its source in `docs/formulas.md`.
- Below 320 dp (280 dp at 200% text), the goal choices and "Bodybuilder" do not fit. 320 dp is the floor (`DESIGN.md`).

## Code paths

- `flutter/lib/onboarding/onboarding.dart` (`Onboarding`, `Level`, `Aim`, `WeekTime`, `planFor`, `liftingMinutes`, `timesAWeekLine`, `StepLog`), `onboarding_screen.dart`, `profile.dart` (`ProfileCard`, `ProfileBodyPage`)
- `flutter/lib/log/events.dart` (`ProgramChosen.perWeek`), `app_state.dart` (`perWeek`, `workoutsAWeek`), `commands.dart` (`chooseProgram`, `chooseLight`), `flutter/lib/home/home_screen.dart`, `flutter/lib/workout/upcoming.dart`
- `flutter/lib/settings_ui/day_planner.dart` (`DayPlanner`, `DayPage`, W11-A's)
- `flutter/lib/home/home_screen.dart` (`profile`), `flutter/lib/exercises/standing.dart` (`onBody`), `flutter/lib/main.dart`
- `flutter/lib/log/commands.dart` (`setupLight`, `startProgram`, `fromFiveRm`, `chooseLight`, `lightWeights`, `firstWeight`)
- `flutter/lib/settings_ui/setup_screen.dart` (`SetupScreen`, `FiveRmRows`, `programLifts`, `typedFiveRms`), `body_goal.dart` (`BodyGoal`, `BodyGoalTiles`, `programReasons`), `settings_nav.dart` (`buildProgram`), `settings_screen.dart` (Goals page)
- `flutter/lib/settings/science.dart`, `docs/formulas.md` section 28
- `flutter/lib/strength_ui/strength_screen.dart` (`birthYearRows`, `BirthYear`)
- `flutter/lib/ui/components.dart` (`Pressable`, `MiniStep`, `VisualTile`), `flutter/lib/ui/theme.dart` (`Motion`)
- `flutter/lib/settings/prefs.dart` (`bodyGoal`, `level`, `weekTime`, `profileBody`, `profileReminders`, `profileDue`, `profileClosed`)
- `flutter/test/log/setup_light_test.dart`, `flutter/test/onboarding/plan_test.dart`, `flutter/test/onboarding/onboarding_test.dart`, `onboarding_golden_test.dart`, `profile_test.dart`, `flutter/test/settings_ui/setup_test.dart`, `flutter/test/strength_ui/strength_screen_test.dart`, `flutter/test/ui/controls_test.dart`, `flutter/test/platform/ios_test.dart`
