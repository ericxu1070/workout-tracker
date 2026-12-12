# 35. A workout left open asks before it ends

Status: Accepted

## Context

A workout stays open until End workout is tapped. One left open for hours, or overnight, reads as a workout hours long, and the next one cannot start until it ends.

## Decision

- When the open workout's newest set, or its start while it has no set, is more than 3 hours old, the app shows the Still lifting? sheet (`ui/StillLifting.kt`, shown from `MainActivity`). The longest rest the app times is minutes, so 3 hours without a set is a workout left open, and an evening workout left open is caught before the next morning's.
- Keep going leaves the workout open and does not ask again for it until the app opens anew. Dismissing the sheet does the same.
- Finish workout ends it at that set's time, with lines the log already has: the `session_end` and `progression` lines End workout writes, stamped with the last set's time, so its duration runs from the start to the last set. A program workout that needs a new 5RM asks for it first, as End workout does. A top-sets workout ends with its estimated length. A workout with no set writes `session_discard`, as End workout does (ADR 36), never an empty `session_end`. No set is cleared.
- The sheet reads only `ActiveSession.sets` times and `startedAt`.
- `AppModel.now` reads `AppModel.clock`. `Demo.build` sets it to run on from the demo's own time, and `AppModel.reset` gives the phone's clock back, so every test that seeds the demo opens on a workout minutes old.

## Consequences

A workout paused for more than 3 hours with the app open asks too; Keep going answers it.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/StillLifting.kt`
- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/AppModel.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/Demo.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/StillLiftingRuleTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StillLiftingTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StillLiftingShots.kt`
