# Formulas and their sources

Every formula the app uses to turn logged numbers into advice, checked against published research. This file changes no code. Where a formula looks wrong, it gives the corrected formula and what would change on screen, so each change can be decided on its own.

Line references are to commit `4beec58` of `kotlintodart`. Dart paths are under `flutter/lib/`, Kotlin paths under `app/src/main/java/dev/gzclp/tracker/`. The Kotlin app is the oracle: a change to any formula here must land in both, except where a section says it has no Kotlin counterpart.

## Verdicts

- **matches**: the source supports the formula as coded.
- **simplification**: the formula simplifies the source in a way that is fine; the section says how.
- **mismatch**: the source points somewhere else; the section gives the corrected formula and its effect.
- **no source**: nothing found supports the number. Most of these are tuning constants, and they are labeled as such rather than stretched to fit a paper.

A quote marked *(abstract)* was read from the PubMed abstract only; *(full text)* means the article itself was read. A source that could not be opened is not cited.

## Summary

| # | Formula | Verdict | Proposed change |
|---|---|---|---|
| 1 | Estimated 1RM (Epley) | simplification | None (a 10-rep cap is weighed and not proposed) |
| 2 | Reps in reserve and the strength model's suggestions | simplification; constants have no source | None proposed |
| 3 | Strength standings (percentiles) | matches its data source | None |
| 4 | Muscles card, Sets view | mismatch: secondary muscles count as whole sets | Count a secondary muscle's set as 0.5 |
| 5 | History week view, sets by group | simplification | Optional: count by muscle |
| 6 | Recovery view | mismatch: ignores training to failure; slower than the studies | Count failure sets heavier; shorter time constants (calibrations) |
| 7 | Untrained view | no source | None proposed |
| 8 | Cardio calories (MET) | matches | None |
| 9 | Daily water goal | simplification; parts have no source | None proposed |
| 10 | Water pace and reminders | no source | None proposed |
| 11 | Stretch hold times | mismatch for library stretches after training | holdSec 60 for library moves (30 s a side when one-sided) |
| 12 | Rest timers | matches | None |
| 13 | GZCLP progression | matches its program source; one reading is open | None |
| 14 | Preset cycle and hold waves | no source | None proposed |
| 15 | Warm-up sets | no source | None proposed |
| 16 | Bodyweight load factors | no source read | Find a readable source first |
| 17 | Food calorie ranges | partly sourced, not checked item by item | None proposed |
| 18 | Body weight seven-day average | no source | None proposed |
| 19 | Starting weight from past sets | simplification (the inverse of section 1) | None |
| 20 | Calendar day intensity | no source | None proposed |
| 21 | Plain arithmetic | not judged | None |

## 1. Estimated one-rep max (Epley)

**Code.** `log/stats.dart:10` (Kotlin `log/Stats.kt:14`):

```
e1RM = load                                   when reps == 1
e1RM = round(load × (1 + min(reps, 12) / 30)) when reps > 1
```

`e1rmMaxReps = 12` (`engine/strength.dart:3`, Kotlin `engine/Strength.kt:4`). A set of more than 12 reps is counted as 12. The same formula feeds the lift charts, personal records, the standing's "Estimated 1RM", the desktop dashboard (`desktop/metrics.dart:106`, same cap) and friends' lifts (`account/lifts.dart`).

**Sources.**

- Nuzzo JL, Pinto MD, Nosaka K, Steele J. Maximal Number of Repetitions at Percentages of the One Repetition Maximum: A Meta-Regression and Moderator Analysis of Sex, Age, Training Status, and Exercise. *Sports Med* 2024;54(2):303-321. <https://pmc.ncbi.nlm.nih.gov/articles/PMC10933212/> *(full text; its tables are images, so only numbers stated in the text are used)*. 952 tests to failure from 269 studies. "estimates at 90% and 70% 1RM are ~ 5 and ~ 15 repetitions, respectively"; for the bench press, "~ 4, ~ 9, and ~ 14 repetitions" at 90, 80 and 70%. At 80% 1RM "the estimate for the SD about the point estimate is 2.51 repetitions".
- Reynolds JM, Gordon TJ, Robergs RA. Prediction of one repetition maximum strength from multiple repetition maximum testing and anthropometry. *J Strength Cond Res* 2006;20(3):584-592. <https://pubmed.ncbi.nlm.nih.gov/16937972/> *(abstract)*: "Regression analyses of mean data revealed a nonlinear decrease in load with increasing repetition number", "the 5RM data produced the greatest prediction accuracy", and "no more than 10 repetitions should be used in linear equations to estimate 1RM".

**Check.** Epley's own prediction of reps at a given %1RM is `reps = 30 × (1/p - 1)`: 3.3 at 90%, 7.5 at 80%, 12.9 at 70%. Nuzzo's averages are higher (5, about 9, 14 to 15), so for a set to failure Epley puts the 1RM about 2 to 5% above the meta-regression's mean: 5 reps at 90% gives +5%, 8.8 reps at 80% on the bench gives +3.5%, 4 reps at 90% on the bench gives +2%. That is well inside the spread between people (SD of 2.5 reps at 80%).

**Verdict.** Simplification. Epley is a linear rule standing in for a curve that differs by lift and person; its error on the mean is a few percent. Reynolds says linear equations should not use sets of more than 10 reps; the app uses sets up to 12 and counts a longer set as 12, which clamps rather than drops it.

**Proposed change.** None. A cap of 10 was weighed: a set of 11 or 12 would read about 5% lower (135 lb × 12: 189 lb now, 180 lb), a 15-rep set at 70% would read about 7% under its 1RM instead of 2% under, and the strength model (section 2) would ignore the preset cycle's 3×12 week. The gain does not cover those costs.

## 2. Reps in reserve and the strength model's weight suggestions

**Code.** `engine/strength.dart` (Kotlin `engine/Strength.kt`) and `log/strength_state.dart` (Kotlin `log/StrengthState.kt`):

```
e1rm(load, reps, rir)  = load × (1 + (reps + rir) / 30)       reps ≤ 12, else ignored     strength.dart:5
suggestLoad(e1rm, reps, targetRir) = round5(e1rm / (1 + (reps + targetRir) / 30))    strength.dart:11
rir = 10 - RPE when RPE is logged; else 0 for an AMRAP or missed set; else 2           strength.dart:36
targetRir = 2 for T1 and T2; 3 for T3, cycle and custom                                strength.dart:19
estimate ← estimate + α × (observation - estimate), α = 0.4 up, 0.15 down             strength.dart:24
manual edit and the first program weight: observation at RIR 2, α = 0.6               strength_state.dart:82
suggestion = min(suggestLoad, round5(plan × margin)), shown only if ≥ plan + one step  strength_state.dart:26, 230
```

The margin is an EMA of each session's best e1RM over the e1RM the plan called for (`observeSets`, `strength_state.dart:107`).

**Sources.**

- Zourdos MC et al. Novel Resistance Training-Specific Rating of Perceived Exertion Scale Measuring Repetitions in Reserve. *J Strength Cond Res* 2016;30(1):267-275. <https://pubmed.ncbi.nlm.nih.gov/26049792/> *(abstract)*: "Subjects reported an RPE value that corresponded to an RIR value (RPE-10 = 0-RIR, RPE-9 = 1-RIR, and so forth)."
- Helms ER, Cronin J, Storey A, Zourdos MC. Application of the Repetitions in Reserve-Based Rating of Perceived Exertion Scale for Resistance Training. *Strength Cond J* 2016;38(4):42-49. <https://pmc.ncbi.nlm.nih.gov/articles/PMC4961270/> *(full text)*. On one load: "6 repetitions with 0 RIR, 5 repetitions with 1 RIR, 4 repetitions with 2 RIR" "would all be roughly equivalent in load", with the caveat "It should not be viewed as an absolute conversion tool". On accuracy: "the closer to failure a set was taken, the more accurate the estimation of repetitions remaining became". (One sentence in its introduction reads "10 RPE = 1 RIR"; the rest of the paper uses RPE 10 = RIR 0, as Zourdos does.)
- Zourdos MC et al. Proximity to Failure and Total Repetitions Performed in a Set Influences Accuracy of Intraset Repetitions in Reserve-Based Rating of Perceived Exertion. *J Strength Cond Res* 2021;35(Suppl 1):S158-S165. <https://pubmed.ncbi.nlm.nih.gov/30747900/> *(abstract)*: "being farther from failure and performing more repetitions in a set were associated with more inaccurate predictions".

**Verdict.**

- Treating `reps + RIR` as the reps a set could have reached, then applying Epley: **simplification**. It is the equivalence Helms describes, which Helms also says is approximate.
- `RIR = 10 - RPE`: **matches** Zourdos 2016.
- Assuming RIR 2 for a fixed set with no RPE, and RIR 0 for an AMRAP or a missed set: **no source**. The AMRAP and missed-set cases are reasonable (the set ended at failure); RIR 2 for every completed fixed set is a guess, and Zourdos 2021 shows guesses far from failure are the least accurate.
- Target RIR 2 or 3, the EMA rates 0.4, 0.15 and 0.6, and the margin cap: **no source**. They are tuning constants of the app's own model.

**Proposed change.** None. The constants could be tuned against logged data, but no paper gives values to copy.

## 3. Strength standings (percentiles)

**Code.** `engine/norms.dart:60` and `log/standing.dart` (Kotlin `engine/Norms.kt`, `log/Standing.kt`), fitted by `tools/strength-norms.py` (ADR 0006):

```
ln(lift kg) = m(body weight) + a(age) + c(age, body weight) + s(age) × z
percentile  = F(z), read from the fitted quantiles of z
```

The peers are lifters of the same sex at the lifter's seven-day average body weight (`log/standing.dart:22`) and age (24 to 34 with no birth year). The lifter's number is the higher of the heaviest single and the best Epley estimate over the last 90 days (`exercises/lift_math.dart:70`, `standingDays`, `log/standing.dart:7`; Kotlin `ui/Exercises.kt:651`). The rank shown is `floor(percentile × 100)`, kept within 1 to 99 (`log/standing.dart:17`). The data: each lifter's first raw, drug-tested full meet from 2015, 243,801 lifters (header of `engine/strength_norms.dart`). `tools/strength-norms.py:118-121` keeps rows with `Sex` M or F, `Event` SBD, `Equipment` Raw, a drug-tested flag or federation, and a placing (not DQ, DD, NS or G).

**Sources.**

- OpenPowerlifting data, <https://openpowerlifting.gitlab.io/opl-csv/> *(read)*: "All competition data available on this website are contributed to the Public Domain." `Tested` is "`Yes` if the lifter entered a drug-tested category"; `Age` and `BodyweightKg` are the lifter's on the meet day.
- van den Hoek DJ et al. Normative data for the squat, bench press and deadlift exercises in powerlifting: Data from 809,986 competition entries. *J Sci Med Sport* 2024;27(10):734-742. <https://pubmed.ncbi.nlm.nih.gov/39060209/> *(abstract)*: norms built from "powerlifters competing in un-equipped, drug-tested competitions", by "sex, United Nations age classifications, and competitive powerlifting weight class", that "serve as a point of reference for other trained population groups".

**Verdict.** Matches its data source, and the approach (raw, drug-tested meet results by sex, age and body weight) is the one van den Hoek et al. published. Two things to know when reading a percentile:

- The peers are competitive powerlifters on their first meet, not gym-goers in general. The footer already says so ("Compared with the first raw, drug-tested meet of ... lifters").
- The lifter's number is often an Epley estimate. From a set taken to failure it runs about 2 to 5% above a judged single (section 1), which for a lifter near the median can lift the rank by a few points; from a set that stopped short of failure it reads low instead.

The 90-day window and the seven-day body-weight average are display choices with no source. The body-weight ratio shown on the curve (`ratioText`) is lift ÷ body weight, the same relative measure van den Hoek reports.

**Proposed change.** None.

## 4. Weekly sets per muscle: Muscles card, Sets view

**Code.** `log/muscles.dart:488` (Kotlin `log/Muscles.kt:186`):

```
for each done set of exercise E, with n = the line's set count (1 for one set):
  every primary muscle of E:     sets += n,  load += n
  every secondary muscle of E:   sets += n,  load += 0.5 × n
```

The Sets view (`home/muscles_card.dart:37`) shades and lists each muscle by `sets`, and shades a muscle fully at `max(most sets of any muscle, 10 × days / 7)` (`log/muscles.dart:469-482`, Kotlin `log/Muscles.kt:158-171`). `load` is not shown anywhere (`log/digest.dart:301` only). Showing sets rather than load was deliberate: the comment at Kotlin `log/Muscles.kt:163` says "Sets, not load, so a shade agrees with the map's scale and the count a tap shows".

**Sources.**

- Schoenfeld BJ, Ogborn D, Krieger JW. Dose-response relationship between weekly resistance training volume and increases in muscle mass: A systematic review and meta-analysis. *J Sports Sci* 2017;35(11):1073-1082. <https://pubmed.ncbi.nlm.nih.gov/27433992/> *(abstract)*: "Outcomes for weekly sets as a three-level categorical variable (<5, 5-9 and 10+ per muscle) showed a trend for an effect of weekly sets (P = 0.074). The findings indicate a graded dose-response relationship".
- Currier BS et al. American College of Sports Medicine Position Stand. Resistance Training Prescription for Muscle Function, Hypertrophy, and Physical Performance in Healthy Adults: An Overview of Reviews. *Med Sci Sports Exerc* 2026;58(4):851-872. <https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/> *(full text)*: hypertrophy "was enhanced by ... higher volume (≥10 sets/muscle group/wk)".
- Pelland JC, Remmert JF, Robinson ZP, Hinson SR, Zourdos MC. The Resistance Training Dose Response: Meta-Regressions Exploring the Effects of Weekly Volume and Frequency on Muscle Hypertrophy and Strength Gains. *Sports Med* 2026;56(2):481-505. <https://pubmed.ncbi.nlm.nih.gov/41343037/> *(abstract)*: "weekly set volume/frequency for indirect sets was quantified as 1 for 'total,' 0.5 for 'fractional,' and 0 for 'direct.'" ... "The relative evidence for the 'fractional' quantification method was strongest". "Distinguishing between direct and indirect sets appears essential".

**Verdict.**

- Ten sets a week as the full shade: **matches** Schoenfeld 2017 and ACSM 2026.
- Counting a secondary muscle's set as a whole set: **mismatch** with Pelland, whose best-fitting model counts it as half. The code already computes the half-weighted number (`load`), but the view shows `sets`.

**Proposed change.** Shade, list and key the Sets view by the fractional count (`MuscleWork.load`), shown to the half set ("4.5 sets"), so the shade and the count still agree as the Kotlin comment wants. Effect: a week of three workouts of 3 × 5 bench now shows chest 9 sets, triceps 9, front and side delts 9, all at 90% shade; it would show chest 9, triceps 4.5, delts 4.5. Compound-heavy weeks stop looking as if every helper muscle got full volume. Kotlin and Dart both change.

## 5. Weekly sets by group: History week view

**Code.** `history/history_math.dart:236-277` (Kotlin `ui/AddExercise.kt:45-65`). Each done set counts once, for the group of the exercise's **first** primary muscle only; secondary muscles count nothing. Every group's target tick is 10 sets.

**Source.** Same as section 4 (ACSM 2026: ≥10 sets per muscle group per week).

**Verdict.** Simplification. Ten sets matches, but the counting is coarse:

- A group target of 10 lumps several muscles. Ten sets of squats fills Legs while the hamstrings, calves and adductors may have had none.
- Only the first primary muscle counts. A deadlift (primary: lower back, hamstrings, glutes) is counted under **Pull**, because lower back maps to Pull; a close-grip bench counts as Arms and adds nothing to Chest.

**Proposed change.** Optional: build the week view from the same fractional per-muscle counts as section 4, summed per group, so a deadlift adds to Legs and Pull. Kotlin and Dart both change.

## 6. Recovery view

**Code.** `log/recovery.dart` (Dart only; the Kotlin app has no recovery view, so there is no oracle to diverge from):

```
hit load = n for a primary muscle, 0.5 × n for a secondary one             recovery.dart:55
fatigue(m, now) = Σ load × exp(-hours since the set / τ(m))                recovery.dart:71
τ = 48 h for chest, lats and upper back, lower back, glutes, quads, hamstrings; 36 h for the rest   recovery.dart:20-33
recovered = 1 - min(fatigue / 8, 1)                                        recovery.dart:15, 83
back in = τ × ln(fatigue / 0.8) hours, until 90% recovered                 recovery.dart:18, 88
```

Computed from those lines (big muscle, τ = 48 h):

| Sets in one session | Right after | 48 h | 72 h | "Back in" |
|---|---|---|---|---|
| 4 | 50% | 82% | 89% | 78 h |
| 8 | 0% | 63% | 78% | 111 h |
| 12 | 0% | 45% | 67% | 130 h |

For a small muscle (τ = 36 h), 8 sets reads back at 83 h.

**Sources.**

- Morán-Navarro R et al. Time course of recovery following resistance training leading or not to failure. *Eur J Appl Physiol* 2017;117(12):2387-2399. <https://pubmed.ncbi.nlm.nih.gov/28965198/> *(abstract)*. Trained men did bench press and squat as 3 × 5, 6 × 5 (not to failure) or 3 × 10 (to failure), measured from -12 h to +72 h: "recovery from the 3 × 5(10) and 6 × 5(10) protocols was significantly faster between 24 and 48 h post-exercise compared to 3 × 10(10)", and "training to failure slows down recovery up to 24-48 h post-exercise".
- MacDougall JD et al. The time course for elevated muscle protein synthesis following heavy resistance exercise. *Can J Appl Physiol* 1995;20(4):480-486. <https://pubmed.ncbi.nlm.nih.gov/8563679/> *(abstract)*: after 12 sets of elbow flexion, protein synthesis "is more than double at 24 hrs, and thereafter declines rapidly so that at 36 hrs it has almost returned to baseline".
- The 0.5 weight for secondary muscles: Pelland 2026, section 4.

**Verdict.** Mismatch, on two points Morán-Navarro measured:

- **Failure is ignored.** The model counts sets only. Morán-Navarro found 3 × 10 to failure recovered more slowly than 6 × 5 not to failure, at the same volume. The model says the opposite: 6 sets read back in about 97 h and 3 sets in about 64 h, whether or not they went to failure.
- **The timescale looks long.** The abstract places the differences between protocols at 24 to 48 h after exercise, which suggests recovery on that scale; it does not say when each protocol was fully recovered. The model puts "back" for those same sessions at 64 and 97 h, and 8 sets at 111 h. (MacDougall measured protein synthesis, not performance, so it is context, not a target.)

The half-weight for secondary muscles follows Pelland's set counting, which is about growth, not fatigue, so it is a reasonable borrowing rather than a match. The 8-set "spent" level, the 90% "back" line and the time constants have no source.

**Proposed change.** Two changes, both with numbers that are calibrations chosen to land in the study's 24 to 48 h window, not values from a paper:

1. Count a set taken to failure heavier. `rirForSet` (section 2) already marks some of those sets: an AMRAP, a missed set, or one logged at RPE 10. A clean 3 × 10 to failure logged with no RPE reads as RIR 2, so this catches only some failure sets. The factor must be more than 2 to reproduce the study's order: at exactly 2, three failure sets tie with six sets short of failure, while the study found failure slower. The factor is Eric's call.
2. Shorten the time constants to 24 h for big muscles and 18 h for small ones, so 6 sets not to failure read back at about 48 h:

| Big muscle, τ = 24 h | Back in now | Back in after |
|---|---|---|
| 3 sets, not to failure | 64 h | 32 h |
| 6 sets, not to failure | 97 h | 49 h |
| 8 sets, not to failure | 111 h | 56 h |

Effect: the Recovery view lightens within about two days of an ordinary session instead of three to five. Dart only.

## 7. Untrained view

**Code.** `home/muscles_card.dart:13, 90` (Dart only): `shade = days since the muscle was last trained / 14`, full at 14 days or more.

**Source.** Mujika I, Padilla S. Detraining: loss of training-induced physiological and performance adaptations. Part I: short term insufficient training stimulus. *Sports Med* 2000;30(2):79-87. <https://pubmed.ncbi.nlm.nih.gov/10966148/> *(abstract)*: short-term detraining is "less than 4 weeks of insufficient training stimulus"; over it, "Training-induced changes in fibre cross-sectional area are reversed, but strength performance declines are limited."

**Verdict.** No source. Fourteen days is a habit nudge, not a physiological line. The review cuts both ways: strength declines are limited inside 4 weeks, but fibre size gains already reverse.

**Proposed change.** None. The review gives no number to use; any choice here (14, 21, 28 days) is a design decision.

## 8. Cardio calories

**Code.** `engine/mets.dart:116, 131` (Kotlin `engine/Mets.kt:55, 65`):

```
kcal = MET × body weight (kg) × hours
MET  = the Compendium row for the activity; for running, walking and cycling
       with a distance, the fastest row whose speed is at or below the session's mph
```

**Sources.**

- Herrmann SD et al. 2024 Adult Compendium of Physical Activities: A third update of the energy costs of human activities. *J Sport Health Sci* 2024;13(1):6-12. <https://doi.org/10.1016/j.jshs.2023.10.010>, <https://pmc.ncbi.nlm.nih.gov/articles/PMC10818145/> *(full text)*: METs are "relative to a standardized RMR of 3.5 mL/kg/min or approximately 1.0 kcal/kg/h". Caveat: "the Compendium can serve as a starting point for prescribing individual activities but does not reflect precise individual EE values."
- The Compendium tables, <https://pacompendium.com/> *(read: running, walking, bicycling, conditioning exercise, sports, water activities, winter activities and dancing pages)*. Unit conversions, <https://pacompendium.com/unite-conversions/>: "1 MET = 1 kcal/kg/hr".

**Check.** All 85 distinct Compendium codes in `mets.dart` (code, MET and speed threshold) were compared with the Compendium pages: every one matches. Examples: 12050 "Running, 6-6.3 mph (10 min/mile)" 9.3; 17200 "Walking, 3.5 to 3.9 mph, level, brisk" 4.8; 01030 "Bicycling, 12-13.9 mph, leisure, moderate effort" 8.0. The Compendium's speed bands have gaps (running 4.2 then 4.3, 5.8 then 6.0, 6.3 then 6.7 mph); the "at or below" rule carries the lower row across each gap. The slowest running row, 12026 (3.3 MET), is described as "Jogging 2.6 to 3.7 mph" and the app also uses it below 2.6 mph. Wheelchair, roller hockey and pickleball have no Adult Compendium row, as `mets.dart` says. (There is a separate 2024 Wheelchair Compendium, <https://pacompendium.com/adult-wheelchair-users-compendium>, whose values use a different baseline.)

**Verdict.** Matches. The kcal are gross (they include the resting 1 MET), which is how the Compendium defines them. The Compendium's corrected METs (<https://pacompendium.com/corrected-mets/>) would adjust for a lifter whose resting rate is not 3.5 ml/kg/min; the site recommends them for individual estimates but they need height and age, so the plain MET is a fair simplification.

**Proposed change.** None.

## 9. Daily water goal

**Code.** `log/water.dart:22` (Kotlin `log/Water.kt:35`, whose comment cites EFSA 2010 and ACSM 2007):

```
goal = round to 100 ml( 30 ml × body weight (kg)  [2,500 ml with no weigh-in]
                        + min(0.5 L × hours lifted + 1 L × hours of cardio, 2 L) ),
       kept within 500 to 8,000 ml
```

The goal counts only what is logged as drunk.

**Sources.**

- Armstrong LE, Johnson EC. Water Intake, Water Balance, and the Elusive Daily Water Requirement. *Nutrients* 2018;10(12):1928. <https://pmc.ncbi.nlm.nih.gov/articles/PMC6315424/> *(full text)*. Its Table 1 compares the two official adequate intakes: adult men 2,500 ml/day (EFSA 2010) and 3,700 ml/day (US National Academy of Medicine 2004); adult women 2,000 and 2,700. The note: "values refer to total water intake (TWI = plain water + beverages + food moisture)". (EFSA's own page and the National Academies' page both refused automated reads, so the figures are taken from this table.)
- Barnes KA et al. Normative data for sweating rate, sweat sodium concentration, and sweat sodium loss in athletes: An update and analysis by sport. *J Sports Sci* 2019;37(20):2356-2366. <https://pubmed.ncbi.nlm.nih.gov/31230518/> *(abstract)*: whole-body sweating rates of "American football (1.51 ± 0.70 L/h), then endurance (1.28 ± 0.57 L/h), followed by basketball (0.95 ± 0.42 L/h), soccer (0.94 ± 0.38 L/h) and baseball (0.83 ± 0.34 L/h)".
- ACSM. Exercise and fluid replacement (Sawka MN et al.). *Med Sci Sports Exerc* 2007;39(2):377-390. <https://pubmed.ncbi.nlm.nih.gov/17277604/> *(abstract)*: "Because there is considerable variability in sweating rates and sweat electrolyte content between individuals, customized fluid replacement programs are recommended. Individual sweat rates can be estimated by measuring body weight before and after exercise."

**Check.** 30 ml/kg gives 1.8 L at 130 lb, 2.4 L at 180 lb, 3.0 L at 220 lb. The adequate intakes count food moisture too, while the app's goal counts only drinks, and no source read here gives the food share. So the comparison is approximate: 2.4 L of drinks at 180 lb is close to EFSA's 2.5 L total for men and well below the US 3.7 L total.

**Verdict.**

- The base: **simplification**. It lands between the two official intakes for typical weights. The 30 ml/kg rule itself has no source found; neither intake is set per kilogram.
- 1 L per hour of cardio: **matches** Barnes's sweat rates (0.8 to 1.5 L/h) for vigorous sport and endurance work, with ACSM's caveat that people differ. The app adds it for every cardio activity, walking, yoga, golf and stretching included; for those, **no source** (Barnes measured team-sport and endurance athletes).
- 0.5 L per hour of lifting and the 2 L cap: **no source**. Barnes measured no lifting. The Kotlin comment cites ACSM 2007 for both activity rates; its abstract gives no rates, so that basis was not confirmed.

**Proposed change.** None. A goal that could be personalized from before-and-after weigh-ins would follow ACSM's advice, but that is a feature, not a fix.

## 10. Water pace and reminders

**Code.** `log/water.dart:77-125` (Kotlin `log/Water.kt:104` on): expected intake rises linearly from the wake time to the goal over 14 hours; a reminder fires when the shortfall reaches 500 ml, at most every 90 minutes.

**Verdict.** No source. These are reminder settings, not physiology. No change proposed.

## 11. Stretch hold times

**Code.** Each move has a `holdSec` (`stretch/stretch_moves.dart`, Kotlin `stretch/StretchMove.kt`). A one-sided move **splits** its `holdSec` between the two sides (`stretch/stretch_move.dart:64`, Kotlin `StretchMove.kt:27`): a 30 s one-sided stretch is held 15 s a side. In the 52-move library, 32 moves are one-sided and are held 12 to 20 s a side (20 of them 15 s); the 20 two-sided moves are held 25 to 45 s. Routines set their own times (`stretch/stretch_routine.dart`), from 20 s holds in a warm-up to 2 minutes a side, and After workout fills 8 to 10 minutes (`stretch_routine.dart:541`).

**Sources.**

- Garber CE et al. American College of Sports Medicine position stand. Quantity and quality of exercise for developing and maintaining cardiorespiratory, musculoskeletal, and neuromotor fitness in apparently healthy adults. *Med Sci Sports Exerc* 2011;43(7):1334-1359. <https://pubmed.ncbi.nlm.nih.gov/21694556/> *(abstract; the full text is paywalled)*: "completing a series of flexibility exercises for each the major muscle-tendon groups (a total of 60 s per exercise) on ≥2 d·wk is recommended."
- Behm DG, Blazevich AJ, Kay AD, McHugh M. Acute effects of muscle stretching on physical performance, range of motion, and injury incidence in healthy active individuals: a systematic review. *Appl Physiol Nutr Metab* 2016;41(1):1-11. <https://pubmed.ncbi.nlm.nih.gov/26642915/> *(abstract)*: "A dose-response relationship illustrated greater performance deficits with ≥60 s (-4.6%) than with <60 s (-1.1%) SS per muscle group."

**Check of where default holds reach the screen.** The library's own `holdSec` is used by After workout, which adds moves until the total reaches 480 s (8 minutes, at most 600 s), and by presets that list library moves unchanged, such as Athletics: Post-training static and Dance mobility. Athletics static describes itself as "20–30s holds", yet its one-sided moves run 15 s a side. Some presets list a move twice (Athletics static repeats the cross-body shoulder, lizard lunge and ankle stretches; Dance repeats butterfly, forward fold and pigeon), which doubles those muscles' total. The before-training presets (Athletics: Pre-training dynamic, Morning flow, Limber 11, Simple 6) are mostly dynamic. Their static holds are 60 s one-sided moves (the piriformis stretch in Limber 11; the shoulder, pec and lat stretches in Simple 6), so 30 s a side.

**Verdict.**

- Before training: **matches** Behm. The warm-up presets keep static stretching under 60 s a muscle and lean on dynamic moves.
- One-sided library stretches after training or for flexibility: **mismatch**. ACSM's abstract asks for "a total of 60 s per exercise"; a one-sided library stretch gives each side 12 to 20 s. The abstract does not say whether a one-sided stretch means 60 s a side, and the full text was not readable, so 60 s a side is the reading used here. Two-sided moves at 25 to 45 s are short of 60 s too, but by less.

**Proposed change.** Give each one-sided library move a `holdSec` of 60, so each side gets 30 s, and each two-sided move 60 s. The split per side stays, so routines that set their own times ("two minutes a side") are unchanged. Effect: presets that list library moves take about twice as long. After workout fills a fixed 8 to 10 minutes, so it would hold each stretch twice as long but include about half as many stretches.

## 12. Rest timers

**Code.** `engine/program.dart:23-27` (Kotlin `engine/Program.kt:21`): T1 180 s, T2 120 s, T3 60 s, cycle 90 s, custom 120 s. For custom waves, `engine/cycle.dart:57` (Kotlin `engine/Cycle.kt:35`): 180 s up to 5 reps, 120 s up to 10, else 90 s.

**Sources.**

- ACSM. Progression models in resistance training for healthy adults. *Med Sci Sports Exerc* 2009;41(3):687-708. <https://pubmed.ncbi.nlm.nih.gov/19204579/> *(abstract)*: heavy loading (1-6 RM) "using 3- to 5-min rest periods"; for hypertrophy "the 6-12 RM zone using 1- to 2-min rest periods"; for endurance "high repetitions (>15) using short rest periods (<90 s)".
- Currier BS et al., ACSM 2026 (section 4) *(full text)*, which "updates the American College of Sports Medicine 2009 Position Stand": "Strength was not affected by RT performed with ... short (<1 min) versus long (>1 min) between-set rest intervals".
- Schoenfeld BJ et al. Longer Interset Rest Periods Enhance Muscle Strength and Hypertrophy in Resistance-Trained Men. *J Strength Cond Res* 2016;30(7):1805-1812. <https://pubmed.ncbi.nlm.nih.gov/26605807/> *(abstract)*: "longer rest periods promote greater increases in muscle strength and hypertrophy" (3 min against 1 min).

**Verdict.** Matches ACSM 2009 band for band: T1's sets of 1 to 3 get 3 min, T2's 6 to 10 reps get 2 min, T3's 15 or more get 1 min. ACSM 2026 finds rest length matters little; Schoenfeld 2016 favors 3 min for trained lifters, which argues for longer, not shorter, rests if anything changes.

**Proposed change.** None.

## 13. GZCLP progression

**Code.** `engine/program.dart` (Kotlin `engine/Program.kt`):

- T1 stages 5×3+, 6×2+, 10×1+ (`program.dart:74`); on failing 10×1+, test a 5RM and restart at `round5(0.85 × 5RM)` (`program.dart:169`).
- T2 stages 3×10, 3×8, 3×6; after 3×6 fails, restart 3×10 at the last 3×10 start weight + 15 lb (upper) or + 20 lb (lower) (`program.dart:17, 211`).
- T3 3×15+; add 5 lb once the last set reaches 25 reps (`program.dart:84-86`).
- Weight added after a successful session: 5 lb upper, 10 lb lower (`program.dart:16`).
- Setup from a 5RM: T1 at 85%, T2 at 65% (`program.dart:169-170`).

**Sources.**

- Lefever C. GZCL Applications & Adaptations (the GZCLP post), 5 Feb 2016. <https://swoleateveryheight.blogspot.com/2016/02/gzcl-applications-adaptations.html> *(full text; the post writes weight × reps × sets)*. T1: "Start with three reps for five sets, last set AMRAP (3x5+)", then "2 reps per set, for 6 sets", then "one rep per set for 10 sets"; "When failure to reach base volume of 10 occurs rest for 2-3 days and test for a 5RM." "Use 85% of this new 5RM to start the next cycle". T2: 10 × 3, then 8 × 3, then 6 × 3, "each cycle resetting at 10x3, but at a slightly heavier weight than previously used- no more than 20/9. (LB/KG)". T3: "Once the weight can be lifted for 25 reps on that last set an in increase in weight should occur." Increments: "no more than 5/2.5 to 10/4.5 (LB/KG) be added workout to workout for novices and early intermediates". Start: "Take the last weight from previous LP program (or start new with GZCLP!)".
- ACSM 2009 (section 12) *(abstract)*: "it is recommended that 2-10% increase in load be applied when the individual can perform the current workload for one to two repetitions over the desired number."

**One reading is open.** The post defines each stage's failure by "base volume", the total reps of its sets: "adding weight workout to workout and when base volume of 15 is missed", "until the failure to reach base volume of 30 reps". The app instead needs every set to reach its target (`program.dart:195-197`). For T1 3,3,3,2,4 (15 reps, one set short) the app drops to 6×2+, while a plain total of 15 would count as reaching base volume. The post never addresses a short set made up on the AMRAP, and its general T1 section says "+" means "the minimum number of reps achieved matches preceding sets", which supports the app's reading. Left as it is.

**Verdict.** Matches the program as written, with three simplifications that stay inside it: the T2 reset bump (15 or 20 lb, within "no more than 20"), the T3 bump (5 lb; the post gives no amount), and the 5 or 10 lb increments (the post's range, split by upper and lower body). The 65% T2 start is the post's "base T2 intensity" from its general T2 section; the post starts GZCLP itself from the last program's weights or the bar. GZCLP is a coach's program, not a tested protocol; its 5 to 10 lb steps are 2 to 7% on typical loads (5 lb on 135, 10 lb on 225), inside ACSM's 2 to 10%.

**Proposed change.** None.

## 14. Preset cycle

**Code.** `engine/cycle.dart:100, 109` (Kotlin `engine/Cycle.kt:55`): three weeks of 3×12, 3×10, 3×8; week 1 at `round5(0.65 × 5RM)`; each week adds the lift's step; the base goes up by the cycle bump (5 lb) when the last week's sets all reach 8 reps. A held move (plank, dead hang) gets the hold wave instead, 3 sets of 30, 40 and 50 s (`engine/cycle.dart:29`, used at `log/commands.dart:1116`).

**Verdict.** No source. It sits inside ACSM 2009's hypertrophy zone (6-12 RM) and its 2 to 10% load steps (section 12, 13), but no paper prescribes these numbers. No change proposed.

## 15. Warm-up sets

**Code.** `engine/warmup.dart:5` (Kotlin `engine/Warmup.kt:5`): before a T1 set, 5 reps at 40%, 5 at 60%, 3 at 80% of the work weight, each at least the bar and below the work weight.

**Verdict.** No source. None was found that gives warm-up percentages; the scheme is a common coaching pattern. No change proposed.

## 16. Bodyweight load factors

**Code.** `log/load.dart:11` (Kotlin `log/Load.kt:19`): the share of body weight a bodyweight move counts as load, for its estimated 1RM and the strength model. Examples: pull-up 1.0, dip 0.95, push-up 0.65, knee push-up 0.49, incline push-up 0.48, inverted row 0.5, pistol squat 0.8, bodyweight squat 0.88.

**Sources looked for.** Ebben WP et al. Kinetic analysis of several variations of push-ups. *J Strength Cond Res* 2011;25(10):2891-2894 (<https://pubmed.ncbi.nlm.nih.gov/21873902/>), and Suprak DN et al. The effect of position on the percentage of body mass supported during traditional and modified push-up variants. *J Strength Cond Res* 2011;25(2):497-503 (<https://pubmed.ncbi.nlm.nih.gov/20179649/>). Both measured push-up variants as a share of body mass with a force plate, but their abstracts give no numbers and the full texts are paywalled.

**Verdict.** No source read. The push-up factors are the kind of number these papers measure, so the next step is to read their tables (and find comparable measurements for rows, dips and squats) before judging any factor.

**Proposed change.** None until a source is read.

## 17. Food calorie ranges

**Code.** `food/nutrition.dart:31-48` (Kotlin `food/Nutrition.kt`) and `app/src/main/assets/food/calories.json`: each of the 836 food labels has a per-serving range; a label missing from the table gets 400 to 650 kcal.

**Source.** ADR 0012 records the origin: plain foods from USDA FoodData Central SR Legacy (2018-04), drinks with no calories at 0 to 10 kcal, plain vegetables 5 to 60, a handful of nuts or legumes at about 160 to 200, and dish buckets reused from the earlier table.

**Verdict.** Partly sourced. The plain foods follow USDA by the ADR's account, but were not rechecked item by item here. The dish buckets (for example "Pizza" 500 to 800) and the 400 to 650 default have no source; a photo shows no portion size, so a range is the honest output. No change proposed.

## 18. Body weight seven-day average

**Code.** `log/body_weight.dart:72` (Kotlin `log/BodyWeight.kt:20`): each day's value is the mean of the weigh-ins on that day and the six before it. It sets the peer body weight for standings (section 3) and the weight trend.

**Verdict.** No source. A trailing mean to smooth day-to-day water swings is a display choice. No change proposed.

## 19. Starting weight from past sets

**Code.** `log/commands.dart:1174-1195` (Kotlin `log/Commands.kt:511`), used by the weight sheet when an exercise has no planned weight (`workout/flow.dart:240`): the best Epley e1RM of the most recent workout with that exercise, turned back into a load for the scheme's reps with `epleyLoad` (`log/stats.dart:19`, Kotlin `log/Stats.kt:26`), `e1RM / (1 + reps / 30)`, then rounded to the plates.

**Source.** Section 1.

**Verdict.** Simplification. The e1RM it starts from is plain Epley on the sets done (`best`, `log/stats.dart:140`), which treats every set as taken to failure, so `epleyLoad` is its exact inverse: for the same reps it gives back the weight lifted (170 lb × 5 gives an e1RM of 198 lb, which gives 170 lb back). For different reps it offers the load Epley says is a max for that many reps, with no reps in reserve; 200 lb × 3 last time becomes 165 lb for a 3×10 slot. The Kotlin `Commands.estimate` (`log/Commands.kt:511`) does the same.

**Proposed change.** None. Offering the tier's target RIR here instead would undercut the common case (the same reps as last time) by a step.

## 20. Calendar day intensity

**Code.** `log/day_mix.dart:37-108`: each kind of activity on a day is shaded by `load ÷ full`, where lifting is minutes (full at 75 min), cardio is minutes × RPE (full at 60 min × RPE 7, with RPE 6 assumed when none is logged) and stretching is minutes (full at 30 min).

**Source.** Foster C et al. A new approach to monitoring exercise training. *J Strength Cond Res* 2001;15(1):109-115. <https://pubmed.ncbi.nlm.nih.gov/11708692/> *(abstract)*: "the session RPE method is a valid method of quantitating exercise training during a wide variety of types of exercise." The abstract names the method but not its arithmetic.

**Verdict.** No source. Minutes × RPE has the shape of Foster's session-RPE load, but the abstract read does not state the formula, and the full-shade levels and the default RPE are display choices. No change proposed.

## 21. Plain arithmetic

These turn numbers into other numbers without a claim to check, so they were not judged: plate loading (`engine/plates.dart`), weekly volume as weight × reps × sets (`home/week_numbers.dart:61`), pace and speed (`cardio/cardio_math.dart:191`), Open Food Facts per-serving calories from per-100 g values (`food/open_food_facts.dart:143-210`) with kJ ÷ 4.184 (the thermochemical calorie, an exact definition), the effective load of a bodyweight move as factor × body weight plus added weight, or minus assistance (`log/load.dart:121`, factors in section 16), and the year activity grid, which marks days with logged sets (`home/year_activity.dart:33`, from `timedSets` in `log/recovery.dart`).
