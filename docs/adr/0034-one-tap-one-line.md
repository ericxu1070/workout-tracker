# 34. A tap on a logging button writes one line

Status: Accepted

## Context

A fast second tap on a button that writes to the log wrote a second line. Water's pill, page button and cup each logged two cups. A set's check logged the set, then cleared it again. Save on a sheet stays on screen while the sheet slides away, so Save cardio, Save on a weigh-in and Add on a scanned food each wrote twice. Quick log's Log and the stretch player's Log routine did the same.

The commands could not catch most of these. Two cups or two weigh-ins in a row are each a valid intent, and a check's second tap, once the screen redraws, is a valid clear.

## Decision

- Every button that appends to the log wraps its handler in `once` (`ui/Components.kt`). A call within 400 ms of the last one that ran is dropped.
- The guard sits on the control, not in `Commands` or `AppModel.dispatch`. Only the control knows that two calls are one gesture. Its last-run time lives in a plain remembered array, outside the snapshot, so a second tap that arrives before the screen redraws, while the handler still holds the first tap's state, is dropped too.
- 400 ms is longer than Android's 300 ms double-tap window and the 200 ms a sheet takes to slide away, and shorter than the cup's 420 ms drain, so a second cup poured while the first drains still counts.
- `once` reads `SystemClock.uptimeMillis`, which Robolectric does not move with Compose's test clock. Tests move both clocks with `passTime` and `tapTwice`.

## Consequences

A new button that writes to the log uses `once`. A user who clears a set within 400 ms of logging it has to tap again. A test that taps one such button twice lets `ONCE_MS` pass between the taps with `passTime`.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/TopSets.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Water.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Food.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Cardio.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Sheets.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/QuickLog.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Stretch.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/OneTapTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/OneTapAppTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/TapTwice.kt`
