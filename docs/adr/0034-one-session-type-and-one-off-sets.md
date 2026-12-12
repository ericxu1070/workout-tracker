# 34. One session type, and one-off sets outside it

Status: Accepted

## Context

A session had a mode string and three flags (`open`, `top`, `quick`). Open workout was never used, a quick log had to be a whole session with a start and an end, and every reader had to drop sessions that ended with no set.

## Decision

- A session runs with a clock or without one: a top-sets day has no clock, every other session has one. Whether a finished session is a top-sets day or an old quick log follows from its sets (a top-sets line carries `sets`), so the log needs no new field and every old line reads as before.
- Open workout is gone. Old `"open"` sessions read as timed sessions whose `session_end.counts` says whether they moved the program.
- Quick log writes one-off sets: `one_off` lines that share an id and belong to no session, cleared together by `one_off_clear`. It starts and ends nothing, so it works during a workout or a cardio session. It opens on the exercise list, so a move done before is four taps from the Workout tab: the menu, Quick log, the move, Log.
- A one-off counts wherever an old quick log did (History, the exercise page, estimated 1RM, the muscle map, weekly volume, the day markers) and also as a day trained for the streak, which an old quick log never was. It is not a workout: the week's workout count and gym time leave it out, and it never moves the program.
- History opens a one-off on the session page, as it opened a quick log, with no duration row. Deleting its exercise deletes the entry, since an entry holds one exercise.
- A session that ends with no set writes `session_discard`, not `session_end`. The fold drops an old session that ended with no set, in one place, so no reader filters empty sessions.
- The desktop app skips the three new types for now; it reads no one-off sets.

## Consequences

`AppState.sessions` is workouts only and `AppState.records` is every set group in time order: a lift stat reads `records`, a workout count reads `sessions`. Rules for old quick logs (ADR 2) still hold for the lines that have them.

A one-off takes no time, where an old quick log carried an estimate from its sets. Its day still gets a lift marker, at the smallest size, and a screen reader hears its sets as its History row prints them (`setsLine`), not "Lifting 0 min". Month's session count and average session leave it out, since it is no session. A finished workout whose last set is cleared drops out step by step as it does in a fold, so no path keeps a session with no set.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/log/AppState.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Commands.kt`
- `app/src/main/java/dev/gzclp/tracker/log/DayMix.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Events.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Remap.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Streak.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Week.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/DayMarker.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/History.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/QuickLog.kt`
- `app/src/test/java/dev/gzclp/tracker/log/GoldenLogTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/OneOffTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/QuickLogTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/QuickLogUiTest.kt`
- `desktop/src/log.cpp`
- `docs/log-format.md`
