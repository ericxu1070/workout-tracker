# 30. The desktop dashboard is a read-only second reader of the log

Status: Superseded by ADR 108 (the cutover): the Qt desktop app was deleted

## Context

`desktop/` is a Qt app that reads the log Syncthing mirrors from the phone and charts it. It shares no code with the phone, so `docs/log-format.md` is the contract between them.

## Decision

- The desktop app never writes the log: the phone owns the file. It redraws whenever Syncthing replaces it (see 0004 for the watcher).
- Every line type in `docs/log-format.md` is either read or skipped on purpose (`kReadTypes`, `kSkippedTypes`), so nothing the phone writes is unknown. Skipped types change nothing the dashboard shows: program setup and rotation, swaps (sets name the exercise done), a stretch routine's removal (sessions keep their name), an open cardio session, and meal estimates. The parser's tests read the jsonl example straight from `docs/log-format.md`, so the example cannot drift from the parser.
- Reading rules mirror the phone's (0001 to 0003): the last split piece of the file is either empty or an append in progress and is dropped; each remap rewrites only the lines before it; a correction keeps the set's first timestamp and order; a session edit can move the start, and one without `started_at` keeps it; an exercise deleted from a workout takes back the progression it earned; a day's body weight is its earliest weigh-in on the clock it was written with; a custom routine keeps the newest name its define gave it, even after removal.
- Data model conventions: absent values use sentinels (`rest` and `restTarget` -1 on a session's first set, `rpe`, `addedLb`, `bodyweightLb` and `distanceM` 0, `bodyweightFactor` -1, an empty session id); `ts` is when a set was first logged and `order` the seq of its first line. Sets are ordered by first log time, sessions hold only ended sessions by start, body weight is one per day, and cardio, water and stretches are ordered by time; consumers rely on these orders.
- Metrics follow "Computing the desktop metrics" in `docs/log-format.md`. Every weekly chart shares one run of ISO weeks (Monday first) from the first activity to the last. Rest is grouped by the previous set's tier, where its timer target came from. An activity shows its newest name. Distance is shown in the unit the phone shows for that activity. A single day gets a week of axis around it so its tick dates stay true. Chart sizes line up across charts (the 1RM chart's 256 px height puts its axis on the volume chart's; the workout-length chart's right margin of 136 puts its plot edge on the 1RM chart's).
- Desktop integration: the organization name keys where the window keeps its tab and glass choice; the desktop file name `gzclp-desk` matches `gzclp-desk.desktop` for the compositor and launcher. Corner radius comes from asking `hyprctl` for the effective rounding, which themes and personal overrides can both set. Theme watching (adapted from Omacut, see `desktop/LICENSE`) watches parent folders and re-arms after every change, because a theme switch replaces symlinks and files. The screenshot tool renders with a fresh config home so it never touches the user's saved choices.
- The fixture (`make_fixture.py`) is designed around the tests: bench stalls at its fourth T1 session and overhead press resets; a corrected set, a cleared set, an accidental start, a deleted custom split, an evening weigh-in that must not replace the morning one, an edited basketball game, a discarded ride, and a workout in progress whose sets must not count.

## Consequences

A new log line type needs a decision on the desktop side (read or skip) in the same change, or the parser's coverage check fails.

## Code paths

- `desktop/src/LineChart.qml`
- `desktop/src/Main.qml`
- `desktop/src/backend.h`
- `desktop/src/log.cpp`
- `desktop/src/log.h`
- `desktop/src/main.cpp`
- `desktop/src/metrics.cpp`
- `desktop/src/theme.cpp`
- `desktop/tests/gzclp-desk_tests.cpp`
- `desktop/tests/make_fixture.py`
- `desktop/tests/shots/shots.cpp`
