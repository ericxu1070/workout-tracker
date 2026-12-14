# 46. A move the log defines itself masks a new built-in with its id

Status: Accepted

## Context

Wave 5 adds built-in moves the Kotlin app does not have (W5-E, 2026-12-13): `Catalog.added` in `flutter/lib/engine/programs.dart`. Their ids are slugs of common names, `crunch` or `high_plank`, and Kotlin writes a custom exercise's id as the slug of its name. A log from the Kotlin app can define a custom "Crunch" with the id `crunch`. Kotlin folds that id with no muscles, no bodyweight factor and no hold, because its catalog lacks it. A lookup in the new catalog would give it the built-in's muscles, factor and hold, and the log would fold to a different history than Kotlin gives it.

## Decision

- The log's definition wins. `Builtins` (`flutter/lib/log/builtins.dart`) answers every catalog lookup the fold, the digest and the commands make: hold, one-sided, barbell, muscles, bodyweight factor and equipment. It knows the ids the log defines with `exercise_define`. For those ids, or any id with the same catalog key (lowercase, `-` as `_`, `weighted_` and `assisted_` removed), it answers from the Kotlin catalog alone.
- `AppState.fold` reads every `exercise_define` in the log before it folds, so a use before the define, and a define a remap later drops, still mask. `AppState.apply` adds each new define. `AppState.builtins` carries the view, and the digest prints a `move` line for every move but an added built-in the log never defined, compared with `Catalog.original`.
- Only defines mask. A log that names a new id without defining it gets the built-in; no Kotlin path writes such a line.
- Program start writes `exercise_define` for `Catalog.original` only, the 117 moves Kotlin writes, so the commands stay byte for byte. The new moves come from the default catalog.
- Display that has no log (the exercise pages, filters and figure) uses `const Builtins()`, the whole catalog.

## Consequences

- `flutter/test/log/builtins_test.dart` folds `oracle/fixtures/builtins-log.jsonl`, a log that defines all 49 new ids as custom exercises, to the digest Kotlin's `OracleDigestTest` wrote for it. It also fails if any file but `builtins.dart` reads the catalog tables, or if code under `lib/log/` uses the whole-catalog view.
- A user with a custom exercise named like a new built-in keeps their own: its sets stay reps, it has no factor, and its muscles come from its name's words, as in Kotlin.

## Code paths

- `flutter/lib/log/builtins.dart`
- `flutter/lib/log/app_state.dart` (`AppState.fold`, `builtins`)
- `flutter/lib/log/digest.dart` (`move` lines)
- `flutter/lib/engine/programs.dart` (`Catalog.original`, `Catalog.added`)
- `flutter/test/log/builtins_test.dart`
- `oracle/fixtures/builtins-log.jsonl`
