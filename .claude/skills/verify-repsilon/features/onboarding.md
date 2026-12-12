# Onboarding

A new install opens on a first-run setup, one question a screen. A user without a backup skips the account step, picks a program, enters a recent 5-rep max for each main lift, and walks the remaining steps to the Workout tab. Entering the 5RMs starts the program.

## Sub-features

- `onboard-skip-account` leaves the account step without signing in.
- `onboard-program` keeps the default program, GZCLP.
- `onboard-five-rm` enters a 5RM for Squat, Bench press, Deadlift and Overhead press and starts the program.
- `onboard-finish` walks Body, Body weight, Goals, Reminders and Appearance to the Workout tab.

## How to get to it (user POV)

- Open the app for the first time, or after its data is cleared.
- The steps are `Have a log already?`, `Program`, `Starting weights`, `Your body`, `Body weight`, `Goals`, `Reminders`, `Appearance`.

## Driving it with repsilon.py

Preconditions:

- `$R reset` just ran, so the app shows `Have a log already?`.

- **Skip the account.** Run `$R mark`, then `$R tap onboarding/01-account Skip`. The `Program` step shows.
- **Keep the program.** Run `$R tap onboarding/02-program Continue`. The `Starting weights` step shows four empty `5RM` fields.
- **Enter the 5RMs.** For each lift, tap its field and type a weight:
  `$R tap onboarding/03-squat "Squat 5-rep max"` then `$R type 225`,
  `$R tap onboarding/04-bench "Bench press 5-rep max"` then `$R type 185`,
  `$R tap onboarding/05-deadlift "Deadlift 5-rep max"` then `$R type 275`,
  `$R tap onboarding/06-ohp "Overhead press 5-rep max"` then `$R type 115`, then `$R key KEYCODE_ENTER` to close the keyboard.
  Squat's row then reads `T1 190 lb · T2 145 lb`.
- **Start the program.** Run `$R tap onboarding/07-weights Continue`. The `Your body` step shows.
- **Walk the rest.** Run `$R tap onboarding/08-body Continue --settle 1.5`, `$R tap onboarding/09-weight Skip`, `$R tap onboarding/10-goals Continue`, `$R tap onboarding/11-reminders Continue`, `$R tap onboarding/12-look "Finish setup"`.
- **Proof.** Run `$R see onboarding/13-workout-tab "Start or log" --wait 10`, `$R shot onboarding/13-workout-tab` and `$R log-since onboarding/log --expect program_start`. The screen is the Workout tab with the next workout. The log holds one `program_start` line with `five_rm` `{"squat":225,"bench":185,"deadlift":275,"ohp":115}`.

## Gotchas

- `Start fresh` is not on a new install's first screen. It shows only when the user is signed in and a backup differs from the phone, which needs Google sign-in. Signed out, the same choice is `Skip` (the step's text says "skip to start fresh").
- `Skip` on `Starting weights` writes no `program_start` line. The first workout then asks for each weight, and a set's check focuses the weight field instead of logging. Always type the 5RMs.
- Never press Back to close the keyboard during setup. Back goes to the previous step. Use `$R key KEYCODE_ENTER` on the last field.
- `Continue` on `Starting weights` stays disabled until all four fields hold a number.
- Body weight's `Skip` keeps the log free of a weigh-in. `Save <n> lb` writes a `body_weight` line instead; either is fine for the chain.
