# 2. Quick logs and top-sets workouts are stats without a clock

Status: Accepted. Quick log now writes one-off sets with no session (ADR 36); the rules below still read the quick-log sessions old logs hold.

## Context

Besides a timed workout, a lifter can log a top-sets workout (one line per exercise with a set count) or a quick log between workouts. Neither runs a clock, and a quick log is off the program.

## Decision

- A top-sets session or quick log has no clock: its start is its estimated length before the time it was finished. The estimate for one line counts every set, their rest, and getting set up (four exercises and 14 sets come to 2510 s, about 40 minutes). A top-sets workout ends when Finish was tapped, seconds included, so a picked start keeps whole minutes to that end.
- A quick log is stats only. It never moves the rotation, never feeds the strength model behind adaptive weight suggestions, and is excluded from average workout length and from the gap estimate that predicts the next workout. Deleting one from History takes back nothing because it moved nothing. An open session answered "doesn't count" also leaves the rotation where it was.
- A past cardio session can be entered by hand during a workout, because only a live session is exclusive.
- Session and one-off ids are the epoch second, probed upward on a collision, because two quick logs can land in one second.
- A top-sets line is one record standing for several sets: muscle volume counts its set count, and the screens show it as a top set with a count, never as that many sets at its weight. A line with no prescription takes its logged count as its scheme so its reps never read as short. A top set lighter than prescribed says nothing about the prescription and never moves progression.
- History hides "left running" for both, shows a quick log's sets with no rest between them and no tier or stage, and rings the newest point on a chart when it is a top-sets day.
- Extra top-sets lines keep the order they were added, so logging one never moves a row.
- On a day with both, a real workout wins the day over a quick log.
- The desktop app counts a quick log's sets toward lift metrics but not as a workout: no duration bar and no session in its week. A session with no resolved sets is an accidental start, not a workout.

## Consequences

Any metric about workouts (duration, rotation, frequency) must exclude quick logs explicitly, while lift metrics include their sets.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/log/AppState.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Commands.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Muscles.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/History.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/TopSets.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Upcoming.kt`
- `app/src/test/java/dev/gzclp/tracker/log/CardioTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/QuickLogTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/TopSetsTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/SessionTimeTest.kt`
- `desktop/src/log.h`
- `desktop/src/metrics.cpp`
