# 100. The app learns which exercises, activities and routines you pick

Status: Accepted (Eric, 2026-12-18). Flutter port only.

## Context

Eric, 2026-12-17: "make all ascpects of the app dynamic and adaptive to what the user actually does ... make the user really feel the app knows them and is learning who they are". The adaptive inventory found these picks fixed: Swap listed moves by fit and catalog order and ignored past swaps; Quick log always opened on the exercise list at one set; Recent exercises were newest first; cardio's Recent and Quick start were newest first and a past session always started at 30 minutes; Stretching always defaulted to After workout; a lift never logged always started at its fixed first weight (`docs/formulas.md` section 28), whatever the user lifts.

## Decision

Everything here is read from the log on the device. No log line is new and no line changes; a finished workout's swaps were already in the log (`exercise_swap`) and are now kept on its record when it ends (`SessionRecord.swaps`), so a deleted workout or a swap taken back counts nothing. The learners are pure functions in `flutter/lib/log/picks.dart`.

- **Swap.** Inside W12-D's muscle filter (ADR 88), a move the slot (exercise and tier) was swapped to in a finished workout comes first, the most swaps first. Among moves sharing as many primary muscles with the exercise, one logged in 3 or more workouts and quick logs comes first, the most first. Everything else keeps the fit order: the equipment the program uses, then the catalog's.
- **Quick log.** Opened without an exercise, it opens on the newest quick log's exercise. Any exercise starts at its last quick log's sets, reps and weight; one never quick-logged starts at 1 set at its last logged reps and weight, as before. Recent exercises rank by how often and how recently: each workout or quick log an exercise is in adds 0.9 to the power of the workouts and quick logs logged since; a tie goes to the newest. This feeds every list built on `AddExerciseSheet` (Quick log, Top sets, the program editor).
- **Cardio.** Recent (5) and Quick start (3) rank activities by sessions, a tie to the newest. A past session starts at the median length of that activity's sessions (the mean of the middle two for an even count), to the minute, once it has 3; else 30 minutes.
- **Stretching.** With no routine chosen in Settings, the default is the routine run most once it has 3 runs, a tie to the newest; else After workout. A routine chosen in Settings wins. Settings shows and checks the same routine.
- **A new lift's first weight.** A lift with no weight and no sets of its own starts from the user's lifts most like it: the same primary and secondary muscles and the same equipment (the catalog holds no movement pattern, so the muscles stand in for it, and the same equipment keeps a dumbbell from a barbell's load). Each related lift's best e1RM in its latest workout becomes a load for the new lift's reps (`epleyLoad`, section 19), no heavier than the top weight lifted there; the lightest of them is used. With none logged, a bodyweight move or a hold, the first weight stays. Every path that gives a weight to a lift without one goes through `Commands.lightWeight`: `nextWeight` (the workout start's `lightDay`, the weight sheet, Top sets), `lightWeights` and `startProgram`.
- **Shown as facts.** "You often pick this" beside a move swapped to in the slot twice or logged 3 times; "Usually N min" beside an activity with 3 sessions; "You run this most" in place of "Default" on a learned default routine. No explainer text (ADR 85).

W12-D's effort check is unchanged: a lift started from a related one has no sets, so its first set still asks.

## Consequences

- With no history every list, default and weight is as before.
- The fixed numbers (3 records for often, 2 swaps, 3 sessions or runs, 0.9) have no source; they are the smallest counts that make each fact true.
- `Commands.recentActivities` stays as the Kotlin oracle's (the scripts replay it); the screens call `usedActivities` instead.
- Kotlin keeps the fixed orders and defaults; `oracle/parity.md` marks each row changed.

## Code paths

- `flutter/lib/log/picks.dart` (`pickedExercises`, `swapPicks`, `swappedFirst`, `loggedFirst`, `oftenPicked`, `lastQuickLog`, `quickSets`, `alike`, `relatedWeight`, `usedActivities`, `usualSec`, `usualRoutine`, `defaultRoutine`)
- `flutter/lib/log/app_state.dart` (`SessionRecord.swaps`), `flutter/lib/log/commands.dart` (`lightWeight`, `nextWeight`, `lightWeights`, `startProgram`)
- `flutter/lib/workout/pickers.dart` (`bySwapFit`, `swapSheet`, `quickDefaults`, `QuickLogSheet`, `AddExerciseSheet`), `flutter/lib/ui/sheets.dart` (`Suggestions.tags`)
- `flutter/lib/cardio/cardio_screen.dart` (`activityName`), `flutter/lib/cardio/cardio_math.dart` (`cardioPast`)
- `flutter/lib/settings/prefs.dart` (`stretchRoutineChosen`), `flutter/lib/app/pages.dart` (`stretching`), `flutter/lib/settings_ui/settings_screen.dart`, `flutter/lib/stretch_ui/stretch_screen.dart` (`usual`)
- `flutter/test/log/picks_test.dart`, `flutter/test/workout/picks_test.dart`, `flutter/test/cardio/picks_test.dart`, `flutter/test/stretch_ui/picks_test.dart`
