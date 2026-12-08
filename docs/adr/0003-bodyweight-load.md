# 3. Bodyweight moves are scored on effective load

Status: Accepted

## Context

Pull-ups, dips and similar moves are lifted with the body. Comparing them across lifters and over time needs a load that includes the body, and old lines typed before a move was marked bodyweight hold the body weight in the weight field.

## Decision

- Effective load is the move's bodyweight factor times body weight, plus the weight added. Assistance always counts as negative whatever sign it was stored with. A set with no body weight on record has no estimate. So 100 lb body plus 100 lb added scores the same as 200 lb body plus nothing, and less help is better (25 lb of help beats 40).
- The set event snapshots `bodyweightLb` when it is logged, so later weigh-ins never rewrite history. A quick-logged bodyweight move snapshots it too.
- When an `exercise_remap` makes a move bodyweight, the weight typed earlier was the body weight: it moves to `bodyweight_lb` with nothing added, so body weight is never counted twice.
- A swap never touches the slot's own progression, so the substitute's sets cannot move the original lift's weights.
- The desktop app applies the same rules (for example pull-up at factor 1.0 and dip at 0.95 of a 180 lb body weight, then Epley).

## Consequences

The phone and desktop must keep the factor table and the remap rule identical; their tests pin the same worked numbers.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/log/Remap.kt`
- `app/src/test/java/dev/gzclp/tracker/log/CalisthenicsTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/QuickLogTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/RemapTest.kt`
- `desktop/src/log.cpp`
- `desktop/src/metrics.cpp`
- `desktop/tests/gzclp-desk_tests.cpp`
