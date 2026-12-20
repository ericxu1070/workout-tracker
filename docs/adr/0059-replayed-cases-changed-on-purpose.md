# 59. Any replayed case the port changes on purpose is pinned from Dart

Status: Accepted

## Context

ADR 41 lets the figure cases differ from Kotlin where the port changes a move on purpose. The other engine cases (`flutter/test/fixtures/cases/<name>.json`, replayed by `replay` in `flutter/test/engine/cases.dart`) had no such path, so any change on purpose failed its Kotlin cases. The phone playtest of 2026-12-14 (W9) found that the built-in Desk reset routine, which promises "no mat or floor needed", holds the Seated spinal twist, a floor move. Kotlin has the same routine. The port swaps in the standing Spine backbend, which changes eight Kotlin cases: three in `stretch_player.json` and five in `stretch_routines.json`.

## Decision

- ADR 41's rule holds for every replayed file: the Kotlin file stays as Kotlin writes it, and the cases the port changes on purpose live in `flutter/test/fixtures/cases/<name>_changed.json`, each a Kotlin case's input with the Dart output.
- `replay` skips each Kotlin case whose whole input matches a changed case, and checks the changed cases against Dart. It fails if a changed case has no Kotlin case to replace.
- `CHANGED_CASES=write flutter test <file>` writes each changed case's output again from Dart, keeping the inputs. To change another case on purpose, add its Kotlin input with a null output and run that once, then check the diff against the Kotlin output.
- Each change on purpose names its source and date in its `oracle/parity/` row. `oracle/parity/` is gone since the cutover (ADR 108); the `_changed.json` files and their commits are the record.

## Consequences

- As with ADR 41, a changed case catches a regression but not a mistake in the change itself; `flutter/test/stretch/routine_text_test.dart` checks what the Desk reset change is for.
- The log is unchanged: a Desk reset session still writes a `stretch` line of the same shape, now naming `spine_standing_backbend` where it named `spine_seated_twist`, and old lines fold as before.

## Code paths

- `flutter/test/engine/cases.dart` (`replay`)
- `flutter/lib/stretch/stretch_routine.dart`
- `flutter/test/stretch/routine_text_test.dart`
- `flutter/test/fixtures/cases/stretch_player_changed.json`
- `flutter/test/fixtures/cases/stretch_routines_changed.json`
