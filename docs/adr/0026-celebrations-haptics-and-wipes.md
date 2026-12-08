# 26. Celebrations, haptics and palette wipes are part of the Loaded motion mode

Status: Accepted

## Context

The app has motion modes. Loaded adds haptics, a landing splash, palette wipes and bigger celebrations; every mode still celebrates a record. Celebrations must never get in the way of logging or replay a milestone already shown.

## Decision

- Every mode celebrates a record; Loaded's landing also splashes. The record baseline is remembered across the session's quarter-second tick so the log is scanned once per finished workout. A record's thud is the set's own landing; a milestone's bursts land one after another.
- Milestones grow with the streak: fireworks in the upper half from 56 days, one more each step, and further cannon volleys from 112 days. The milestone's dim sits behind the number so it reads over any screen; a record, which plays mid-workout, gets none. Badge and pill draw over the confetti.
- The overlay is drawn last, over the sheets, and takes no touch, so a real touch mid-party still logs the next set.
- A milestone plays once and never again: not after a delete and re-log the same day, not the next morning, and not when a run shortened by a deleted entry climbs back. A new run after a break plays from 7 again. A celebration killed before it played plays on the next launch.
- Haptics: a pushed page rises and a page popped by a tap or Back lands, but a swiped pop does not; a sheet rises, and one closed by a tap or Back lands, but one flung away does not. Loaded sinks a pressed control a little deeper and returns it on a critically damped spring. A held repeat button clicks again every 70 ms after the long-press timeout, and the long press swallows the release click.
- Palette wipes: the wipe layer lives above the motion object, which a mode change replaces, so a wipe started in one mode finishes in the other; a new mode copies the last tap, the wipe's origin. Each still is taken from the content layer alone, under the other wipes, so it is not baked in twice. Wipes draw newest first, so an older wipe's still covers the newer one's where it has not reached yet. At most `MAX_RUNS` (4) run at once, because each still is a full-screen bitmap; the oldest, nearly spread, ends early.

## Consequences

Celebration state is a played-marker that must survive deletes and restarts; tests cover each replay case.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Celebration.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Wipe.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/CelebrationShots.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/CelebrationTest.kt`
