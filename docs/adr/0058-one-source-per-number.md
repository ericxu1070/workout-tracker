# 58. Each number the playtest saw shown two ways comes from one function

Status: Accepted. Flutter port only (playtest 2026-12-14; amended after the playtest of 2026-12-16); the Kotlin app is unchanged.

## Context

The phone playtest of the Flutter port (W6-P) found the same fact told two ways on different screens: days trained out of 3 on a 4-day program, a quick log counted as a workout on Home and in Progress All but not on the chart, the day's last weigh-in on Home and its first everywhere else, "0 min" on Home and "<1 min" on Cardio. It also found a swapped-in exercise with blank weights, a quick log with no confirmation, and an unlabelled weekly change. The README says a quick log "is not a workout, so the week's workout count and gym time leave it out".

## Decision

- **A workout is `AppState.workouts`:** every finished session but a quick log. Home's "Done for today" (`workoutsOn`), Progress All's header and chart, Upcoming and the streak's workout days read it. Home says "Done for today" only after a workout, names it ("Workout A1", or "2 workouts"), counts its sets, and adds "1 quick log" when there are some. A day with only a quick log still offers the next workout. The streak still counts a one-off as a workout day, as the Kotlin app and the log digest do.
- **Home reads the day's body weight from `dailyBodyWeight`,** the first weigh-in of the day, as Progress, Exercises, Strength and Quick log do.
- **A body weight that feeds a number is the 7-day average** (`averageBodyWeight`, 2026-12-16): Per body weight, cardio calories, the recommended water goal and Week's "Average body weight" (the average at the week's last day, or today), as the Strength screen and Exercises' Body weight row already did, and each says "average" where it shows it. The playtest saw 176.8 (the weigh-in), 177.4 (the average) and 177.8 (Per body weight's last weigh-in on or before the lift) on one day. The weigh-in itself still shows as weighed, and a set's load keeps the weigh-in in effect, as the log fold and the Kotlin digest do (ADR 3). The water goal's `state` cases that this changes are in `state_changed.json`.
- **A week counts what its dots show** (2026-12-16): a quick log draws a lifting dot, so Week's Lifting line reads "3 workouts · 2 quick logs". Every day with anything logged opens: a workout or a quick log its page, a cardio session its sheet, a day of only stretching a sheet of its stretches (`StretchDay`).
- **A weekly change is the two shown totals apart** (`minutesChange`, 2026-12-16): both are rounded to whole minutes as `Fmt.minutes` shows them, then subtracted, so 2 hr 45 min against 2 hr 44 min reads "+1 min".
- **A date says its year when it is not this year's** (`Fmt.date`, `Fmt.shortDate`, 2026-12-16), so last December never reads as a date to come. Every caller passes today.
- **A move done with no weight shows no weight** (`loadTimes`, `atLoad`, 2026-12-16): "3 × 57 s", "Best 15 L, 14 R", never "0 ×" or "at 0 lb". A move with no estimated 1RM has no Weight chart. Week compares a hold by seconds, a bodyweight move by its added load or else its reps, and any other lift by its estimated 1RM, labelled "lb est. 1RM", so a change in body weight alone never reads as a change in strength.
- **Minutes are written by `Fmt.minutes` only.** Its two copies (`minutesText` in the workout and stretch code) are gone.
- **Days trained is out of the program's days** (`program.days.length`, as Settings, Program writes it).
- **A weekly change is signed and named** by `vsWeekBefore`: "+43 min vs week before", "±0 min vs week before". `signedMinutes` keeps Kotlin's output, which the history cases pin.
- **A swapped-in exercise's weight stays on screen.** `Commands.editWeight` writes nothing for a swap in both apps, and the log has no event for it, so "Set weight" on a swap with no logged weight, and a weight typed in a set, fill the empty sets below for this workout only (`ExerciseBlock`). What is logged is each set's weight, as before.
- **A quick log shows "Saved NAME · S × R · Undo"** (`quickLogged`) wherever it is logged. Undo writes `one_off_clear` for the one-off it wrote, and nothing else. A new exercise the quick log defined stays defined, because no event removes an `exercise_define`.
- **The rest label names the exercise as written** ("Rest after Squat set 1") and sits on its own line under the time and Skip rest, so it fits one line at 360 dp for every catalog name.
- **A stepper dims a button at its limit** (`Stepper.canMinus`, `canPlus`); the cardio duration's + stops at now.

## Consequences

- A swap's set weight is lost if the app is closed before a set is logged; each logged set keeps its own.
- Progress All's header now reads "2 workouts · 1 quick log · 1 cardio session" where Kotlin reads "3 lifting · 1 cardio".
- No new event shape and no change to how the log folds.
- The water goal and cardio calories now differ from Kotlin's on a day whose last weigh-in is not the 7-day average.

## Code paths

- `flutter/lib/log/app_state.dart` (`workouts`), `flutter/lib/home/week_numbers.dart` (`workoutsOn`), `flutter/lib/home/home_screen.dart`, `flutter/lib/history/history_screen.dart`, `flutter/lib/history/history_math.dart` (`vsWeekBefore`), `flutter/lib/history/week_view.dart`
- `flutter/lib/workout/session.dart` (`ExerciseBlock`, `SetRow`, `RestBar`), `flutter/lib/workout/flow.dart` (`restLabel`, start weights), `flutter/lib/workout/pickers.dart` (`quickLogged`), `flutter/lib/exercises/lift_screen.dart`, `flutter/lib/main.dart`
- `flutter/lib/ui/components.dart` (`Stepper`, `Pressable`), `flutter/lib/cardio/cardio_screen.dart` (`commonActivities`)
