# History

History shows the training over time: Week (the default), Month and All. All lists every workout and quick log, newest first. Opening a workout shows its sets.

## Sub-features

- `history-all` lists the workout and the quick log logged today.
- `history-open` opens the workout and shows its logged set.

## How to get to it (user POV)

- Tab bar, `Progress`, then the `All` segment.

## Driving it with repsilon.py

Preconditions:

- The workout and quick log features ran today, so the log holds one ended `A1` session and one quick log of push-ups.

- **Open Progress.** Run `$R mark`, `$R tap history/00-home Back --settle 1.5` (Home), then `$R tap history/01-tab Progress --settle 2`. The `Week` view shows.
- **All.** Run `$R tap history/02-all All --settle 2`. The list has a `Quick log` row (`Quick log\n<day> · Push-up · 1 × 10`) and a `Workout A1` row (`Workout A1\n<day> · Squat\n<1 min`).
- **Proof of the list.** Run `$R see history/03-list "~(?s)Quick log\n.*Push-up · \d+ × 10"` and `$R shot history/03-list`.
- **Open the workout.** Run `$R tap history/04-open "~(?s)Workout A1\n.*" --settle 2`. The page shows `Duration`, `Squat · T1 5×3+` and `Set 1` at `190 lb × 3`.
- **Proof.** Run `$R see history/05-workout "~(?s)Set 1\n.*190 lb.*"`, `$R shot history/05-workout` and `$R log-since history/log`. History writes nothing, so `log.jsonl` is empty.

## Gotchas

- `Progress` shows twice once the tab is open: the tab bar label and the page title. Tap it from another tab.
- Each row is one node whose description holds the title and the line under it, so match with `(?s)`.
- Row text uses the middle dot `·` (U+00B7) and the multiplication sign `×` (U+00D7). Match with a regex or copy them from the dump.
- A workout ended within a minute of its start shows `<1 min`, and the duration row may read `Left running`.
