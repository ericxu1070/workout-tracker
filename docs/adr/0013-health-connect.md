# 13. Health Connect records are written whole, never as fragments

Status: Accepted

## Context

The app writes workouts, cardio and weigh-ins to Health Connect and never reads. Health Connect records are whole sessions, and its constructors validate segment types.

## Decision

- Ending or editing a workout writes the whole session. An accidental start with no sets is never written. A workout trimmed by deleted sets is rewritten whole, and one with nothing left is removed.
- A discarded cardio session that was still in progress was never written, so deleting it writes nothing.
- The test builds each mapped record with Health Connect's own constructor, which rejects a segment type the session type does not allow, as the check that every mapped segment fits a strength session.

## Consequences

Health Connect never holds an empty or partial workout.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/health/Health.kt`
- `app/src/test/java/dev/gzclp/tracker/health/HealthRecordsTest.kt`
