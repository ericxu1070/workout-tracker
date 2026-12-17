# 60. Set counts, recovery, one-sided stretches and GZCLP stages follow the research

Status: Accepted. Flutter port only (Eric, 2026-12-14); the Kotlin app keeps its rules.

## Context

`docs/formulas.md` (#283) checked each formula against published research and found four that disagree with it. Eric read it on 2026-12-14 and said "change all". This ADR records the four changes, the sources read for each, and the numbers that come from no paper.

Sources marked *(full text)* were read whole; *(abstract)* means only the PubMed abstract could be opened.

## Decision

### 1. A secondary muscle's set counts as half a set

`Muscles.credit` gives what one set counts for each muscle it trains: 1 for a primary muscle, 0.5 for a secondary one. Pelland JC et al., *Sports Med* 2026;56(2):481-505 *(abstract)*: "weekly set volume/frequency for indirect sets was quantified as 1 for 'total,' 0.5 for 'fractional,' and 0 for 'direct.'" and "The relative evidence for the 'fractional' quantification method was strongest".

Every weekly set count reads it:

- **Muscles card, Sets view:** shades, lists and keys each muscle by `MuscleWork.load`, written to the half set ("4.5 sets"). Three workouts of 3 × 5 bench press now read chest 9 sets, triceps 4.5, front and side delts 4.5; they read 9, 9 and 9.
- **Exercises, the span map** (Day, Week, Month): the same count, and what TalkBack hears of it.
- **History, Sets by muscle group:** a row puts its count under the group's name when the two do not fit on one line ("Shoulders" broke mid-word beside its half-set count at 320 dp and 200% text). A set counts for a group as its most for any one muscle of the group: 1 when one of its primary muscles is in the group, else 0.5 when a secondary one is. A deadlift now adds 1 to Back and 1 to Legs; it added 1 to Back only (its first primary muscle). An exercise with no known muscles adds to no group; it added to Back. The rows read "4.5 of 10".
- **Recovery** builds its hits from the same credit.
- **Train at home** reads Recovery and the days since each muscle was trained, not set counts, so item 2 is its only change.

`MuscleWork.sets` and `MuscleWork.load` are unchanged, so the log digest prints the same lines. A group can hold two muscles one set trains (a squat: quads and glutes, both Legs), so a group's count is not the sum of its muscles' counts; `flutter/test/history/half_sets_test.dart` checks that each group's count lies between its largest muscle's count and their sum, and equals the sum where one set trains one muscle of the group.

### 2. A set taken to failure weighs three sets in Recovery

A set the strength model reads at 0 reps in reserve (`rirForSet`: an AMRAP or a missed set with no RPE, or RPE 10) adds `failureFactor` = 3 sets of fatigue; an AMRAP logged at RPE 8 counts as 1. A top-sets line counts its one top set that way and its other sets as 1 each. The time constants are now 24 h for big muscles and 18 h for small ones.

**The factor.** Refalo MC et al., *Sports Med Open* 2023;9:10 *(full text, Table 3)*: six bench press sets at 75% 1RM, taken to failure or stopped at 1 or 3 reps in reserve, lost 0.15, 0.09 and 0.05 m/s of lifting velocity 4 minutes after. Failure over 3 reps in reserve is 0.15 / 0.05 = 3.0, the factor used. It is a measure of fatigue right after the session, applied here to its whole decay: that step is this ADR's judgment. Morán-Navarro R et al., *Eur J Appl Physiol* 2017;117(12):2387-2399 *(abstract; the full text is paywalled)*: "recovery from the 3 × 5(10) and 6 × 5(10) protocols was significantly faster between 24 and 48 h post-exercise compared to 3 × 10(10)". The model matches that order only with a factor above 2 (3 sets to failure must outweigh 6 short of it); at 3 they read 9 against 6, back in 59 h against 49 h.

**The fit.** `tools/recovery-fit.py` fits the model, `deficit(t) = c × sets × (k for failure sets) × exp(-t / τ)`, with a scale per study, to the countermovement jump deficits two full texts report at 6, 24 and 48 h (weighted by each mean's SD / √n):

| Study | Protocol | 6 h | 24 h | 48 h |
|---|---|---|---|---|
| González-Badillo 2016, *Int J Sports Med* 37(4):295-304, Table 2 *(full text)* | 3 × 4(8), half the possible reps | 0.7% | 0.5% | -1.9% |
| | 3 × 8(8), to failure | 8.5% | 6.1% | 4.4% |
| Pareja-Blanco 2019, *Sports* 7(3):59, Table 3 *(full text)* | 60% 1RM, 20% velocity loss | 7.8% | 6.9% | 4.8% |
| | 60% 1RM, 40% velocity loss | 8.1% | 7.1% | 6.6% |
| | 80% 1RM, 20% velocity loss | 4.5% | 4.5% | -0.6% |
| | 80% 1RM, 40% velocity loss | 3.5% | 3.6% | 0.1% |

Pareja-Blanco stopped every set at a velocity loss, none at failure by design; its authors call 40% "to, or very close to, muscle failure". So the fit is run three ways:

| Pareja-Blanco's 40% sets | Points | k | τ (h) | χ²/dof | p, τ = 24 h | p, τ = 18 h | p, k = 3 |
|---|---|---|---|---|---|---|---|
| counted as failure | 18 | 0.93 | 39.5 | 31.5 | 0.20 | 0.04 | 0.00 |
| counted as short of failure | 18 | 28.0 | 41.1 | 29.9 | 0.16 | 0.03 | 0.65 |
| left out | 12 | 20.2 | 29.0 | 23.6 | 0.61 | 0.20 | 0.63 |

(p: the drop in fit from fixing that value, scaled by χ²/dof, on one degree of freedom.)

The fit pins neither number. A χ²/dof of 24 to 32 says one exponential does not describe these studies: González-Badillo's half sets were back by 6 h, while its failure sets were still 4.4% down at 48 h. k runs from about 1 to 28 with how one study is read, and τ from 29 to 41 h. Refalo pulls the other way: six bench sets to failure were back by 48 h (velocity change 0.00 m/s). Since no paper gives a usable τ, the time constants are the app's estimate from `formulas.md`, chosen so that 6 sets short of failure read back at about 48 h, inside the 24 to 48 h window Morán-Navarro reports. The data do not reject 24 h for the big muscles (p 0.16 to 0.61). They are all jump height, so they test leg muscles only; 18 h for small muscles is the estimate alone.

### 3. One-sided library stretches hold 60 s, 30 s a side

Garber CE et al., ACSM position stand, *Med Sci Sports Exerc* 2011;43(7):1334-1359 *(abstract)*: "completing a series of flexibility exercises for each the major muscle-tendon groups (a total of 60 s per exercise) on ≥2 d·wk is recommended." Each of the 27 one-sided static stretches in the library now has a `holdSec` of 60, which the player splits into 30 s a side, as it always split a one-sided hold. The three foam rolls, the glute ball roll and fire hydrant circles keep their times: they are rolling and a moving drill, not stretches held, which the position stand's line does not cover. Two-sided moves are unchanged.

What reaches the screen: presets that list library moves unchanged (Athletics: Post-training static, Dance mobility) take longer; After workout still fills 8 to 10 minutes (its loop stops at 480 s and never passes 600 s), now with fewer, longer stretches; routines that set their own holds are unchanged. A custom routine already in the log keeps the hold its `stretch_routine_define` line wrote: a one-sided move at `hold_sec` 30 still plays 15 s a side. Only a routine defined from now on copies the new 60.

### 4. GZCLP judges a T1 or T2 stage by its total reps

`Progression.progress` passes a stage when the reps of its sets add up to its base volume, sets × reps: 15 at 5x3+, 12 at 6x2+, 10 at 10x1+, 30 at 3x10, 24 at 3x8, 18 at 3x6. A set not logged counts 0, and sets past the stage's count are not read. Before, every set had to reach its target.

Lefever C, "GZCL Applications & Adaptations", 5 Feb 2016, <https://swoleateveryheight.blogspot.com/2016/02/gzcl-applications-adaptations.html> *(full text)*. Its rule, word for word:

- T1: "Start with three reps for five sets, last set AMRAP (3x5+) adding weight workout to workout and when base volume of 15 is missed (because the lifter did not think they could do 1-2 more, not because of actual failure) then the lifter would use that same weight they missed at and continue progression by dropping to 2 reps per set, for 6 sets, last set AMRAP (2x6+)." "When failure to reach base volume of 10 occurs rest for 2-3 days and test for a 5RM."
- T2: "Progress ten reps for three sets (10x3) adding weight workout to workout until the failure to reach base volume of 30 reps. When failure to reach base volume of 30 reps occurs drop to eight reps for three sets (8x3) and continue to add weight, this too will eventually end with failure to reach base volume of 24. Once 8x3 ceases to improve drop to six reps for three sets (6x3). Once failure to reach base volume of 18 restart the process".
- Cheat sheet: "Progress from base volume 15 to 10. Only dropping bases when weight can no longer be added to the current one."

Two sentences read the other way and were weighed: the post's general section says "+" sets have "the goal that the minimum number of reps achieved matches preceding sets", and "Of course the number of reps per set dictates success in the total volume goal approach." Neither is in the GZCLP rules, which name base volume each time, so the total decides. T1 3, 3, 3, 2, 4 (15 reps, one set short) now adds weight at 5x3+; it dropped to 6x2+.

**A set not logged fails no stage (Eric 2026-12-16).** In the phone playtest Eric ended a workout after one single of bench press's 10x1+ and was asked for a new 5RM, read off that single. Now a T1 or T2 stage drops or resets only when every one of its sets is logged; with a set left unlogged, `Progression.progress` passes the stage when the logged reps reach base volume and otherwise leaves the lift as it was, its weight and stage kept. A set logged at 0 reps is a set logged. When a 5RM is asked for, the sheet offers the Epley 5-rep load (`docs/formulas.md` 1) of the latest workout with a set of 5 or more reps, else the last 5RM, never a set of fewer than 5 reps. The workout still counts toward the rotation: the next workout is the next day, as before. The Kotlin app judges a stage the same way with sets missing and offers the T1's weight in the 5RM sheet (`Progression.kt`, `MainActivity.kt` line 471); ADR 81 leaves that to Kotlin. `proofs/RepsilonProofs/Program/Model.lean` (`logged`) and `an_unlogged_set_fails_no_stage` in `Theorems.lean` prove the rule.

The log keeps every decision: each one is a `progression` line, and the fold applies the line as written (`AppState._progress`) without judging the sets again. So every line ever written folds to the same history; only decisions made from now on differ. T3 (the last set reaching 25) and the cycle waves (`Cycle.advance`) are unchanged.

## Parity and the oracle

- `oracle/parity.md` rows `home.muscles-sets`, `home.muscles-recovery`, `history.week-volume`, `exercises.span-map`, `stretch.one-sided-hold` and `workout.gzclp-stage` read "changed (Eric 2026-12-14)".
- Replayed cases changed on purpose (ADR 59), pinned from Dart: `progression_changed.json` holds the 472 of Kotlin's 1,239 `progress` cases whose outcome the total-reps rule or the unlogged-set rule changes (88 before the unlogged-set rule); `stretch_player_changed.json` 33 of 260 cases, `stretch_routines_changed.json` all 35 and `stretch_edits_changed.json` 42 of 220, each a case whose routine holds a one-sided library stretch (the first two keep ADR 59's Desk reset cases).
- `history.json`: every one of its 30 cases holds a week of sets by group, which every case changes. Rather than pin all 30 from Dart, which would stop checking the rest of History against Kotlin, `replay` takes a `view`, and the History replay compares everything but `weeks` with Kotlin. `flutter/test/history/half_sets_test.dart` checks the weeks.
- `flutter/test/engine/catalog_test.dart` lets a move's hold differ from Kotlin's only when it is a one-sided static stretch at 60 s.
- **Command scripts.** 37 of the 200 scripts in `oracle/scripts` now write lines Kotlin did not (24 before the unlogged-set rule). `oracle/scripts/changed/NNNN.json` keeps each one's Dart lines and query results in place of Kotlin's, and names its rules; the Kotlin scripts stay as Kotlin wrote them. `flutter/test/log/commands_scripts_test.dart` checks that every changed line is explained by a named rule (a `progression` line where Kotlin dropped a stage or reset and the session's reps reach base volume with a set short, or one that follows such a line for the same exercise; a `stretch_routine_define` line whose only difference is a one-sided move's hold, now its library 60 s), that every named rule explains a line, and that query results change only with a progression change. Every other script still writes Kotlin's bytes.
  - `gzclp_total_reps` (8): 0012, 0026, 0074, 0080, 0135, 0150, 0161, 0176.
  - `one_sided_hold` (18): 0007, 0015, 0017, 0023, 0062, 0064, 0080, 0084, 0085, 0086, 0092, 0126, 0136, 0150, 0158, 0168, 0169, 0198.
  - `unlogged_not_failed` (17): 0014, 0022, 0026, 0042, 0046, 0047, 0074, 0115, 0136, 0141, 0150, 0151, 0155, 0160, 0162, 0187, 0200. Here Dart writes no line where Kotlin wrote one, so a changed script lists the Kotlin line numbers it drops under `dropped`, and later lines keep their Kotlin numbers with their `seq` counted down. A dropped line must be a `progression` that drops a stage or resets with fewer of the stage's sets logged before it (a `set_clear` undoes one) and the logged reps under base volume, or one for an exercise already changed. A step's written count (`n`) may differ only under a progression rule.
  - 0080 and 0150 change under both. Each set was found by reverting the other rule: with both reverted, all 200 scripts write Kotlin's bytes.
- The fold tests and the log digest show no difference.

## Numbers from no paper

- The 3 for a set to failure is Refalo's ratio right after the session, carried over the whole decay.
- The time constants, 24 h (big muscles) and 18 h (small), are the app's estimate (above).
- The split into big and small muscles, the 8-set level at which a muscle reads 0% recovered, and the 90% at which it reads back have no source.
- Treating an AMRAP with no RPE, or a missed set, as a set to failure is the strength model's existing reading (`rirForSet`), not a measurement.
- Leaving the rolls and circles at their times is this ADR's reading of the position stand.

## Consequences

- Recovery reads lighter within about two days of an ordinary session, and slower after sets to failure; Train at home offers a muscle back sooner.
- A short set made up on the AMRAP no longer stalls a lifter, so a T1 stage lasts longer.
- The Kotlin app still counts whole sets for secondary muscles, still splits a one-sided library stretch into 12 to 20 s a side, and still needs every set to reach its target.

## Code paths

- `flutter/lib/log/muscles.dart` (`Muscles.credit`, `levels`, `full`, `muscleWork`), `flutter/lib/home/muscles_card.dart` (`setsShade`), `flutter/lib/exercises/exercises_screen.dart`, `flutter/lib/exercises/lift_screen.dart`, `flutter/lib/exercises/library.dart` (`targetSay`), `flutter/lib/ui/muscle_map.dart` (`musclesWorked`), `flutter/lib/ui/format.dart` (`half`, `halfSets`)
- `flutter/lib/history/history_math.dart` (`weeklyMuscleGroupSets`, `volumeBars`, `MuscleGroup.ofMuscle`), `flutter/lib/history/week_view.dart`
- `flutter/lib/log/recovery.dart` (`failureFactor`, `toFailure`, `setsWeighed`, `bigHours`, `smallHours`), `tools/recovery-fit.py`
- `flutter/lib/stretch/stretch_moves.dart`
- `flutter/lib/engine/program.dart` (`Progression.progress`)
- `flutter/lib/settings/science.dart`: the Science page rows for sections 4, 5, 6, 11 and 13 (ADR 61) state the new rules, and Refalo 2023 has its own row
- `oracle/cases/*_changed.json`, `oracle/scripts/changed/`, `flutter/test/log/commands_scripts_test.dart`, `flutter/test/engine/cases.dart` (`replay`'s `view`)
