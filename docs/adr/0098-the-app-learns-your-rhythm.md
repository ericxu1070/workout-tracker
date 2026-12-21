# 98. The app learns your training rhythm

Status: Accepted. Flutter port (W13-L1, Eric 2026-12-18). Amends ADR 82 (how Upcoming spaces workouts) and ADR 87 (the workout reminder). Amended by ADR 112: Upcoming opens from Home.

## Context

Eric, 2026-12-17: "make all ascpects of the app dynamic and adaptive to what the user actually does, like ... when they workout times and days, and use that in a cool way, and also how long their workout are each day and everything, make the user really feel the app knows them and is learning who they are". On the workout reminder, 2026-12-18: "the reminder at 5 is okay if no workout has been logged that day".

Before this change, the log was not used for any of these. Upcoming spaced workouts 7 / N days apart from the last lifting day, ignoring the weekdays the user trains. The only "about N min" was the setup's estimate. Rest timers came from fixed Settings values. The workout reminder fired at 5:00 PM and was skipped only on a day with a workout started.

## Decision

Everything is computed on the device from the log (`flutter/lib/log/rhythm.dart`). No new log event is written, and nothing new leaves the phone.

- **Your days.** `usualWeekdays`: a weekday is usual when the user finished a workout on it in at least 2 of the last 4 weeks, today included (Quick logs do not count). The usual weekdays count only while they hold at least 75% of those weeks' lifting days. `likelyDays` puts the next workouts on the usual weekdays. With none, it uses the program's `weekdays`. With neither, it keeps ADR 82's even spacing. A day with a workout already done moves the first one to tomorrow; a workout in progress is today's. Upcoming, its row under the workout ("Then Workout X") and the workout reminder all read this one function.
  - The 75% rule exists for histories like the one ADR 82 fixed. Three workouts in eight days, two on the same weekday, would otherwise make a 3-a-week plan weekly. That weekday holds 2 of 3 lifting days, under 75%, so the plan stays on even spacing. Irregular weeks fall back the same way (`flutter/test/log/rhythm_test.dart`, `flutter/test/workout/upcoming_test.dart`).
- **Your session length.** `usualMinutes` is the median length of the last 9 finished sessions of that workout (same program and day). It uses `SessionEnd.durationSec`, or the time from start to the last set when that is 0. It needs 3 sessions. Home's Next workout, Upcoming, the Days page and a split day show it as a tag, "Usually 52 min". Before 3 sessions they show "About N min", the setup's `workoutMinutes` (W12-C). The top-sets finish starts its slider at the learned length, to 5 minutes, and shows the same tag. The setup itself keeps the estimate.
- **Your rest.** `LearnedRests` reads the last 30 rests per key from `SetLogged.restSec`, for second-and-later sets only. A first set's gap is a change of exercise, not a rest. `restSec` runs from one set's log to the next, so each value includes the next set's work; 40 s (`Commands.topSetSec`) is taken off. A user who rests exactly what the timer says therefore keeps that rest instead of drifting up. The median is rounded to 15 s. It is kept between half the default it replaces and 10:00. It needs 5 rests. The keys are:
  - each tier (T1, T2, T3, Cycle);
  - for the custom tier, each exercise first, then its rep band (1 to 5, 6 to 10, 11+; `Wave.restSec`'s 180, 120 and 90).

  A rest set by hand always wins: a `rest_<tier>` or `rest_custom_<band>` pref that is present, whatever its value. Settings > Rest lists the four tiers. While the program in use has custom slots, it also lists the three bands. Each row shows the rest in use, with "Usually 2:30" under it once learned. `restTargetSec` logs the rest the timer actually ran.
- **The workout reminder.** After 3 workouts it moves to the user's usual start time on that weekday, the weigh-in reminder's method (`WeekdayEma`, the first start each day, shrunk toward the all-days mean). Before 3 workouts it stays at 5:00 PM. A time picked by hand (`workout_reminder_minutes` present) is never moved. It fires only on `likelyDays`. It is skipped on any day with something trained (`trainedOn`): a workout or Quick log started, a set logged (one-offs and top sets included), or cardio started or logged. The same check clears a reminder that is showing. The Reminders page shows "Usually 6:10 PM" under Workout time, the all-days mean once 3 workouts teach it.
- **Shown as facts.** A learned value appears as a `Tag` ("Usually 52 min", "Usually Mon, Wed, Fri", "Usually 6:10 PM"), with no explainer text (ADR 85). Settings shows the learned rest and reminder time, each beside a control that sets it by hand. The usual days and session lengths are not settings: Upcoming and the Program pages show them, and nothing overrides them.
- **A top-sets session's length is the user's.** It is the minutes saved on its finish sheet, which start at the estimate, so sessions saved untouched teach the estimate back.

## Lean

`Daily/Reminders.lean` already states the skip as a list of done dates (`fixedTimes`). The workout reminder is now tied to the same `fixed` vectors (`flutter/test/proofs/reminders_test.dart`): each case runs on a program that trains every weekday, with the reminder's time set by hand and each done date made from a Quick log set or a cardio session. The model needed no change; its theorems about the skip now hold for the workout reminder too.

- **Flip.** Removing the cardio clause from `trainedOn` failed the tie. Reverted.

## Consequences

- The Kotlin app keeps its fixed rest times, its median-gap days and no workout reminder (ADR 81). `oracle/parity/` marks upcoming.screen, upcoming.likely-days, in-progress.rest-start, lifting.rest, reminders.rows, sheets.top-finish, notif.workout, days.screen and split-day.screen as changed.
- A rest or reminder time set by hand cannot be handed back to the learner from the UI.
- The streak (inventory row) is unchanged.

## Code paths

- `flutter/lib/log/rhythm.dart` (`usualWeekdays`, `likelyDays`, `usualMinutes`, `LearnedRests`, `Rests`, `trainedOn`, `topEstimateSec`)
- `flutter/lib/remind/habit.dart` (`HabitModel.workout`), `flutter/lib/app/reminders.dart` (`workoutTimes`, `usualWorkoutTime`), `flutter/lib/app/app_model.dart` (dismiss)
- `flutter/lib/workout/upcoming.dart` (`WorkoutLength`, `UsualDays`), `flutter/lib/home/home_screen.dart`, `flutter/lib/settings_ui/program_screens.dart`, `flutter/lib/workout/top_sets.dart`, `flutter/lib/workout/flow.dart`
- `flutter/lib/settings_ui/settings_screen.dart`, `flutter/lib/settings_ui/rows.dart` (`tag`), `flutter/lib/settings/prefs.dart` (`restByHand`, `workoutReminderSetByHand`), `flutter/lib/log/commands.dart` (`CustomRest`)
