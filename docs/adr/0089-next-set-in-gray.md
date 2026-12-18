# 89. Each set shows its likely weight and reps in gray; the current set steps them

Status: Proposed (Eric, 2026-12-17). Flutter port only. Amends ADR 58's bullet on a swapped-in exercise's weight (its sets now show it in gray) and ADR 83's workout bar (its next set takes the row's weight).

## Context

Eric (2026-12-17): "cut the number of taps needed to log a workout. 1) Build an algorithm that predicts what the user will log next for each set (weight and reps), using their history and progression, not just copying last session, and show the prediction pre-filled as gray placeholder text the user can accept with one tap. 2) Find a more intuitive way to log with fewer clicks overall, and count taps before and after for a typical 5-exercise, 3-set workout."

A set row was prefilled with the program's weight and the target reps as typed text. A set done as prescribed already took one tap (the check). Every other set cost a tap on the field, a delete for each character of the number in it, a key per digit, and the check: changing 95 to 105 took 7 taps.

## Decision

- **The guess** (`log/predict.dart`, `docs/formulas.md` section 30). Weight: an earlier set's this workout, else the weight the lifter did at this set last time when the program gave the same weight then, else the program's. Reps: an earlier set's reps this workout when it fell short at the same weight (Miranda 2007: reps fall from set to set at a fixed load); else the target. The AMRAP set guesses the target. The program's progression stays the anchor: no rule copies last workout's numbers when the program has moved them.
- **Gray until typed.** An unlogged set's fields are empty and show the guess as their placeholder, in the placeholder's color (`p.fg3`). The check logs what is shown. A digit typed replaces the gray number, so a change needs no delete. A logged set shows its numbers in the text color. A screen reader hears the gray number as the field's hint.
- **The current set steps.** The set with the step pill gets `MiniStep` − and + for its weight (by the lift's plate step, `AppState.step`) and its reps (by 1), on one line at 360 dp and stacked at 320 dp with 200% text. A hold has no reps stepper (its timer fills the seconds) and a one-sided move none (two sides). A step makes the number typed text, as typing does. For an exercise with no program weight, a weight stepped fills the empty sets below it, as a typed one does (ADR 58); one with a program weight keeps it below until the set is logged.
- **One weight for the next set.** The workout bar and its notification give the next set at `predictWeight`'s weight, the one its row shows, and the target reps with "+" on an AMRAP set, which name the goal.
- **Left out.** Quick log keeps its last-logged defaults and Top sets its next weight, as typed text; gray guesses there are a follow-up. No new event shape; the log folds as before.

## Tap counts

`flutter/test/workout/tap_count_test.dart` drives a 5-exercise day of 3 sets each (the full-body split's squat, bench press, barbell row and face pull, and a lat pulldown) as a lifter with set habits: rows 10 lb over the program every workout, bench a rep short on the last set, face pulls two short from set 2, the pulldown dropped 10 lb after set 1, the rest as prescribed. A workout of this day with the same habits is in the log first. For each set the test reads each field as shown, leaves it when it is right, else takes the cheaper of the steppers (a tap each) and typing (a tap on the field, a delete per character typed in it, a key per digit), then taps the check; then End workout. `tester.enterText` replaces the text at once, so the test counts the keys itself.

| | Taps |
|---|---|
| Before (`origin/kotlintodart` at `c02819c71`, the same test) | 42 |
| Gray fields and steppers, with the program's numbers as the guess | 25 |
| After (the guesses of `predictSet` as well) | 23 |
| Each set right with one tap, and End workout | 16 |

By exercise, before and after: squat 3 and 3, bench 7 and 4, row 10 and 5, face pull 11 and 5, pulldown 10 and 5. Gray fields and steppers save 17 of the 19 taps; the guesses save the other 2 (face pull set 3, after set 2 fell short). The rows' habit is missed: the program raised their weight between the two workouts, and the usual-weight rule fires only at the same program weight, which did better on a real log than carrying the offset to a new weight. Starting the workout is not counted: W12-D changes that path.

## Consequences

- A gray number is logged by one tap without being read. A wrong guess logs a wrong set the same way a wrong prefill did. The AMRAP set guesses only the target, so a tap never logs reps above it that feed records and the strength model.
- The current set is a line taller. When it is logged the steppers move to the next set.
- The rules are kept small: on one lifter's log, richer ones did no better than the prescription (`docs/formulas.md` section 30).

## Code paths

- `flutter/lib/log/predict.dart` (`predictSet`, `predictWeight`)
- `flutter/lib/workout/session.dart` (`ExerciseBlock._guess`, `SetRow`, `_nudges`)
- `flutter/lib/app/workout_bar.dart` (`setDetail`, `workoutBarText`)
- `flutter/lib/ui/components.dart` (`NumberField` hint), `flutter/test/ui/kept_lines.txt` (the stepper's unit)
- `flutter/lib/settings/science.dart` (the section 30 row)
- `flutter/test/workout/predict_test.dart`, `flutter/test/workout/tap_count_test.dart`, `flutter/test/workout/fit_test.dart`, `flutter/test/app/workout_bar_test.dart`
