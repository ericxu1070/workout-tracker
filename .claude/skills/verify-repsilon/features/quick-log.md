# Quick log

Quick log records exercise done on a whim, outside any workout: pick an exercise, sets, reps and an optional weight. It never changes the program. Each set is one `one_off` line, and History lists the log as its own small entry.

## Sub-features

- `quick-pick` picks an exercise from the list or a search.
- `quick-defaults` fills sets and reps from the last time, or 3 × 10.
- `quick-log` logs the sets.

## How to get to it (user POV)

- Workout page (after a workout ends, or Home's `Train again`), `Start or log`, then `Quick log`.

## Driving it with repsilon.py

Preconditions:

- A workout just ended, so the page shows `Workout B1` and `Start or log`.

- **Open.** Run `$R mark`, `$R tap quick-log/01-menu "Start or log" --settle 1.5`, then `$R tap quick-log/02-quick "Quick log" --settle 1.5`. The sheet titled `Quick log` lists `Recent exercises` and `All exercises`.
- **Search.** Run `$R tap quick-log/03-search @EditText --settle 1` and `$R type push-up` (the search field has no label). The list narrows to `Push-up`, `Weighted push-up` and more.
- **Pick push-ups.** Run `$R tap quick-log/04-pick "~Push-up\nChest" --settle 1.5`. The sheet shows `Exercise Push-up`, `Sets`, `Reps` and a `Log 1 × 10` button.
- **Proof of the sheet.** Run `$R shot quick-log/05-sheet`.
- **Log.** Run `$R tap quick-log/05-log "~Log \d+ × 10" --settle 1.5`. The sheet closes and a `Saved Push-up · 1 × 10` toast shows.
- **Proof.** Run `$R see quick-log/06-saved "~Saved Push-up · \d+ × 10"`, `$R shot quick-log/06-logged` and `$R log-since quick-log/log --expect one_off`. The log holds one `one_off` line per set (`"exercise":"push_up"`, `"actual_reps":10`), one here because Sets defaults to 1 with no history.

## Gotchas

- The `Log` button's description holds the multiplication sign `×` (U+00D7). Match it with a regex, as above.
- A bodyweight move with no weigh-in logs no load (`"weight":0`); the footer says `Log a weigh-in and your body weight counts as the load.` That is fine for this proof.
- Quick log starts and ends no session: expect no `session_start` line.
