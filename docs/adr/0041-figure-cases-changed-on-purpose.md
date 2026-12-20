# 41. Figure cases the port changes on purpose are pinned from Dart

Status: Accepted

## Context

ADR 39 replays every move against the Kotlin app's own output (`flutter/test/fixtures/cases/figure_*.json`), so a change to a move fails its case until Kotlin makes the same change. Wave 5 changes some moves and tints in the port only, at the owner's request (W5-D, 2026-12-13): the archers, the front rack, one-sided lighting and the worst moves an audit found. Kotlin stays as it is and `FigureCasesTest` checks that the checked-in Kotlin files are what Kotlin writes now, so those files cannot be edited to the new output.

## Decision

- The Kotlin files stay as Kotlin writes them. The cases the port changes on purpose live in two files written from Dart: `flutter/test/fixtures/cases/figure_changed.json` for moves and `flutter/test/fixtures/cases/figure_focus_changed.json` for the light on the figure, each line a Kotlin case's input with the Dart output.
- `moves_test.dart` and `focus_test.dart` check each changed case against the Dart output and skip the Kotlin case with the same input. A case is matched by its whole input, and a test fails if a changed case has no Kotlin case to replace, so a typo or a renamed move cannot pin nothing.
- `CHANGED_CASES=write flutter test test/form/moves_test.dart test/form/focus_test.dart` writes each changed case's output again from Dart, keeping the inputs. To change another move on purpose, add its Kotlin input with a null output and run that once.
- Every other case still matches Kotlin to 1e-6. Each change on purpose names the owner and the date in its `oracle/parity/` row. `oracle/parity/` is gone since the cutover (ADR 108); the `_changed.json` files and their commits are the record.

## Consequences

- A changed case pins the port to itself, so it catches a regression but not a mistake in the change; `flutter/test/form/sides_test.dart` checks what each change is for (the front rack, each archer over each arm, one side lit).
- Once the Kotlin app is removed (ADR 108 moved the cases to `flutter/test/fixtures/cases/`), the two files are the only record of the changed moves, and the rest stay Kotlin's last output.

## Code paths

- `flutter/test/form/cases.dart` (`changedCases`, `caseKey`)
- `flutter/test/form/moves_test.dart`
- `flutter/test/form/focus_test.dart`
- `flutter/test/fixtures/cases/figure_changed.json`
- `flutter/test/fixtures/cases/figure_focus_changed.json`
