# 5. Progression rules and the adaptive strength model

Status: Accepted

## Context

The programs prescribe weights (GZCLP tiers, 3-week cycles, custom splits). An adaptive model watches logged sets and can suggest heavier weights. Both must be predictable, and the numbers in the tests come from the specification, not from the code.

## Decision

- Cycle rule: every heavy-week set at its target reps (8 in the built-in cycle) earns the next cycle at base plus bump; anything less repeats the cycle. A custom slot carries its own weeks (`Slot.wave`); the cycle's weeks are only its default. Cycle bases round 65% of the 5RM to 5 lb (146.25 becomes 145, 159.25 becomes 160). Custom splits rest by each week's reps, so Settings shows them no rest row.
- Strength model: per-set e1RM uses RIR = 10 minus RPE when RPE is logged, otherwise 0 for an AMRAP last set and 2 for fixed sets. The estimate rises with alpha 0.4 and falls with alpha 0.15, so one weak session cannot drag it down as fast as a strong one lifts it. Sets over 12 reps are ignored. A single at RPE 10 is a 1RM at the load itself; a single with reps left is estimated as three reps to failure.
- A manual weight edit is a strong observation: it counts as a set at RIR 2 at the slot's prescribed reps and updates the model with alpha 0.6, then the model's suggestion is computed for every sibling tier (target RIR 2 for T1 and T2, 3 for T3 and cycle weeks).
- A suggestion shows only when it beats the engine's weight by at least one increment (5 lb upper body, 10 lb lower body). The "Auto-adapt weights" setting applies it at session start.
- The new-log hint offers a T2 weight scaled by the margin by which T1 beat its target, rounded to a step and capped by the 1RM estimate; it shows only when the margin reaches one full step.
- A substitute's short sets never count toward the original lift's progression, and a top set lighter than prescribed never moves progression.
- Plates: a tie between two loadable weights rounds to the lighter; the per-side search is not greedy (50 a side is two 25s); among combinations the conventional one with fewer plates wins.
- Warm-ups apply to barbell lifts at six reps or fewer; a cable fly is never loaded on a bar.
- Records and maxes: a single counts as the weight lifted, not Epley's estimate. The tested max is the heaviest single only and holds until beaten; a single heavier than reps predict ranks at the weight lifted, a light programmed single never pulls the standing under what reps show, and a tie goes to the single.
- The exercise page charts each session's best of the two weeks up to it, so a light day (GZCLP T2) never reads as lost strength. Estimated and tested 1RM are shown side by side and named in full, because an estimate from reps is not a weight lifted, and each workout's own numbers stay in the readout.

## Consequences

Changing an alpha, a threshold or a rounding rule changes user-visible weights; the tests encode the spec's worked numbers and must change with it.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/engine/Cycle.kt`
- `app/src/main/java/dev/gzclp/tracker/engine/Program.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Settings.kt`
- `app/src/test/java/dev/gzclp/tracker/engine/CycleTest.kt`
- `app/src/test/java/dev/gzclp/tracker/engine/PlatesTest.kt`
- `app/src/test/java/dev/gzclp/tracker/engine/StrengthTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/LogTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/NewLogHintTest.kt`
- `app/src/test/java/dev/gzclp/tracker/log/RecordTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/OpenSessionTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/SplitUiTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/TestedMaxTest.kt`
