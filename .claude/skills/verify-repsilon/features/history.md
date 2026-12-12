# History

History shows the training over time: Week (the default), Month and All. All lists every workout and quick log, newest first. Opening a workout shows its sets.

## Sub-features

- `history-all` lists the workout and the quick log logged today.
- `history-open` opens the workout and shows its logged set.

## How to get to it (user POV)

- Tab bar, `History`, then the `All` segment.

## Driving it with repsilon.py

Preconditions:

- The workout and quick log features ran today, so the log holds one ended `A1` session and one quick log of push-ups.

- **Open History.** Run `$R mark`, then `$R tap history/01-tab History --settle 1.5`. The `Week` view shows.
- **All.** Run `$R tap history/02-all All --settle 1.5`. The list header reads `2 workouts`, then a `Quick log` row (`<day> · Push-up · 3 × 10`) and a `Workout A1` row (`<day> · Squat`).
- **Proof of the list.** Run `$R see history/03-list "~.*Push-up · 3 × 10"` and `$R shot history/03-list`.
- **Open the workout.** Run `$R tap history/04-open "Workout A1" --settle 1.5`. The page shows `Duration`, `Squat · T1 5×3+` and `Set 1` at `190 lb × 3`.
- **Proof.** Run `$R see history/05-workout "Set 1"`, `$R shot history/05-workout` and `$R log-since history/log`. History writes nothing, so `log.jsonl` is empty. The screens show what `workout/log-set.jsonl`, `workout/log.jsonl` and `quick-log/log.jsonl` hold.

## Gotchas

- `History` shows twice once the tab is open: the tab bar label and the page title. Tap it from another tab.
- The workout row's title is `Workout <day>`, with the day from the `session_start` line's `"day"`.
- Row text uses the middle dot `·` (U+00B7) and the multiplication sign `×` (U+00D7). Match with a regex or copy them from the dump.
- A workout ended a minute after it started shows `1 min`, and the duration row may read `Left running`.
