# Lifting workout

The Workout tab shows the next workout of the program. The user starts it, logs a set with the round check at the end of the set's row, and ends the workout. The session then counts toward the program and shows in History.

## Sub-features

- `workout-start` starts the next program workout from the `Start or log` menu.
- `workout-log-set` logs one set at its prefilled weight and reps.
- `workout-end` ends the workout, confirming over the sets left unlogged.

## How to get to it (user POV)

- Workout tab, `Start or log`, then `Start workout`.
- During a workout, the screen shows the day's exercises with one check per set and `End workout` at the bottom.

## Driving it with repsilon.py

Preconditions:

- Onboarding ran with all four 5RMs, so the Workout tab shows `Workout A1` (Squat, Bench press, Lat pulldown) and `Start or log`.

- **Open the menu.** Run `$R mark`, then `$R tap workout/01-menu "Start or log"`. The menu shows `Quick log`, `Log top sets` and `Start workout`.
- **Start.** Run `$R tap workout/02-start "Start workout" --settle 1.5`. The sheet `Starting weight for lat pulldown` asks for the T3 weight, since onboarding sets only the four main lifts.
- **Keep the T3 weight.** Run `$R tap workout/03-starting-weight "Save and continue" --settle 1.5`.
- **Answer the notification prompt.** A cleared app asks again. Run `$R tap workout/04-permission "~Don.t allow" --any-app --optional`. The workout shows `Workout A1`, a clock, and one row per set with checks named `Log Squat set 1` and so on.
- **Log a set.** Run `$R tap workout/05-log-set "Log Squat set 1"`. The check fills and the bottom bar shows `Rest after squat set 1` with `Skip rest`.
- **Proof of the set.** Run `$R shot workout/06-set-logged` and `$R log-since workout/log-set --expect session_start --expect set`. The file holds a `session_start` with `"day":"A1"` and a `set` with `"exercise":"squat"`, `"set_index":1`, `"weight":190`.
- **End.** Run `$R tap workout/07-skip-rest "Skip rest"`, `$R tap workout/08-end "End workout"`, then on the `End workout?` sheet (`10 sets not logged`) `$R tap workout/09-confirm "End workout" --settle 2`.
- **Proof.** Run `$R see workout/10-ended "Workout B1"`, `$R shot workout/10-ended` and `$R log-since workout/log --expect session_end`. The Workout tab moves on to `Workout B1`, and the `session_end` line has the same `session_id` as the `session_start`.

## Gotchas

- While resting, the bottom bar holds the rest card, not `End workout`. Tap `Skip rest` first.
- The confirm sheet covers the bottom bar, so the dump holds one `End workout`, the sheet's.
- The notification prompt belongs to the system (`com.google.android.permissioncontroller` or the phone maker's), so its tap needs `--any-app`. Its apostrophe is U+2019, hence the regex.
- A second tap on a logged set's check within 400 ms is dropped, and a later one clears the set (`set_clear`). Tap a set once.
- Logging a set writes a `progression` line too (the stage moves when the session ends). Expect it, do not count on its absence.
