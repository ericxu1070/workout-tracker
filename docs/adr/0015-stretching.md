# 15. Stretch routines follow their published sources and a frame-driven clock

Status: Accepted

## Context

The stretch library holds built-in moves and routines, several taken from well-known programs, and a guided player that counts aloud. Timings must match the sources, and the spoken count must match the clock.

## Decision

- Sources. The first 26 moves are the app's own; the moves added after them come from the famous routines. Starting to Stretch (r/flexibility): per stretch 10 bumps, hold 10 s, 10 bumps, hold 20 s, 10 bumps, hold 30 s, so 90 s a side. Simple 6 (Joe DeFranco): roll 10 passes a spot, hold 30 to 45 s a side, two sets of 8 to 10 dislocations. Limber 11 (Joe DeFranco): roll 10 to 15 passes a leg, 30 to 60 s on the ball, 5 to 10 reps a side of each drill, 10 circles each way for the hydrants, 20 to 30 s a side on the piriformis, 5 to 10 reps a side of the hip flexor stretch, each rep held 3 s at the bottom. Sun salutation A (Ashtanga): one loop is a round of about a minute, five breaths in down dog, so 300 s is five rounds.
- A one-sided move's hold covers both sides (60 is 30 s a side, within ACSM's 10 to 30 s per hold). The side switch counts down like getting ready, is already on the second side, and is extra to the hold; a one-second one-sided hold leaves no second side. A move skipped while still getting ready was never held and does not count.
- Timing of reps: reps fit the hold (2.67 reps of 7.5 s in 20 s become three of 6.67 s so the last ends with the hold). A still stretch's slow tempo plays brisker as reps, a drill keeps its own, and the catalog may set a move's pacing outright. The figure is at the far end whenever the timer says hold, including the catalog's longer holds.
- Speech uses `QUEUE_FLUSH`, so a late word never talks over the next and the count always says the second on the clock; a count never speaks over "Start". A flushed utterance's `onStop` does nothing because the next utterance holds audio focus and `hush()` releases it.
- The player's clock runs on frames, so the screen is kept on while the player is open; each frame's advance is capped at 250 ms so a stalled frame resumes rather than skipping ahead. The routine is held for the whole session so a log change mid-routine cannot rebuild After workout under the player. Leaving logs a partial routine only when it is not finished and not a configuration change.
- The phase label is the large text; the rep counter shows from the start so the ring does not jump; digits are keyed from the right. A move can appear twice in a routine, so list keys count earlier copies.
- Names are sentence case, except published routine and move titles and proper nouns. Custom routine ids never collide with library ids, including a custom routine saved before the library existed under an id a library name would generate. The Flexibility days share one routine id and are one choice in Settings. Every program day's areas fold into the after-workout routine, ordered so the session's lift comes first.

## Consequences

Changing a source routine's numbers means changing the catalog's per-move seconds and the schedule tests together.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/stretch/StretchCoach.kt`
- `app/src/main/java/dev/gzclp/tracker/stretch/StretchMoves.kt`
- `app/src/main/java/dev/gzclp/tracker/stretch/StretchRoutine.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Settings.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Stretch.kt`
- `app/src/test/java/dev/gzclp/tracker/stretch/CustomStretchTest.kt`
- `app/src/test/java/dev/gzclp/tracker/stretch/StretchLibraryTest.kt`
- `app/src/test/java/dev/gzclp/tracker/stretch/StretchScheduleTest.kt`
- `app/src/test/java/dev/gzclp/tracker/stretch/StretchTest.kt`
