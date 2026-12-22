# Lifting workout

Home shows the next workout of the program. The user starts it, logs a set with the check at the end of the set's row, and ends the workout. The workout page shows only a running workout, so ending it lands on Home, where today's card reads `Done for today` (ADR 112). The session counts toward the program and shows in Progress.

## Sub-features

- `workout-start` starts the next program workout from Home.
- `workout-log-set` logs one set at its prefilled weight and reps.
- `workout-end` ends the workout, confirming over the sets left unlogged, and returns to Home.

## How to get to it (user POV)

- Home, `Next workout`, then `Start workout`.
- During a workout, the screen shows the day's exercises with one check per set and `End workout` at the bottom.

## Driving it with repsilon.py

Preconditions:

- Onboarding ran with all four 5RMs and left setup with `Later`, so Home shows `Workout A1` (Squat, Bench press, Lat pulldown) and `Start workout`.

- **Start.** Run `$R mark`, then `$R tap workout/01-start "Start workout" --settle 2.5`. The workout shows `Workout A1`, a clock, warm-ups and one row per set with checks named `Log Squat set 1` and so on.
- **Log a set.** Run `$R tap workout/02-log-set "Log Squat set 1" --settle 1.5`. The row shows `190` and `3`, and a `How was that set?` sheet with `Skip rest` shows.
- **Proof of the set.** Run `$R shot workout/03-set-logged` and `$R log-since workout/log-set --expect session_start --expect set`. The file holds a `session_start` with `"day":"A1"` and a `set` with `"exercise":"squat"`, `"set_index":1`, `"weight":190`.
- **Dismiss the rest.** Run `$R tap workout/04-skip-rest "Skip rest" --settle 1.5`, then `$R tap workout/05-buzz "Not now" --optional --settle 1.5` for the `Get a buzz when rest is over` prompt (first set only), then `$R tap workout/06-skip-rest "Skip rest" --settle 1.5` for the rest card.
- **End.** Run `$R tap workout/07-end "End workout" --settle 1.5`, then on the `End workout?` sheet (`10 sets not logged`) `$R tap workout/08-confirm "End workout" --settle 2.5`. The sheet's button is the first of two `End workout` nodes.
- **Proof.** Run `$R see workout/09-home "Done for today"`, `$R shot workout/09-home` and `$R log-since workout/log --expect session_end`. Home shows `Done for today` over `Workout A1 · 1 set`, `Train again` and the `Upcoming` row, and the `session_end` line has the same `session_id` as the `session_start`.

## Gotchas

- The first `Skip rest` closes the rate-the-set sheet; the rest card stays until the second one.
- The set count in `Workout A1 · 1 set` is joined by a no-break space (U+00A0). Match `Done for today`, not that line.
- No notification-permission prompt or starting-weight sheet shows in this build.
- A second tap on a logged set's check within 400 ms is dropped, and a later one clears the set (`set_clear`). Tap a set once.
- Logging a set writes a `progression` line too. Expect it, do not count on its absence.
