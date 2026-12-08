# 33. Muscle volume and the day's training mix are measured against fixed targets

Status: Accepted

## Context

The muscle map shades each muscle by recent sets, and each day's activity ring mixes lifting, cardio and stretching.

## Decision

- The weekly target is 10 sets per muscle. A day wants a seventh of that (one set is a level of 0.7), the target scales with the span (four weeks want 40 sets), and a week three days in still wants a full week's, so partial weeks are not inflated.
- Day mix intensity is minutes against a reference: 75 lifting minutes, an hour of cardio at RPE 7, 30 stretching minutes. A cardio session with no RPE counts as RPE 6.
- The muscle map's Day view uses the last day lifted, so it has sets of its own.

## Consequences

Changing a target changes every shade and ring; the tests pin the arithmetic.

## Code paths

- `app/src/test/java/dev/gzclp/tracker/log/DayMixTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/MuscleTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/MuscleMapTest.kt`
