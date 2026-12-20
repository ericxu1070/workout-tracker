# Onboarding

A new install opens on a first-run setup, one question a screen (`Step N of 6`). A user without a backup starts fresh, answers level, goal, time a week and place, reviews the suggested plan, enters a recent 5-rep max for each main lift and leaves setup on Home. Entering the 5RMs starts the program.

## Sub-features

- `onboard-fresh` leaves the account step without signing in.
- `onboard-plan` answers `Your level`, `Your goal`, `Time a week` and `Where do you train?`, which suggest GZCLP.
- `onboard-five-rm` enters a 5RM for Squat, Bench press, Deadlift and Overhead press and starts the program.
- `onboard-finish` leaves setup with `Later` on Home.

## How to get to it (user POV)

- Open the app for the first time, or after its data is cleared.
- The steps are `Have a log already?`, `Your level`, `Your goal`, `Time a week`, `Where do you train?`, `Your plan`, then `Starting weights`.

## Driving it with repsilon.py

Preconditions:

- `$R reset` just ran, so the app shows `Have a log already?`.

- **Start fresh.** Run `$R mark`, then `$R tap onboarding/01-account "Start fresh" --settle 2`. `Your level` shows.
- **Answer the plan questions.** Tap `~(?s)Regular.*` (the tile's description holds a newline, hence `(?s)`) then `Continue`; `Stronger` then `Continue`; `~(?s)Normal.*` then `Continue`; `Gym` then `Continue`. `Your plan` shows `GZCLP` with `Squat\n45 lb` and the other lifts.
- **Open Starting weights.** Run `$R tap onboarding/06-plan "~(?s)Squat\n45 lb" --settle 1.5`, then `$R swipe` so `I know my 5RMs` clears the bottom bar, and `$R tap onboarding/07-known "I know my 5RMs" --settle 1.5`.
- **Enter the 5RMs.** Run `$R swipe`, then `$R tap onboarding/08-squat @EditText --index 0` (the fields carry no label of their own). Type `225`, `KEYCODE_ENTER` moves to the next field, then `185`, `275`, `115`. Squat's row then reads `T1 190 lb · T2 145 lb`.
- **Finish.** Run `$R tap onboarding/10-done Done --settle 1.5`, then `$R tap onboarding/11-later Later --settle 2`. Home shows `Next workout` with `Workout A1`.
- **Proof.** Run `$R see onboarding/12-home "Next workout" --wait 10`, `$R shot onboarding/12-home` and `$R log-since onboarding/log --expect program_start`. The log holds one `program_start` line with `five_rm` `{"squat":225,"bench":185,"deadlift":275,"ohp":115}`.

## Gotchas

- `Start first workout` on `Your plan` starts a workout at once (a `session_start` line). The chain taps `Later` so the workout feature starts it from Home.
- `Hacker` as the level suggests 5/3/1 and shows the 5RM fields first. `Regular` suggests GZCLP, so the chain uses it and reveals the fields with `I know my 5RMs`.
- The 5RM fields are `EditText` nodes with no text or content description until typed into, so `@EditText --index N` is the only handle. Order: Squat, Bench press, Deadlift, Overhead press.
- Never press Back to close the keyboard during setup. Use `KEYCODE_ENTER`, which also moves to the next field.
- `Done` on `Starting weights` returns to `Your plan`; the lift rows there show the typed weights.
