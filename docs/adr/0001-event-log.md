# 1. The log is an append-only event file, folded into state

Status: Accepted

## Context

Everything the phone records is a line in `gzclp-log.jsonl` (see `docs/log-format.md`). The state the screens show is a fold over those lines. Some lines change the meaning of lines written before them, and the phone, the desktop app and the backup all read the same file, so the rules for reading it have to hold everywhere.

## Decision

- A corrected set keeps its place in time: its timestamp stays the one from when it was first logged, so a correction never reorders or stretches a session. The desktop reader keeps the original `ts` and order too.
- An `exercise_remap` rewrites only the lines before it. `apply` records the remap and leaves earlier lines alone; `fold` applies the rewrite. Because a remap, or a set deleted from a finished workout, changes what earlier lines led to, the store folds the state again from the file rather than applying such a line incrementally. A `set_clear` on a finished workout is still applied incrementally so an incremental reader stays in step with a fresh fold.
- Built-in program ids, malformed splits and built-in stretch routine ids cannot be redefined by a custom definition line.
- If a day is deleted mid-workout, `repoint` has already moved the rotation, so the next day is returned unchanged.
- A log from an older schema version reads as nothing and is set aside as `.old`, so new seq numbers never collide with it.
- Deleting a workout keeps the starting weights typed for its new exercises: they are user input, not something the workout derived.
- Lines are ordered by when things were done, not when they were entered: a back-dated cardio session sorts by its own time.
- A day's body weight is its earliest (morning) weigh-in, compared on the clock it was written with. A day is attributed by the UTC offset it was logged with, so after flying east each day stays where it was logged.
- A planned workout today is not missed until the day is over. Every counted streak day holds a weigh-in, so a streak can reach no further back than the first weigh-in.
- A stretch with a timestamp the log never writes is skipped, while a workout with no time still marks its day.
- Near the bottom of the valid weight range the weigh-in scale shrinks its low side so every stop is a weight the log accepts.
- A line logged as `custom` keeps reading back as custom after later formats appear.
- Old preferences migrate rather than reset: the former Liquid Glass theme id maps to Midnight colors plus the glass switch, and a water goal stepped to before goals followed activity carries over unless it was the old 2500 ml default.
- The demo log writes each day's lines in the order they happened, as the phone would append them, and leaves out mid-workout drinks so each day stays in time order.

## Consequences

Readers can trust time order and seq order. Any new line type that rewrites history must go through a full re-fold, and the desktop reader must mirror the same rules (see 0030).

## Code paths

- `app/src/main/java/dev/gzclp/tracker/Prefs.kt`
- `app/src/main/java/dev/gzclp/tracker/log/AppState.kt`
- `app/src/main/java/dev/gzclp/tracker/log/BodyWeight.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Store.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Streak.kt`
- `app/src/test/java/dev/gzclp/tracker/log/CardioTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/DayMixTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/HistoryDeleteTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/SessionEditTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/StreakTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/WeekTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/Demo.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/TopSetsUiTest.kt`
