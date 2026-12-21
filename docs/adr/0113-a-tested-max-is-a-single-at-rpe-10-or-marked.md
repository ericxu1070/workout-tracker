# 113. A tested max is a single at RPE 10 or marked as a max attempt

Status: Accepted (Eric, 2026-12-20). Fixes issue #221.

## Context

The tested 1RM (`testedMax`, `testedMaxes`, `singles`) and the number a standing ranks (`rated`) counted every set of one rep with weight as a max. A programmed many-single day, such as a 10x1 at RPE 6, then read as a tested max: the Kotlin app pinned the demo squat at 280 lb for that reason, and the deleted comment called it a known-wrong value. The log had no way to tell a programmed single from a max attempt.

## Decision

- **A single counts as a tested max only when it is logged at RPE 10 or marked as a max attempt.** `SetLogged.testedSingle` is the one predicate; `singles` and both copies of `rated` (`lift_math.dart`, `strength_ui/rated.dart`) read it.
- **The mark is a new optional set field, `max_attempt`.** It is written only when true, so every set logged before it encodes byte for byte as before, and a line without it reads as not marked. `Commands.logSet` writes it only for a set of one rep, so a set edited to more reps loses it.
- **The workout shows a Max attempt switch under a set row whose reps are 1**, not a new column, so rows of other reps lay out as before. It is hidden for holds and for a set kept from a swapped-out exercise. Turning it on a logged set logs the set again.
- **The estimate side is unchanged.** `rated` still takes the best Epley estimate of sets of two or more reps; an unmarked single below RPE 10 joins neither side.
- **No Supabase migration.** Sets reach the backup as event JSON lines, so the new field travels inside the line.

## Consequences

- History cases with an unmarked single now have no tested max and rank by the estimate. They are in `flutter/test/fixtures/cases/history_changed.json`, written by `CHANGED_CASES=write` (2026-12-20, this ADR).
- The account fixture's lifter has only an unmarked deadlift single (1x315 in a 3x5), so the Strength screen no longer ranks deadlift or a total for them. Its case is in `flutter/test/fixtures/cases/account_text_changed.json`, which `strength_text_test.dart` reads in place of the Kotlin case with the same input; the strength goldens are rerendered.
- A lift whose logged sets are only singles that do not count has no rating. The Strength screen says "No tested max yet" on its row, and when every unranked lift is like that, the total hint says "Mark a single as Max attempt (or RPE 10) to count it" (Eric, 2026-12-20). A lift never logged keeps "Not logged yet", and while any lift is unlogged the hint stays "Log <lift> to rank your total" (`untestedLifts` in `strength_ui/rated.dart`).
- The Strength screen's note still reads "Yours is your heaviest single of the last 90 days"; it does not yet say which singles count.

## Code paths

- `flutter/lib/log/events.dart` (`SetLogged.maxAttempt`, `testedSingle`), `flutter/lib/log/commands.dart` (`logSet`)
- `flutter/lib/exercises/lift_math.dart` (`singles`, `rated`), `flutter/lib/strength_ui/rated.dart` (`rated`)
- `flutter/lib/workout/session.dart` (`SetRow`), `flutter/lib/workout/flow.dart` (`_log`)
