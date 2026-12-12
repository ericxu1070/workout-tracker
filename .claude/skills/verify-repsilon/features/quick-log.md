# Quick log

Quick log records exercise done on a whim, outside any workout: pick an exercise, sets, reps and an optional weight. It never changes the program. Each set is one `one_off` line, and History lists the log as its own small entry.

## Sub-features

- `quick-pick` picks an exercise from the list or a search.
- `quick-defaults` fills sets and reps from the last time, or 3 × 10.
- `quick-log` logs the sets.

## How to get to it (user POV)

- Workout tab, `Start or log`, then `Quick log`.
- An exercise's page also has `Quick log` (not in this recipe).

## Driving it with repsilon.py

Preconditions:

- Onboarding ran and no workout is in progress, so the Workout tab shows `Start or log`.

- **Open.** Run `$R mark`, `$R tap quick-log/01-menu "Start or log"`, then `$R tap quick-log/02-quick "Quick log"`. The sheet titled `Quick log` lists `Recent exercises` and `All exercises` under a field named `Search exercises`.
- **Search.** Run `$R tap quick-log/03-search "Search exercises"` and `$R type push`. The list narrows to `Tricep pushdown`, `Push-up`, `Weighted push-up` and more.
- **Pick push-ups.** Run `$R tap quick-log/04-pick Push-up`. The sheet shows `Exercise Push-up`, `Sets 3`, `Reps 10` and a `Log 3 × 10` button.
- **Proof of the sheet.** Run `$R shot quick-log/05-sheet`. The still shows the exercise, sets and reps about to be logged.
- **Log.** Run `$R tap quick-log/05-log "~Log 3 × 10" --settle 1.5`. The sheet closes.
- **Proof.** Run `$R shot quick-log/06-logged` and `$R log-since quick-log/log --expect one_off`. The log holds three `one_off` lines sharing one `id`, `"exercise":"push_up"`, `"actual_reps":10`, set indexes 1 to 3.

## Gotchas

- The `Log` button's text holds the multiplication sign `×` (U+00D7). Match it with a regex, as above.
- A bodyweight move with no weigh-in logs no load (`"weight":0`); the footer says `Log a weigh-in and your body weight counts as the load.` That is fine for this proof.
- Quick log starts and ends no session: expect no `session_start` line.
