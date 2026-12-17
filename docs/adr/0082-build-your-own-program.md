# 82. Build your own program, from scratch, in a guided flow

Status: Accepted (Eric, 2026-12-16). Flutter only (ADR 81). Extends ADR 5's custom splits, whose exercises each carried a 3-week wave.

## Context

Eric asked for "start from scratch for custom program, and walk through with nice ui making their own program, choosing exercises sets reps progressions, every 2 3 4 week increase weight option everything like that", with big buttons and an obvious path. Until now a custom program was a copy of a preset edited page by page, and every exercise in it ran the 3-week cycle (ADR 5).

## Decision

- **One flow, one decision a screen.** `settings_ui/program_builder.dart`: name, days a week and which days, each workout's exercises (picked from the library with figures, search and filters, reordered by dragging), sets and reps (grey suggestions that can be typed over), progression, then a review of the week with a figure a day. Back steps back, the cross leaves without saving, and only Save writes. The New program sheet offers Start from scratch first and largest, then a copy of a preset, which opens the same flow on the copy. A saved program opens again at its review from "Edit with the guide" on its page.
- **Entry points.** `SettingsNav.buildProgram(context)` (from scratch, returns the saved id or null; onboarding calls it), `copyProgram(context, preset)` and `editProgram(context, id)`.
- **Rules per exercise.** Add weight every workout or once every 1 to 4 calendar weeks, double progression (reps up to a top, then weight), keep the weight, or the 3-week cycle as before. The progression step sets one rule for every exercise and each exercise can override it. Suggestions and their sources are `docs/formulas.md` section 28.
- **The log, additively.** `program_define` gains an optional `weekdays` list and an optional `progression` object per exercise (`docs/log-format.md`, "Progression rules"). An exercise with a rule writes the same reps three times, so a reader without rules sees a flat 3-week cycle. A rule's state is keyed `<sets>x<reps>`, which has no comma and never names a cycle's `<sets>x<a>,<b>,<c>` key. Its progression lines use the `custom` tier with that key as `scheme`, so Kotlin stores them in the same map and the fold digest is the same in both apps. The week of the last change, which an every-N-weeks rule needs, is kept beside that state from the line's time and is not part of the digest.
- **Edits keep history.** Saving writes one `program_define`. A rule change keeps the key and so the weight. A sets or reps change gives the exercise a new key; the save writes an `initial` line carrying the weight the exercise had in the old version, so the next workout starts where the last one ended. Old sessions keep the scheme they were done at.
- **Weekdays are shown, not scheduled.** The rotation stays in day order, so a missed day moves to the next.

## Lean

`proofs/RepsilonProofs/Program/Model.lean` states the rules (`Plan`, `planAdvance`, `weekOf`), mirroring `Plans.advance` in `engine/program.dart`. `Program/Theorems.lean` proves: keeping the weight never moves it; nothing logged moves nothing; the weight never drops, and rises only after a workout with every set at its reps; every N weeks waits N weeks, adds once they pass, and two increases are at least N weeks apart; double progression adds weight only at the top and keeps the reps between the bottom and the top; a week starts on Monday.

- **Tie.** V: `proofs/vectors/program.json` gains `plan` (19,488 cases: seven rules, three targets, three rep lists, two weights and steps, four weeks) and `weekOf` (61 days), replayed through `Plans.advance` and `Plans.weekOf` in `flutter/test/proofs/program_vectors_test.dart`. C: `planWeeksMax` and `planHoldStep` in `lean_constants_test.dart`.
- **Flip.** `week - s.week >= weeks` to `>` in `Plans.advance`: the tie failed with `Expected: ['weight_increase', 105, 8, 1]`, `Actual: <null>`. Reverted.

## Consequences

- Kotlin folds a log with built programs to the same history (it ignores the new fields), but its Program page and next workout show each ruled exercise as a flat 3-week cycle. ADR 81 keeps Kotlin as it is.
- `oracle/parity.md` marks `program.splits`, `split.screen`, `sheets.new-split` and `lift.next-time` changed.
- A deload after misses, kilograms, and creating a new exercise from the picker are not part of the flow.
