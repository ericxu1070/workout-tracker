# 26. Celebrations and haptics

Status: Accepted

## Context

The app celebrates a record and a streak milestone. Celebrations must never get in the way of logging or replay a milestone already shown.

## Decision

- The record baseline is remembered across the session's quarter-second tick so the log is scanned once per finished workout.
- Milestones grow with the streak: fireworks in the upper half from 56 days, one more each step, and further cannon volleys from 112 days. The milestone's dim sits behind the number so it reads over any screen; a record, which plays mid-workout, gets none. Badge and pill draw over the confetti.
- The overlay is drawn last, over the sheets, and takes no touch, so a real touch mid-party still logs the next set.
- A milestone plays once and never again: not after a delete and re-log the same day, not the next morning, and not when a run shortened by a deleted entry climbs back. A new run after a break plays from 7 again. A celebration killed before it played plays on the next launch.
- Haptics: logging a set confirms with the system's haptic. A held repeat button clicks again every 70 ms after the long-press timeout, and the long press swallows the release click.

## Consequences

Celebration state is a played-marker that must survive deletes and restarts; tests cover each replay case.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Celebration.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/CelebrationShots.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/CelebrationTest.kt`
