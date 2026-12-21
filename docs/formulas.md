# Formulas and their sources

Every formula the app uses to turn logged numbers into advice, checked against published research. This file changes no code. Where a formula looks wrong, it gives the corrected formula and what would change on screen, so each change can be decided on its own. Eric decided sections 4, 5, 6, 11 and 13 on 2026-12-14: ADR 60 made those changes in the Flutter app, and each of those sections says what it changed. Since ADR 70 (2026-12-15) every formula here is stated in Lean in `proofs/`, its math is proved there, and a test ties each constant the proofs use to the Dart code ("Proofs", at the end).

Line references are to commit `4beec58` of `kotlintodart`, except sections 22 to 26 and the code lines added on 2026-12-14, which are to commit `d2d20ec3`. Dart paths are under `flutter/lib/`, Kotlin paths under `app/src/main/java/dev/gzclp/tracker/`. The Kotlin app was the oracle until the cutover removed it (ADR 108); its paths survive only in those commits.

## Verdicts

- **matches**: the source supports the formula as coded.
- **simplification**: the formula simplifies the source in a way that is fine; the section says how.
- **mismatch**: the source points somewhere else; the section gives the corrected formula and its effect.
- **no source** (written **still no source** where a second search on 2026-12-14 found nothing): nothing found supports the number. Most of these are tuning constants, and they are labeled as such rather than stretched to fit a paper.

A quote marked *(abstract)* was read from the PubMed abstract only (through Europe PMC where PubMed refused automated reads); *(full text)* means the article itself was read. A source that could not be opened is not cited.

**Scope.** A rule is in this file when it turns logged data into advice, a goal or a default the user sees: a formula, a threshold, a target or a suggestion. Layout, animation, sync and reminder-learning constants (`remind/habit.dart`) are left out, and so are display choices that give no advice: the lift chart's best of the last 14 days (`recentDays`, `log/stats.dart:167`), the Past year chart's shades (`yearMinutes`, `home/year_activity.dart:37`), the three hours after which a workout counts as left open (`stillLiftingAfterSec`, `app/app_model.dart:25`), the 30 minutes a new cardio session starts at (`cardio/cardio_math.dart:180`) and the weigh-in picker's ranges (`onboarding/onboarding.dart:119`). Each section has a row on Settings, The science behind Repsilon (`flutter/lib/settings/science.dart`, ADR 61), and a test fails when one does not.

## Summary

| # | Formula | Verdict | Proposed change |
|---|---|---|---|
| 1 | Estimated 1RM (Epley) | simplification | None (a 10-rep cap is weighed and not proposed) |
| 2 | Reps in reserve and the strength model's suggestions | simplification; target RIR matches; RIR 2 default, EMA rates and margin still no source | None proposed |
| 3 | Strength standings (percentiles) | matches its data source; 90-day window still no source | None |
| 4 | Muscles card, Sets view | matches (changed, ADR 60) | Done: a secondary muscle's set counts 0.5 |
| 5 | History week view, sets by group | matches (changed, ADR 60) | Done: counted from the same per-muscle credit |
| 6 | Recovery view | matches the failure order (changed, ADR 60); time constants are the app's estimate | Done: a set to failure weighs 3; τ 24 h and 18 h |
| 7 | Untrained view | still no source | None proposed |
| 8 | Cardio calories (MET) | matches | None |
| 9 | Daily water goal | simplification; 30 ml/kg still no source; the lifting rate under the one measured rate | None proposed |
| 10 | Water pace and reminders | still no source | None proposed |
| 11 | Stretch hold times | simplification for one-sided library stretches (changed, ADR 60) | Done: one-sided stretches 60 s, 30 s a side |
| 12 | Rest timers | matches | None |
| 13 | GZCLP progression | matches (changed, ADR 60) | Done: a stage is judged by its total reps |
| 14 | Preset cycle and hold waves | still no source | None proposed |
| 15 | Warm-up sets | simplification of the 1RM-test warm-up | None proposed |
| 16 | Bodyweight load factors | push-up, knee, incline, decline, squat, dip and pistol factors match (changed, ADR 70); inverted row and split squat simplification (changed, Eric 2026-12-16); others still no source | Done: pistol 0.94, dip and ring dip 0.96, push-up 0.64, decline push-up 0.72, inverted row 0.7, split squat 0.6 |
| 17 | Food calorie ranges | partly sourced; dish ranges still no source | None proposed |
| 18 | Body weight seven-day average | matches | None |
| 19 | Starting weight from past sets | simplification (the inverse of section 1) | None |
| 20 | Calendar day intensity | session RPE matches; default RPE and full levels still no source | None proposed |
| 21 | Plain arithmetic | not judged | None |
| 22 | Preset programs and frequency | full body matches at 3 a week, upper/lower and GZCLP at 4; splits simplification | None proposed |
| 23 | Train at home | simplification; 2 days matches ACSM 2011 | None proposed |
| 24 | Cardio weekly goal | simplification | None proposed |
| 25 | Daily streak | simplification | None proposed |
| 26 | Minutes of a set with no clock | simplification | None proposed |
| 27 | Learn in this order (progression ladders) | push-up ladder simplification; the rest still no source | None proposed |
| 28 | First weights with no 5RM, and programs suggested for a goal | first weights still no source (a light start the program raises); reasons restate section 22 and Schoenfeld 2017; which goal gets which program still no source | None proposed |
| 29 | Built programs: suggested sets, reps and rules | barbell 3×5 and others 3×8 to 10 match ACSM 2009; double progression matches; every-N-weeks and the hold numbers no source | None (new, W10-E) |
| 30 | The next set's gray weight and reps | a short set carried matches Miranda 2007; the weight carried and the usual weight no source | None (new, ADR 90) |
| 31 | Basic beginner routine and 5/3/1 | match their sources; 5 lb upper step and 5/3/1's unlogged ramp sets simplification; assistance no source | None (new, ADR 97) |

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

**Check.** Epley's own prediction of reps at a given %1RM is `reps = 30 × (1/p - 1)`: 3.3 at 90%, 7.5 at 80%, 12.9 at 70%. Nuzzo's averages are higher (5, about 9, 14 to 15), so for a set to failure Epley puts the 1RM about 2 to 5% above the meta-regression's mean: 5 reps at 90% gives +5%, about 9 reps at 80% on the bench gives +4%, 4 reps at 90% on the bench gives +2%. That is well inside the spread between people (SD of 2.5 reps at 80%).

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

**The effort check** (Dart only, ADR 88; `workout/flow.dart` `Effort`, `asksEffort`, `effortWeight`). After the first set of a lift with no history, the workout asks how it felt: Easy, Good or Hard. Read on the reps-in-reserve scale: Easy is 3 or more reps left, Good about 2 (the target RIR above), Hard 1 or none. The next sets of that lift start one step heavier after Easy, the same after Good, and one step lighter after Hard, never below the empty bar on a barbell lift or below 0. The step is the lift's progression step (5 lb upper body, 10 lb lower, section 13). A hold or a body weight move is not asked: its load does not move in plate steps. The answer is kept for the workout only and not logged: `set_logged` has `rpe`, but the answer comes after the set's line, and the scale is coarser than an RPE.

**Sources.**

- Zourdos MC et al. Novel Resistance Training-Specific Rating of Perceived Exertion Scale Measuring Repetitions in Reserve. *J Strength Cond Res* 2016;30(1):267-275. <https://pubmed.ncbi.nlm.nih.gov/26049792/> *(abstract)*: "Subjects reported an RPE value that corresponded to an RIR value (RPE-10 = 0-RIR, RPE-9 = 1-RIR, and so forth)."
- Helms ER, Cronin J, Storey A, Zourdos MC. Application of the Repetitions in Reserve-Based Rating of Perceived Exertion Scale for Resistance Training. *Strength Cond J* 2016;38(4):42-49. <https://pmc.ncbi.nlm.nih.gov/articles/PMC4961270/> *(full text)*. On one load: "6 repetitions with 0 RIR, 5 repetitions with 1 RIR, 4 repetitions with 2 RIR" "would all be roughly equivalent in load", with the caveat "It should not be viewed as an absolute conversion tool". On accuracy: "the closer to failure a set was taken, the more accurate the estimation of repetitions remaining became". (One sentence in its introduction reads "10 RPE = 1 RIR"; the rest of the paper uses RPE 10 = RIR 0, as Zourdos does.)
- Zourdos MC et al. Proximity to Failure and Total Repetitions Performed in a Set Influences Accuracy of Intraset Repetitions in Reserve-Based Rating of Perceived Exertion. *J Strength Cond Res* 2021;35(Suppl 1):S158-S165. <https://pubmed.ncbi.nlm.nih.gov/30747900/> *(abstract)*: "being farther from failure and performing more repetitions in a set were associated with more inaccurate predictions".

**Searched again (2026-12-14) for the constants.**

- Currier BS et al., ACSM 2026 (section 4) *(full text)*: "Sufficient effort (assessed using various scales) can be accomplished by completing sets with various RTx and completion of "near-failure" or a target of 2-3 repetitions in reserve (RIR)", and "there is insufficient evidence to quantify exact RIR and perceived exertion targets".
- Robinson ZP et al. Exploring the Dose-Response Relationship Between Estimated Resistance Training Proximity to Failure, Strength Gain, and Muscle Hypertrophy: A Series of Meta-Regressions. *Sports Med* 2024;54(9):2209-2231. <https://pubmed.ncbi.nlm.nih.gov/38970765/> *(abstract)*: "Strength gains were similar across a wide range of RIR, while muscle hypertrophy improves as sets are terminated closer to failure."
- Halperin I et al. Accuracy in Predicting Repetitions to Task Failure in Resistance Exercise: A Scoping Review and Exploratory Meta-analysis. *Sports Med* 2022;52(2):377-390. <https://pubmed.ncbi.nlm.nih.gov/34542869/> *(abstract)*: "participants tended to underpredict the number of repetitions to task failure by 0.95 repetitions (95% confidence interval [CI] 0.17-1.73), but with considerable heterogeneity".
- Greig L et al. Autoregulation in Resistance Training: Addressing the Inconsistencies. *Sports Med* 2020;50(11):1873-1887. <https://pubmed.ncbi.nlm.nih.gov/32813181/> *(abstract)*: autoregulation manipulates training "based primarily on the measurement of an individual's performance or their perceived capability to perform", and "there has been limited systematic research investigating its broad utility". Helms ER et al. (*Front Physiol* 2018;9:247, <https://pubmed.ncbi.nlm.nih.gov/29628895/>, *abstract*): "Both loading-types are effective. However, RPE-based loading may provide a small 1RM strength advantage in a majority of individuals." Neither gives smoothing rates.

**Searched again (2026-12-15).** Glass SC, Stanton DR. Self-selected resistance training intensity in novice weightlifters. *J Strength Cond Res* 2004;18(2):324-327. <https://pubmed.ncbi.nlm.nih.gov/15142014/> *(abstract)*: "self-selected loads were all below 60% 1RM", "range = 42-57% 1RM". It reports load, not reps in reserve, so it only suggests novices left with no target stop well short of failure: RIR 2 then reads the estimate low, the safe side. Nothing was found for the EMA rates (searches on moving averages, Kalman filters and Bayesian updating of a 1RM or load-velocity estimate).

**Verdict.**

- Treating `reps + RIR` as the reps a set could have reached, then applying Epley: **simplification**. It is the equivalence Helms describes, which Helms also says is approximate.
- `RIR = 10 - RPE`: **matches** Zourdos 2016.
- Target RIR 2 for T1 and T2 and 3 for the rest: **matches** ACSM 2026's "2-3 repetitions in reserve". Robinson 2024 suggests hypertrophy gains a little from stopping closer to failure, so RIR 3 for accessories sits at the conservative end.
- Assuming RIR 2 for a fixed set with no RPE, and RIR 0 for an AMRAP or a missed set: **still no source** for RIR 2. The AMRAP and missed-set cases are reasonable (the set ended at failure). Halperin 2022 finds lifters stop about one rep further from failure than they judge, and Zourdos 2021 shows guesses far from failure are the least accurate, so a completed set is likely at RIR 2 or more; RIR 2 then reads the estimate low rather than high, which is the safe side.
- The effort check's Easy, Good and Hard as 3 or more, 2 and 1 or fewer reps in reserve, and moving the next set by one step: **simplification** of RIR-based autoregulation. Zourdos 2016 ties each RPE to reps left, Helms 2016 sets loads from reps in reserve, and Helms 2018 finds "RPE-based loading may provide a small 1RM strength advantage". Three words stand in for the 10-point scale because a first-time lifter rates reps left poorly (Zourdos 2021: "being farther from failure ... associated with more inaccurate predictions"). One step for one word has **no source**: it is the smallest change the program makes.
- The EMA rates 0.4, 0.15 and 0.6, and the margin cap: **still no source**. Autoregulation is supported (Helms 2018), but no paper gives smoothing rates. They are tuning constants of the app's own model.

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

The seven-day body-weight average is sourced in section 18. The 90-day window is **still no source**: Mujika I, Padilla S. Detraining: loss of training-induced physiological and performance adaptations. Part II: Long term insufficient training stimulus. *Sports Med* 2000;30(3):145-154. <https://pubmed.ncbi.nlm.nih.gov/10999420/> *(abstract)* finds "Force production declines slowly, and usually remains above control values for very long periods", which supports a window of months over weeks but gives no length. The body-weight ratio shown on the curve (`ratioText`) is lift ÷ body weight, the same relative measure van den Hoek reports.

Searched again (2026-12-15): McMaster DT, Gill N, Cronin J, McGuigan M. The development, retention and decay rates of strength and power in elite rugby union, rugby league and American football: a systematic review. *Sports Med* 2013;43(5):367-384. <https://pubmed.ncbi.nlm.nih.gov/23529287/> *(abstract)*: "Mean decreases of 14.5% (ES = -0.64) and 0.4 (ES = -0.10) were observed in strength and power across mean detraining periods of 7.2 ± 5.8 and 7.6 ± 5.1 weeks". So in elite athletes who stop training, a best from 90 days ago can overstate today's strength; the window stays the app's choice.

**Proposed change.** None.

## 4. Weekly sets per muscle: Muscles card, Sets view

**Code.** `log/muscles.dart:488` (Kotlin `log/Muscles.kt:186`):

```
for each done set of exercise E, with n = the line's set count (1 for one set):
  every primary muscle of E:     sets += n,  load += n
  every secondary muscle of E:   sets += n,  load += 0.5 × n   (not when it is also primary)
```

The Sets view (`home/muscles_card.dart:37`) shades and lists each muscle by `sets`, and shades a muscle fully at `max(most sets of any muscle, 10 × days / 7)` (`log/muscles.dart:469-482`, Kotlin `log/Muscles.kt:158-171`). `load` is not shown anywhere (`log/digest.dart:301` only). Showing sets rather than load was deliberate: the comment at Kotlin `log/Muscles.kt:163` says "Sets, not load, so a shade agrees with the map's scale and the count a tap shows".

**Sources.**

- Schoenfeld BJ, Ogborn D, Krieger JW. Dose-response relationship between weekly resistance training volume and increases in muscle mass: A systematic review and meta-analysis. *J Sports Sci* 2017;35(11):1073-1082. <https://pubmed.ncbi.nlm.nih.gov/27433992/> *(abstract)*: "Outcomes for weekly sets as a three-level categorical variable (<5, 5-9 and 10+ per muscle) showed a trend for an effect of weekly sets (P = 0.074). The findings indicate a graded dose-response relationship".
- Currier BS et al. American College of Sports Medicine Position Stand. Resistance Training Prescription for Muscle Function, Hypertrophy, and Physical Performance in Healthy Adults: An Overview of Reviews. *Med Sci Sports Exerc* 2026;58(4):851-872. <https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/> *(full text)*: hypertrophy "was enhanced by ... higher volume (≥10 sets/muscle group/wk)".
- Pelland JC, Remmert JF, Robinson ZP, Hinson SR, Zourdos MC. The Resistance Training Dose Response: Meta-Regressions Exploring the Effects of Weekly Volume and Frequency on Muscle Hypertrophy and Strength Gains. *Sports Med* 2026;56(2):481-505. <https://pubmed.ncbi.nlm.nih.gov/41343037/> *(abstract)*: "weekly set volume/frequency for indirect sets was quantified as 1 for 'total,' 0.5 for 'fractional,' and 0 for 'direct.'" ... "The relative evidence for the 'fractional' quantification method was strongest". "Distinguishing between direct and indirect sets appears essential".

**Verdict.** Matches, since ADR 60 (Flutter only; the Kotlin app keeps whole sets).

- Ten sets a week as the full shade: **matches** Schoenfeld 2017 and ACSM 2026.
- A secondary muscle's set counts as half a set: **matches** Pelland's best-fitting "fractional" count. `Muscles.credit` (`log/muscles.dart`) gives 1 for a primary muscle and 0.5 for a secondary one, and the Sets view, the Exercises span map and Recovery all read it. The Sets view shades, lists and keys each muscle by `MuscleWork.load`, written to the half set: three workouts of 3 × 5 bench read chest 9 sets, triceps 4.5, front and side delts 4.5 (they read 9, 9 and 9).

**Change made.** ADR 60.

## 5. Weekly sets by group: History week view

**Code.** `history/history_math.dart` `weeklyMuscleGroupSets` (Kotlin `ui/AddExercise.kt:45-65`). Since ADR 60 a set counts for a group as its most `Muscles.credit` for any one muscle of the group: 1 when one of its primary muscles is in the group, else 0.5 when a secondary one is. Every group's target tick is 10 sets. Before, each set counted once, for the group of the exercise's first primary muscle only, as Kotlin still does.

**Source.** Same as section 4 (ACSM 2026: ≥10 sets per muscle group per week).

**Verdict.** Matches, since ADR 60. Ten sets per group matches ACSM 2026, and each set is counted as Pelland counts it: a deadlift adds 1 to Back and 1 to Legs (it added 1 to Back only), and a bench adds 1 to Chest and 0.5 to Arms and Shoulders. A group target of 10 still lumps several muscles: ten sets of squats fill Legs while the hamstrings, calves and adductors may have had half that or none; the Muscles card shows them one by one.

**Change made.** ADR 60.

## 6. Recovery view

**Code.** `log/recovery.dart` (Dart only; the Kotlin app has no recovery view, so there is no oracle to diverge from). Since ADR 60:

```
hit load = Muscles.credit (1 primary, 0.5 secondary) × sets, one set to failure counting 3     setsWeighed
a set to failure: rirForSet reads it at 0 (an AMRAP or missed set with no RPE, or RPE 10)       toFailure
fatigue(m, now) = Σ load × exp(-hours since the set / τ(m))
τ = 24 h for chest, lats and upper back, lower back, glutes, quads, hamstrings; 18 h for the rest
recovered = 1 - min(fatigue / 8, 1)
back in = τ × ln(fatigue / 0.8) hours, until 90% recovered
```

Before ADR 60 there was no failure weight and τ was 48 h and 36 h. Computed from the lines as they were (big muscle, τ = 48 h):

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
- Refalo MC, Helms ER, Robinson ZP, Hamilton DL, Fyfe JJ. Influence of Resistance Training Proximity-to-Failure, Determined by Repetitions-in-Reserve, on Neuromuscular Fatigue in Resistance-Trained Males and Females. *Sports Med Open* 2023;9:10. <https://pmc.ncbi.nlm.nih.gov/articles/PMC9908800/> *(full text)*. Six bench press sets at 75% 1RM: velocity right after fell 0.15 m/s to failure, 0.09 at 1 RIR and 0.05 at 3 RIR (Table 3); "48 h of recovery post-exercise likely sufficient for complete recovery of neuromuscular function".
- González-Badillo JJ et al. Short-term Recovery Following Resistance Exercise Leading or not to Failure. *Int J Sports Med* 2016;37(4):295-304. <https://pubmed.ncbi.nlm.nih.gov/26667923/> *(full text, from the authors' repository, rio.upo.es)*: jump height after 3 × 8(8) to failure was 91.5%, 93.9% and 95.6% of before at 6, 24 and 48 h; after 3 × 4(8), 99.3%, 99.5% and 101.9% (Table 2).
- Pareja-Blanco F et al. Time Course of Recovery Following Resistance Exercise with Different Loading Magnitudes and Velocity Loss in the Set. *Sports* 2019;7(3):59. <https://pmc.ncbi.nlm.nih.gov/articles/PMC6473797/> *(full text)*: jump height at 6, 24 and 48 h after squat sets stopped at 20% or 40% velocity loss (Table 3); ADR 60 lists the values.

**Searched again (2026-12-15).**

- Jamurtas AZ et al. Comparison between leg and arm eccentric exercises of the same relative intensity on indices of muscle damage. *Eur J Appl Physiol* 2005;95(2-3):179-185. <https://pubmed.ncbi.nlm.nih.gov/16007451/> *(abstract)*: "the magnitude of muscle damage is greater and the recovery of muscle function was slower after eccentric exercise of arm elbow flexors than the knee extensors."
- Chen TC et al. Damage and the repeated bout effect of arm, leg, and trunk muscles induced by eccentric resistance exercises. *Scand J Med Sci Sports* 2019;29(5):725-735. <https://pubmed.ncbi.nlm.nih.gov/30663816/> *(abstract)*: "muscle damage was greater for arm than leg muscles".
- Bartolomei S et al. Comparison of the recovery response from high-intensity and high-volume resistance exercise in trained men. *Eur J Appl Physiol* 2017;117(7):1287-1298. <https://pubmed.ncbi.nlm.nih.gov/28447186/> *(abstract)*: after "8 sets of 10 repetitions", "MVIC was still impaired at P-72 h following the HV protocol".

Both damage studies contradict the split that gives big muscles the longer time constant: in untrained men after eccentric work, arm muscles recovered more slowly than leg muscles. They used eccentric protocols, not ordinary sets, so the split stays the app's choice, now with evidence against it. Bartolomei found 8 sets of 10 still costing strength at 72 h, where the model reads 8 sets short of failure back at 56 h.

**Verdict, before ADR 60.** Mismatch, on two points Morán-Navarro measured:

- **Failure is ignored.** The model counts sets only. Morán-Navarro found 3 × 10 to failure recovered more slowly than 6 × 5 not to failure, at the same volume. The model says the opposite: 6 sets read back in about 97 h and 3 sets in about 64 h, whether or not they went to failure.
- **The timescale looks long.** The abstract places the differences between protocols at 24 to 48 h after exercise, which suggests recovery on that scale; it does not say when each protocol was fully recovered. The model puts "back" for those same sessions at 64 and 97 h, and 8 sets at 111 h. (MacDougall measured protein synthesis, not performance, so it is context, not a target.)

The half-weight for secondary muscles follows Pelland's set counting, which is about growth, not fatigue, so it is a reasonable borrowing rather than a match. The 8-set "spent" level, the 90% "back" line and the time constants have no source.

**Verdict since ADR 60.** Matches the order the studies found: a set to failure weighs 3 sets, so 3 sets to failure (back in 59 h) recover more slowly than 6 sets short of it (49 h), as Morán-Navarro reports. The 3 is Refalo MC et al., *Sports Med Open* 2023;9:10 *(full text)*: six bench sets to failure lost 0.15 m/s of velocity right after, sets left at 3 reps in reserve 0.05. The time constants stay the app's estimate: ADR 60 fits the model to the jump-height recovery that González-Badillo 2016 and Pareja-Blanco 2019 report *(full texts)*, and the fit pins neither τ (29 to 41 h by how one study is read) nor the factor, though it does not reject 24 h. The 8-set level, the 90% line and the big and small split still have no source.

**Change made (ADR 60).** The proposal below, with the factor at 3 and the calibrated time constants:

1. Count a set taken to failure heavier. `rirForSet` (section 2) already marks some of those sets: an AMRAP, a missed set, or one logged at RPE 10. A clean 3 × 10 to failure logged with no RPE reads as RIR 2, so this catches only some failure sets. The factor must be more than 2 to reproduce the study's order: at exactly 2, three failure sets tie with six sets short of failure, while the study found failure slower.
2. Shorten the time constants to 24 h for big muscles and 18 h for small ones, so 6 sets not to failure read back at about 48 h:

| Big muscle, τ = 24 h | Back in now | Back in after |
|---|---|---|
| 3 sets, not to failure | 64 h | 32 h |
| 6 sets, not to failure | 97 h | 49 h |
| 8 sets, not to failure | 111 h | 56 h |

Effect: the Recovery view lightens within about two days of an ordinary session instead of three to five, and more slowly after sets to failure. Dart only.

## 7. Untrained view

**Code.** `home/muscles_card.dart:13, 90` (Dart only): `shade = days since the muscle was last trained / 14`, full at 14 days or more.

**Source.** Mujika I, Padilla S. Detraining: loss of training-induced physiological and performance adaptations. Part I: short term insufficient training stimulus. *Sports Med* 2000;30(2):79-87. <https://pubmed.ncbi.nlm.nih.gov/10966148/> *(abstract)*: short-term detraining is "less than 4 weeks of insufficient training stimulus"; over it, "Training-induced changes in fibre cross-sectional area are reversed, but strength performance declines are limited."

The code is now at `home/muscles_card.dart:20` (`untrainedFull`, commit `d2d20ec3`).

**Searched again (2026-12-14).**

- Schoenfeld BJ, Ogborn D, Krieger JW. Effects of Resistance Training Frequency on Measures of Muscle Hypertrophy: A Systematic Review and Meta-Analysis. *Sports Med* 2016;46(11):1689-1697. <https://pubmed.ncbi.nlm.nih.gov/27102172/> *(abstract)*: "It can therefore be inferred that the major muscle groups should be trained at least twice a week to maximize muscle growth". ACSM 2026 (section 4, *full text*) also asks for training "at least twice weekly, with all major muscle groups being engaged".
- Ogasawara R et al. Comparison of muscle hypertrophy following 6-month of continuous and periodic strength training. *Eur J Appl Physiol* 2013;113(4):975-985. <https://pubmed.ncbi.nlm.nih.gov/23053130/> *(abstract)*: "3-week detraining/6-week retraining cycles result in muscle hypertrophy similar to that occurring with continuous resistance training after 24 weeks."

**Searched again (2026-12-15).** Hortobágyi T et al. The effects of detraining on power athletes. *Med Sci Sports Exerc* 1993;25(8):929-935. <https://pubmed.ncbi.nlm.nih.gov/8371654/> *(abstract)*: after "14 d of resistive exercise detraining", "no significant (P > 0.05) changes in free weight bench press (-1.7%), parallel squat (-0.9%)", while "Type II fiber area decreased significantly by -6.4%". So 14 days is when a first loss (fiber size) was measured, with strength unchanged. Schoenfeld BJ, Grgic J, Krieger J 2019 (section 22) and ACSM 2026 find frequency does not change growth at equal weekly volume, which is why the science page cites ACSM's twice a week as advice rather than Schoenfeld 2016's growth claim.

**Verdict.** Still no source. Fourteen days is a habit nudge, not a physiological line. Twice a week puts about 3.5 days between sessions for a muscle, so the shade is well past the guideline's gap by 14 days; Ogasawara and Mujika show little is lost within three weeks, so the full shade is not a sign of loss either.

**Proposed change.** None. The sources give no number to use; any choice here (7, 14, 21 days) is a design decision.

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

**Searched again (2026-12-14) for the parts with no source.**

- Volkert D et al. ESPEN guideline on clinical nutrition and hydration in geriatrics. *Clin Nutr* 2019;38(1):10-47. <https://pubmed.ncbi.nlm.nih.gov/30005900/>, accepted manuscript <https://ueaeprints.uea.ac.uk/67392/1/Accepted_manuscript.pdf> *(full text)*. Its recommendation is a flat volume, "Older women should be offered at least 1.6 L of drinks each day, while older men should be offered at least 2.0 L of drinks each day". The only per-kilogram figure in it is one hip-fracture trial's protocol in an evidence table ("optimal fluid intake: 30 ml/kg bodyweight/day"), not a recommendation. It restates EFSA's adequate intake of "2.0 L/day for women and 2.5 L/day for men of all ages (from a combination of drinking water, beverages and food)".
- Gandy J. Water intake: validity of population assessment and recommendations. *Eur J Nutr* 2015;54 Suppl 2:11-16. <https://pmc.ncbi.nlm.nih.gov/articles/PMC4473081/> *(full text)*: "The European Food Safety Authority (EFSA) estimated that 20-30 % of total daily water intake in Europe comes from food".
- Popkin BM, D'Anci KE, Rosenberg IH. Water, hydration and health. *Nutr Rev* 2010;68(8):439-458. <https://pmc.ncbi.nlm.nih.gov/articles/PMC2908954/> *(full text)*: "in the clinical setting it has long been practice to supply 1 ml per kcal administered by tube". A rule per kcal, not per kilogram.
- Baker LB. Sweating rate and sweat sodium concentration in athletes: a review of methodology and intra/interindividual variability. *Sports Med* 2017;47 Suppl 1:111-128. <https://pmc.ncbi.nlm.nih.gov/articles/PMC5371639/> *(full text)*: "WBSR typically ranges from approximately 0.5 to approximately 2.0 L/h". The review reports no rate for resistance training.
- Cosgrove SD et al. (*J Strength Cond Res* 2014;28(2):520-527, <https://pubmed.ncbi.nlm.nih.gov/23669819/>, *abstract*) compared a rugby resistance session with an aerobic one but gives no rate in litres per hour.

**Searched again (2026-12-15).**

- Gordon NF, Russell HM, Krüger PE, Cilliers JF. Thermoregulatory responses to weight training. *Int J Sports Med* 1985;6(3):145-150. <https://pubmed.ncbi.nlm.nih.gov/4030189/> *(abstract)*: in eight men lifting 3 × 15 on nine exercises, "only moderate sweat rates (0.69 +/- 0.18 l.h-1)". This is the one measured rate for lifting found.
- NICE. Intravenous fluid therapy in adults in hospital (CG174), 2013, updated 2017. <https://www.nice.org.uk/guidance/cg174/chapter/Recommendations> *(full text)*: "restrict the initial prescription to: 25 to 30 ml/kg/day of water". It is total water for hospital patients on a drip, not a drinking goal for healthy adults, so it brackets the 30 ml/kg rather than supporting it.

**Check, with food water.** If food supplies 20 to 30% of total water, EFSA's 2.5 L for men leaves 1.75 to 2.0 L to drink. The app's 30 ml/kg asks a 180 lb man for 2.45 L of drinks and a 220 lb man for 3.0 L, so for heavier lifters it sits above EFSA's drink share. EFSA's intakes are not set per kilogram, so this is not a mismatch with a number, only a sign the goal leans generous.

**Verdict.**

- The base: **simplification**. It lands between the two official intakes for typical weights. The 30 ml/kg rule itself is **still no source**: no guideline found sets adult water per kilogram; the one per-kilogram figure found is a trial's protocol.
- 1 L per hour of cardio: **matches** Barnes's sweat rates (0.8 to 1.5 L/h) and Baker's typical range (0.5 to 2.0 L/h) for vigorous sport and endurance work, with ACSM's caveat that people differ. The app adds it for every cardio activity, walking, yoga, golf and stretching included; for those, **no source** (Barnes measured team-sport and endurance athletes).
- 0.5 L per hour of lifting: **simplification**, about one SD under the one measured rate (Gordon 1985, 0.69 ± 0.18 L/h, eight men). The 2 L cap: **still no source**. The Kotlin comment cites ACSM 2007 for both activity rates; its abstract gives no rates, so that basis was not confirmed.

**Proposed change.** None. A goal that could be personalized from before-and-after weigh-ins would follow ACSM's advice, but that is a feature, not a fix.

## 10. Water pace and reminders

**Code.** `log/water.dart:77-127` (Kotlin `log/Water.kt:104` on): expected intake rises linearly from the wake time to the goal over 14 hours, rounded to the nearest ml, half up (Kotlin truncates a double, which can read 1 ml low; changed by Eric 2026-12-16, ADR 73); a reminder fires when the shortfall passes 500 ml (at exactly 500 it does not), at most every 90 minutes.

**Searched again (2026-12-14).** McDermott BP et al. National Athletic Trainers' Association position statement: fluid replacement for the physically active. *J Athl Train* 2017;52(9):877-895. <https://pmc.ncbi.nlm.nih.gov/articles/PMC5634236/> *(full text)*: "sweat rate, thirst, and fluid intake during exercise vary greatly. Therefore, individualized fluid-maintenance recommendations need to be considered for physically active people." (reference numbers dropped). It gives no schedule for drinking across the day.

**Searched again (2026-12-15).** Two studies of when people drink contradict an even pace:

- Athanasatou A et al. Fluctuation of Water Intake and of Hydration Indices during the Day in a Sample of Healthy Greek Adults. *Nutrients* 2019;11(4):793. <https://pubmed.ncbi.nlm.nih.gov/30959872/> *(abstract)*: "Water intake from all beverages, with the exception of alcoholic beverages, was greater in the first 6h period (morning period) and decreased throughout the day."
- Vieux F et al. The Timing of Water and Beverage Consumption During the Day Among Children and Adults in the United States: Analyses of NHANES 2011-2016 Data. *Nutrients* 2019;11(11):2707. <https://pubmed.ncbi.nlm.nih.gov/31717290/> *(abstract)*: "Plain water was consumed in the morning, mostly in the course of a morning snack and between 06:00 and 12:00."

People drink more in the morning, so an even pace nudges less in the morning and more in the evening than their habit.

**Verdict.** Still no source. These are reminder settings, not physiology: no source found sets an even pace, a 500 ml shortfall or a 90-minute gap. No change proposed.

## 11. Stretch hold times

**Code.** Each move has a `holdSec` (`stretch/stretch_moves.dart`, Kotlin `stretch/StretchMove.kt`). A one-sided move **splits** its `holdSec` between the two sides (`stretch/stretch_move.dart:64`, Kotlin `StretchMove.kt:27`): a 60 s one-sided stretch is held 30 s a side. In the 52-move library, 32 moves are one-sided. Since ADR 60 the 27 that are static stretches hold 60 s, 30 s a side; the three foam rolls, the glute ball roll and fire hydrant circles keep 30 s, and the Kotlin app keeps 12 to 20 s a side. The 20 two-sided moves are held 25 to 45 s. Routines set their own times (`stretch/stretch_routine.dart`), from 20 s holds in a warm-up to 2 minutes a side, and After workout fills 8 to 10 minutes (`stretch_routine.dart:541`).

**Sources.**

- Garber CE et al. American College of Sports Medicine position stand. Quantity and quality of exercise for developing and maintaining cardiorespiratory, musculoskeletal, and neuromotor fitness in apparently healthy adults. *Med Sci Sports Exerc* 2011;43(7):1334-1359. <https://pubmed.ncbi.nlm.nih.gov/21694556/> *(abstract; the full text is paywalled)*: "completing a series of flexibility exercises for each the major muscle-tendon groups (a total of 60 s per exercise) on ≥2 d·wk is recommended."
- Behm DG, Blazevich AJ, Kay AD, McHugh M. Acute effects of muscle stretching on physical performance, range of motion, and injury incidence in healthy active individuals: a systematic review. *Appl Physiol Nutr Metab* 2016;41(1):1-11. <https://pubmed.ncbi.nlm.nih.gov/26642915/> *(abstract)*: "A dose-response relationship illustrated greater performance deficits with ≥60 s (-4.6%) than with <60 s (-1.1%) SS per muscle group."

**Check of where default holds reach the screen.** The library's own `holdSec` is used by After workout, which adds moves until the total reaches 480 s (8 minutes, at most 600 s), and by presets that list library moves unchanged, such as Athletics: Post-training static and Dance mobility. Athletics static describes itself as "20–30s holds", yet its one-sided moves run 15 s a side. Some presets list a move twice (Athletics static repeats the cross-body shoulder, lizard lunge and ankle stretches; Dance repeats butterfly, forward fold and pigeon), which doubles those muscles' total. The before-training presets (Athletics: Pre-training dynamic, Morning flow, Limber 11, Simple 6) are mostly dynamic. Their static holds are 60 s one-sided moves (the piriformis stretch in Limber 11; the shoulder, pec and lat stretches in Simple 6), so 30 s a side.

**Verdict.**

- Before training: **matches** Behm. The warm-up presets keep static stretching under 60 s a muscle and lean on dynamic moves.
- One-sided library stretches after training or for flexibility: **simplification**, since ADR 60. The full text of Garber 2011 (Table 1, read 2026-12-15 from a course copy, <https://acikders.ankara.edu.tr/mod/resource/view.php?id=4289>) says "Holding a static stretch for 10–30 s is recommended for most adults" and "A reasonable target is to perform 60 s of total stretching time for each flexibility exercise". It says nothing about sides. Each one-sided library stretch now holds 30 s a side, the top of the 10 to 30 s hold, where it held 12 to 20 s a side; ACSM's 60 s per exercise would take two such holds a side. Two-sided moves at 25 to 45 s are one hold, short of 60 s, and were left as they are.

**Change made (ADR 60).** The split per side stays, so routines that set their own times ("two minutes a side") are unchanged, and a custom routine already in the log keeps the hold its line wrote. Presets that list library moves take longer. After workout still fills 8 to 10 minutes, with fewer, longer stretches.

## 12. Rest timers

**Code.** `engine/program.dart:23-27` (Kotlin `engine/Program.kt:21`): T1 180 s, T2 120 s, T3 60 s, cycle 90 s, custom 120 s. For custom waves, `engine/cycle.dart:57` (Kotlin `engine/Cycle.kt:35`): 180 s up to 5 reps, 120 s up to 10, else 90 s.

**Sources.**

- ACSM. Progression models in resistance training for healthy adults. *Med Sci Sports Exerc* 2009;41(3):687-708. <https://pubmed.ncbi.nlm.nih.gov/19204579/> *(abstract)*: heavy loading (1-6 RM) "using 3- to 5-min rest periods"; for hypertrophy "the 6-12 RM zone using 1- to 2-min rest periods"; for endurance "high repetitions (>15) using short rest periods (<90 s)".
- Currier BS et al., ACSM 2026 (section 4) *(full text)*, which "updates the American College of Sports Medicine 2009 Position Stand": "Strength was not affected by RT performed with ... short (<1 min) versus long (>1 min) between-set rest intervals".
- Schoenfeld BJ et al. Longer Interset Rest Periods Enhance Muscle Strength and Hypertrophy in Resistance-Trained Men. *J Strength Cond Res* 2016;30(7):1805-1812. <https://pubmed.ncbi.nlm.nih.gov/26605807/> *(abstract)*: "longer rest periods promote greater increases in muscle strength and hypertrophy" (3 min against 1 min).

**Verdict.** Matches ACSM 2009 band for band: T1's sets of 1 to 3 get 3 min, T2's 6 to 10 reps get 2 min, T3's 15 or more get 1 min. ACSM 2026 finds rest length matters little; Schoenfeld 2016 favors 3 min for trained lifters, which argues for longer, not shorter, rests if anything changes.

**Learned rests (ADR 98, Dart only).** The defaults above apply until a user's own rests teach otherwise: the median of their last 30 rests for a key, less 40 s of work per set, to 15 s. A learned rest is never below half the default (T1 1:30, T2 1:00, T3 0:30, Cycle 0:45; custom bands 1:30, 1:00, 0:45) and never above 10:00. A floor of half the default sits below the ACSM 2009 bands, which ACSM 2026 allows ("Strength was not affected by ... short (<1 min) versus long (>1 min) between-set rest intervals"). It follows the user rather than the band. A rest set by hand in Settings is never changed.

**Proposed change.** None.

## 13. GZCLP progression

**Code.** `engine/program.dart` (Kotlin `engine/Program.kt`):

- A T1 or T2 stage passes when its sets' reps add up to its base volume, sets × reps (since ADR 60; Kotlin still needs every set to reach its target). A set not logged counts 0.
- A T1 or T2 stage drops or resets only when every one of its sets is logged (Dart only, ADR 60, Eric 2026-12-16): a workout ended early keeps an unfinished lift's weight and stage, unless the reps logged already reach base volume.
- The 5RM sheet after a missed 10×1+ offers `round5(epleyLoad(e1rm, 5))` (section 1) of the latest workout with a set of 5 or more reps of that lift, else the last 5RM (`log/commands.dart` `fiveRmGuess`, Dart only). Kotlin offers the T1's weight, which reads a single as a 5RM.
- T1 stages 5×3+, 6×2+, 10×1+ (`program.dart:74`); on failing 10×1+, test a 5RM and restart at `round5(0.85 × 5RM)` (`program.dart:169`).
- T2 stages 3×10, 3×8, 3×6; after 3×6 fails, restart 3×10 at the last 3×10 start weight + 15 lb (upper) or + 20 lb (lower) (`program.dart:17, 211`).
- T3 3×15+; add 5 lb once the last set reaches 25 reps (`program.dart:84-86`).
- Weight added after a successful session: 5 lb upper, 10 lb lower (`program.dart:16`).
- Setup from a 5RM: T1 at 85%, T2 at 65% (`program.dart:169-170`).

**Sources.**

- Lefever C. GZCL Applications & Adaptations (the GZCLP post), 5 Feb 2016. <https://swoleateveryheight.blogspot.com/2016/02/gzcl-applications-adaptations.html> *(full text; the post writes weight × reps × sets)*. T1: "Start with three reps for five sets, last set AMRAP (3x5+)", then "2 reps per set, for 6 sets", then "one rep per set for 10 sets"; "When failure to reach base volume of 10 occurs rest for 2-3 days and test for a 5RM." "Use 85% of this new 5RM to start the next cycle". T2: 10 × 3, then 8 × 3, then 6 × 3, "each cycle resetting at 10x3, but at a slightly heavier weight than previously used- no more than 20/9. (LB/KG)". T3: "Once the weight can be lifted for 25 reps on that last set an in increase in weight should occur." Increments: "no more than 5/2.5 to 10/4.5 (LB/KG) be added workout to workout for novices and early intermediates". Start: "Take the last weight from previous LP program (or start new with GZCLP!)".
- ACSM 2009 (section 12) *(abstract)*: "it is recommended that 2-10% increase in load be applied when the individual can perform the current workload for one to two repetitions over the desired number."

**Base volume.** The post defines each stage's failure by "base volume", the total reps of its sets: "adding weight workout to workout and when base volume of 15 is missed", "until the failure to reach base volume of 30 reps". The app needed every set to reach its target until ADR 60, which now judges by the total: T1 3,3,3,2,4 (15 reps, one set short) adds weight where it dropped to 6×2+. Its general T1 section says "+" means "the minimum number of reps achieved matches preceding sets"; that is outside the GZCLP rules, which name base volume each time. Past decisions are `progression` lines in the log, folded as written, so history does not change.

**Verdict.** Matches the program as written, with three simplifications that stay inside it: the T2 reset bump (15 or 20 lb, within "no more than 20"), the T3 bump (5 lb; the post gives no amount), and the 5 or 10 lb increments (the post's range, split by upper and lower body). The 65% T2 start is the post's "base T2 intensity" from its general T2 section; the post starts GZCLP itself from the last program's weights or the bar. GZCLP is a coach's program, not a tested protocol; its 5 to 10 lb steps are 2 to 7% on typical loads (5 lb on 135, 10 lb on 225), inside ACSM's 2 to 10%.

**Change made.** ADR 60.

## 14. Preset cycle

**Code.** `engine/cycle.dart:100, 109` (Kotlin `engine/Cycle.kt:55`): three weeks of 3×12, 3×10, 3×8; week 1 at `round5(0.65 × 5RM)`; each week adds the lift's step; the base goes up by the cycle bump (5 lb) when the last week's sets all reach 8 reps. A held move (plank, dead hang) gets the hold wave instead, 3 sets of 30, 40 and 50 s (`engine/cycle.dart:29`, used at `log/commands.dart:1116`).

**Searched again (2026-12-14).**

- Neves RP et al. Effect of different training frequencies on maximal strength performance and muscle hypertrophy in trained individuals: a within-subject design. *PLoS One* 2022;17(10):e0276154. <https://pmc.ncbi.nlm.nih.gov/articles/PMC9560172/> *(full text, read 2026-12-15)*: "weeks 1–3 = 12RM; weeks 4–6 = 10RM, and weeks 7–9 = 8RM". The same 12, 10, 8 order, three weeks a step where the app takes one.
- Williams TD et al. Comparison of Periodized and Non-Periodized Resistance Training on Maximal Strength: A Meta-Analysis. *Sports Med* 2017;47(10):2083-2100. <https://pubmed.ncbi.nlm.nih.gov/28497285/> *(abstract)*: periodized training gave more 1RM gain than non-periodized ("ES = 0.43"), and "undulating programs were more favorable for strength gains."
- ACSM 2026 (section 4, *full text*): "With appropriate progressive overload, periodization is not significantly superior to nonperiodized programs; thus, periodization is less important than previously hypothesized".

**Verdict.** Still no source for the numbers (Neves 2022 used the same order over nine weeks). The wave sits inside ACSM 2009's hypertrophy zone (6-12 RM) and its 2 to 10% load steps (section 12, 13), and ACSM 2026 finds the shape of the progression matters less than progressing at all. The 65% start, 12-10-8 and the hold wave of 30, 40 and 50 s have no paper behind them. No change proposed.

## 15. Warm-up sets

**Code.** `engine/warmup.dart:5` (Kotlin `engine/Warmup.kt:5`): before a T1 set, 5 reps at 40%, 5 at 60%, 3 at 80% of the work weight, each at least the bar and below the work weight.

**Sources.**

- The one-rep-max test warm-up of ACSM's Guidelines for Exercise Testing and Prescription (not read), which Parpa cites for it, known only second-hand as restated in open methods sections: Parpa K et al. An Exploratory Study of Biceps Brachii Electromyographic Activity During Traditional Dumbbell Versus Bayesian Cable Curls. *Muscles* 2025;4(4):45. <https://pmc.ncbi.nlm.nih.gov/articles/PMC12550948/> *(full text)*: "a light warm-up consisting of 5-10 repetitions at approximately 40-60% of their perceived maximum effort. After a one-minute rest period, they performed 3-5 repetitions at 60-80% of their perceived maximum."
- Ribeiro AS et al. Effect of different warm-up procedures on the performance of resistance training exercises. *Percept Mot Skills* 2014;119(1):133-145. <https://pubmed.ncbi.nlm.nih.gov/25153744/> *(abstract)*: "Performance in the resistance training exercises was not influenced by warm-up."

**Verdict.** Simplification, on a second-hand source. Five reps at 40%, five at 60% and three at 80% is the test protocol's shape as restated (5 to 10 reps at 40 to 60%, then 3 to 5 at 60 to 80%) split into three steps. That protocol warms up for a max, not for work sets, and Ribeiro found warm-up did not change work-set performance at 80% 1RM, so the scheme is reasonable rather than required. No change proposed.

## 16. Bodyweight load factors

**Code.** `log/load.dart:11` (Kotlin `log/Load.kt:19`): the share of body weight a bodyweight move counts as load, for its estimated 1RM and the strength model. Examples: pull-up 1.0, dip 0.96, push-up 0.64, knee push-up 0.49, incline push-up 0.48, decline push-up 0.72, inverted row 0.7, pistol squat 0.94, bodyweight squat 0.88, Bulgarian split squat 0.6. Before ADR 70 the dip and ring dip were 0.95, the push-up 0.65, the decline push-up 0.75 and the pistol squat 0.8; before 2026-12-16 the inverted row was 0.5 and the Bulgarian split squat 0.84.

**Sources.**

- Wurm B, VanderZanden TL, Spadavecchia M, Durocher J, Bickham C, Petushek EJ, Ebben WP. Kinetic analysis of several variations of push-ups. *ISBS Conference Proceedings* 2010;28. <https://ojs.ub.uni-konstanz.de/cpa/article/view/4457/4146> *(full text)*, the open conference version of Ebben WP et al. (*J Strength Cond Res* 2011;25(10):2891-2894, <https://pubmed.ncbi.nlm.nih.gov/21873902/>, paywalled, not read). Its Table 1 gives peak ground reaction force as a share of body weight: feet elevated 60.96 cm 0.74, feet elevated 30.48 cm 0.70, regular 0.64, hands elevated 30.48 cm 0.55, bent knee 0.49, hands elevated 60.96 cm 0.41. "Results of this study demonstrated GRFs of approximately 64% and 49% of body weight in the regular and bent knee push-up conditions, respectively."
- San Juan JG, Suprak DN, Roach SM, Lyda M. The effects of exercise type and elbow angle on vertical ground reaction force and muscle activity during a push-up plus exercise. *BMC Musculoskelet Disord* 2015;16:23. <https://pmc.ncbi.nlm.nih.gov/articles/PMC4327800/> *(full text)* measured "In the traditional variant, vGRF ranged from 70.18% - 75.99% body weight, while in the modified variant, vGRF ranged from 52.95% - 57.95%", and says these "compare well" with Suprak DN et al. (*J Strength Cond Res* 2011;25(2):497-503, <https://pubmed.ncbi.nlm.nih.gov/20179649/>, paywalled).
- de Leva P. Adjustments to Zatsiorsky-Seluyanov's segment inertia parameters. *J Biomech* 1996;29(9):1223-1230. <https://doi.org/10.1016/0021-9290(95)00178-6>, copy read at <https://ebm.ufabc.edu.br/wp-content/uploads/2013/12/Leva-1996.pdf> *(full text)*. Table 4, "Segment masses are relative to body mass", per segment, female and male (rechecked against the PDF on 2026-12-15): head 6.68 and 6.94%, trunk 42.57 and 43.46%, upper arm 2.55 and 2.71%, forearm 1.38 and 1.62%, hand 0.56 and 0.61%, thigh 14.78 and 14.16%, shank 4.81 and 4.33%, foot 1.29 and 1.37%. With two of each limb segment the male masses sum to 100.00% and the female to 99.99%.
- Vural F et al. Can different variations of suspension exercises provide adequate loads and muscle activations for upper body training? *PLoS One* 2023;18(9):e0291608. <https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0291608> *(full text, read 2026-12-15)*. Table 4 gives the force on the straps of a TRX inverted row, feet on the ground, as 69.49 ± 2.97 and 73.38 ± 1.85% of body weight (isometric and moving) with the body "parallel to the ground", and the discussion cites 58% at a body angle of 20.8° to the ground.
- Arakawa H et al. Rear Leg-derived Moment Contributes to Resistance Against Hip Extension in Bulgarian Split Squats. *Int J Exerc Sci* 2025;18(7):881-894. <https://pmc.ncbi.nlm.nih.gov/articles/PMC12408075/> *(full text, read 2026-12-15)*. Its table gives the front foot's vertical force at the bottom as 364 to 427 N across stances, in lifters of 67.9 kg (666 N), which is 0.55 to 0.64 of body weight; that share is this file's arithmetic, not a number the paper states, and the rear foot carries 169 to 234 N more.

**Check.** From de Leva, the share of body mass above the knees (both shanks and feet stay put in a squat) is 1 - 2 × (4.33 + 1.37)% = 0.886 for men and 0.878 for women; the share above the hands and forearms (which stay put on dip bars) is 0.9554 for men and 0.9612 for women. On one leg (pistol squat) only one shank and foot stay put: 1 - 0.057 = 0.943 for men, 0.939 for women. Each factor is the mean of the two sexes rounded to the nearest hundredth: pistol 0.941 to 0.94, squat 0.882 to 0.88, dip 0.9583 to 0.96, and each lies between the two sexes' values. `proofs/RepsilonProofs/Bodyweight.lean` proves all of this from the table. This is arithmetic on segment masses, not a measurement, and it ignores the free leg's lever in a pistol. The dip's old 0.95 sat below both sexes (0.9554 and 0.9612), and the pistol's old 0.8 below both (0.939 and 0.943).

**Verdict.**

- Push-up 0.64 and knee push-up 0.49: **matches** Wurm 2010 (0.64, 0.49), since ADR 70 (the push-up was 0.65), with the regular push-up below Suprak's and San Juan's 0.70 to 0.76 (they measured a held position, Wurm the peak of a rep).
- Incline push-up 0.48 and decline push-up 0.72: **simplification**. Each depends on the height: hands up 0.55 at 30 cm and 0.41 at 60 cm, so 0.48 is the midpoint; feet up 0.70 at 30 cm and 0.74 at 60 cm, so 0.72 is the midpoint, since ADR 70 (it was 0.75, above both measured heights).
- Bodyweight squat, wall sit and jump squat 0.88, Nordic curl 0.88: **matches** de Leva's arithmetic for the squat (0.88 to 0.89). The Nordic curl pivots at the knee too, so the same share moves.
- Dip and ring dip 0.96: **matches** de Leva's arithmetic (0.9554 to 0.9612), since ADR 70 (they were 0.95). Pull-ups, chin-ups and hangs 1.0: the whole body hangs from the hands, by definition.
- Pistol squat 0.94: **matches** de Leva's arithmetic (0.939 to 0.943), since ADR 70 (it was 0.8, which the Kotlin comment calls an approximation "per spec" with no source, `log/Load.kt:11`). No force-plate study of the pistol squat was found.
- Diamond, archer and one-arm push-ups 0.65: **still no source**. Wurm did not measure them; they reuse the push-up's factor.
- Inverted row 0.7: **simplification**, since 2026-12-16 (it was 0.5, **contradicted**). Vural 2023 measured 0.69 to 0.73 with the body near parallel to the ground, both 0.7 to a tenth, and cites 0.58 at 20.8°; the share depends on body angle (Giancotti GF et al., *J Strength Cond Res* 2021;35(8):2151-2157, <https://pubmed.ncbi.nlm.nih.gov/30893278/>, *abstract*: "When the length of the straps increased, ground reaction force and body inclination decreased"), so no single number is a drop-in. 0.7 fits the bar at waist height the app describes, with the body near flat; 0.5 sat under every measured angle.
- Bulgarian split squat 0.6: **simplification**, since 2026-12-16 (it was 0.84, **contradicted**: above the front foot's whole range). Arakawa 2025's front-foot force is 0.55 to 0.64 of body weight at the bottom, and 0.6 lies inside it. That is the front leg's share only, by this file's arithmetic, and the rear leg also works, so the factor counts the working leg, as the pistol's does.
- Pike push-up 0.74, bench dip 0.6, and the core holds (plank 0.65, crunch 0.3 and the rest): **still no source**. No force-plate study of these was found in either search.

**Change made (ADR 70, Dart only; the Kotlin app keeps its factors).** Eric approved the pistol squat at 0.94 on 2026-12-15, and the lead applied the same rule to every factor derived from a source: it takes the value the source gives, rounded to the nearest hundredth. Pistol squat 0.8 to 0.94 (a logged pistol's estimated 1RM rises about 18%), dip and ring dip 0.95 to 0.96, push-up 0.65 to 0.64, decline push-up 0.75 to 0.72. A factor already logged on an exercise (`ExerciseMeta.bodyweightFactor`) is kept.

**Change made (Eric 2026-12-16, ADR 70, Dart only).** Eric asked for both factors to follow the research: inverted row 0.5 to 0.7 (a logged inverted row's estimated 1RM rises 40%) and Bulgarian split squat 0.84 to 0.6 (one falls about 29%), knowing neither study measured the app's exact move. A factor already logged on an exercise is kept, as above.

## 17. Food calorie ranges

**Code.** `food/nutrition.dart:31-48` (Kotlin `food/Nutrition.kt`) and `flutter/assets/food/calories.json`: each of the 836 food labels has a per-serving range; a label missing from the table gets 400 to 650 kcal.

**Source.** ADR 0012 records the origin: plain foods from USDA FoodData Central SR Legacy (2018-04), drinks with no calories at 0 to 10 kcal, plain vegetables 5 to 60, a handful of nuts or legumes at about 160 to 200, and dish buckets reused from the earlier table.

**Searched again (2026-12-14).**

- USDA Food and Nutrient Database for Dietary Studies 2021-2023, documentation. <https://www.ars.usda.gov/ARSUserFiles/80400530/pdf/fndds/2021_2023_FNDDS_Doc.pdf> *(full text)*: FNDDS "converts food and beverage portions reported in the survey into gram amounts and determines their nutrient values". It is the official source for mixed dishes and their portions, and the place to check each dish bucket against; no bucket was checked against it here.
- Urban LE et al. *J Acad Nutr Diet* 2016;116(4):590-598.e6. <https://pubmed.ncbi.nlm.nih.gov/26803805/> *(abstract, read 2026-12-15)*: "Meals from non-chain restaurants contained 1,205±465 kcal/meal". Roberts SB et al. *BMJ* 2018;363:k4864. <https://pubmed.ncbi.nlm.nih.gov/30541752/> *(abstract)*: "Ninety four per cent of full service meals and 72% of fast food meals contained at least 600 kcal." Both measured whole restaurant meals, not one dish, so they sit above the 400 to 650 default only for a full restaurant meal.
- A study often cited for how far people misjudge meal calories (Wansink B, Chandon P, *Ann Intern Med* 2006;145(5):326-332) was retracted in 2019 (*Ann Intern Med* 2019;170(2):138), so it is not used here.

**Verdict.** Partly sourced. The plain foods follow USDA by the ADR's account, but were not rechecked item by item here. The dish buckets (for example "Pizza" 500 to 800) and the 400 to 650 default are **still no source**; a photo shows no portion size, so a range is the honest output. No change proposed; the next step would be to check each dish bucket against its FNDDS food codes.

## 18. Body weight seven-day average

**Code.** `log/body_weight.dart:72` (Kotlin `log/BodyWeight.kt:20`): each day's value is the mean of the days in that day's window of seven (it and the six before it) that have a weigh-in, each day counting its first weigh-in. It sets the peer body weight for standings (section 3) and the weight trend.

**Sources.**

- Turicchi J et al. Weekly, seasonal and holiday body weight fluctuation patterns among individuals engaged in a European multi-centre behavioural weight loss maintenance intervention. *PLoS One* 2020;15(4):e0232152. <https://pmc.ncbi.nlm.nih.gov/articles/PMC7192384/> *(full text)*: "Within-week fluctuations of 0.35% were observed, characterised by weekend weight gain and weekday reduction", with weight "greatest on Monday, Sunday and Tuesday" and lowest on Friday.
- Orsama AL et al. Weight rhythms: weight increases during weekends and decreases during weekdays. *Obes Facts* 2014;7(1):36-47. <https://pmc.ncbi.nlm.nih.gov/articles/PMC5644907/> *(full text)*: "Weight variations between weekends and weekdays should be considered as normal instead of signs of weight gain." Its trend is "a two-sided moving average filter [23] with the length of 7 days".

**Verdict.** Matches. Weight runs in a weekly cycle, so a window of exactly seven days holds one weekend and one run of weekdays whatever day it ends on, and the weekly swing (0.35%, about 0.6 lb at 180 lb) drops out. Orsama uses a centered seven-day mean to find the trend; the app's is trailing, which it must be to show today's value, and so lags a real change by about three days. No change proposed.

## 19. Starting weight from past sets

**Code.** `log/commands.dart:1434` `estimate` (Kotlin `log/Commands.kt:511`), used through `nextWeight` by the weight sheet and Top sets when an exercise has no planned weight: the best Epley e1RM of the most recent workout with that exercise, turned back into a load for the scheme's reps with `epleyLoad` (`log/stats.dart:19`, Kotlin `log/Stats.kt:26`), `e1RM / (1 + reps / 30)`, then rounded to the plates.

**Source.** Section 1.

**Verdict.** Simplification. The e1RM it starts from is plain Epley on the sets done (`best`, `log/stats.dart:140`), which treats every set as taken to failure, so `epleyLoad` is its exact inverse: for the same reps it gives back the weight lifted (170 lb × 5 gives an e1RM of 198 lb, which gives 170 lb back). For different reps it offers the load Epley says is a max for that many reps, with no reps in reserve; 200 lb × 3 last time becomes 165 lb for a 3×10 slot. The Kotlin `Commands.estimate` (`log/Commands.kt:511`) does the same.

**Proposed change.** None. Offering the tier's target RIR here instead would undercut the common case (the same reps as last time) by a step.

## 20. Calendar day intensity

**Code.** `log/day_mix.dart:37-108`: each kind of activity on a day is shaded by `load ÷ full`, where lifting is minutes (full at 75 min), cardio is minutes × RPE (full at 60 min × RPE 7, with RPE 6 assumed when none is logged) and stretching is minutes (full at 30 min).

**Source.** Foster C et al. A new approach to monitoring exercise training. *J Strength Cond Res* 2001;15(1):109-115. <https://pubmed.ncbi.nlm.nih.gov/11708692/> *(abstract)*: "the session RPE method is a valid method of quantitating exercise training during a wide variety of types of exercise." The abstract names the method but not its arithmetic.

Haddad M et al. Session-RPE method for training load monitoring: validity, ecological usefulness, and influencing factors. *Front Neurosci* 2017;11:612. <https://pmc.ncbi.nlm.nih.gov/articles/PMC5673663/> *(full text)*, a review of Foster's method, states its arithmetic: the session's load "is then calculated by the multiplication of training intensity and the length of training (mins)", the intensity being the athlete's CR-10 rating of the whole session. On Foster's CR-10 scale 5 is "Hard" and 7 "Very Hard"; 6 has no label.

**Verdict.** Cardio as minutes × RPE: **matches** Foster's session RPE as Haddad states it. The default RPE of 6 (between Hard and Very Hard) and the full-shade levels (75 min of lifting, 60 min × RPE 7 of cardio, 30 min of stretching) are **still no source**: they are display choices. Lifting and stretching are shaded by minutes alone, a simplification of the same method with no rating. No change proposed.

## 21. Plain arithmetic

These turn numbers into other numbers without a claim to check, so they were not judged: plate loading (`engine/plates.dart`), weekly volume as weight × reps × sets (`home/week_numbers.dart:61`), pace and speed (`cardio/cardio_math.dart:191`), Open Food Facts per-serving calories from per-100 g values (`food/open_food_facts.dart:143-210`) with kJ ÷ 4.184 (the thermochemical calorie, an exact definition: NIST, Guide for the Use of the International System of Units, SP 811, appendix B.8, <https://www.nist.gov/pml/special-publication-811/nist-guide-si-appendix-b-conversion-factors/nist-guide-si-appendix-b8>, lists the calorie (thermochemical) as 4.184 J under "Factors in boldface are exact"), the effective load of a bodyweight move as factor × body weight plus added weight, or minus assistance (`log/load.dart:121`, factors in section 16), and the year activity grid, which marks days with logged sets (`home/year_activity.dart:33`, from `timedSets` in `log/recovery.dart`).

## 22. Preset programs and how often they train each muscle

**Code.** `engine/programs.dart:554` (Kotlin `engine/Programs.kt:163` on): GZCLP (four workouts, A1, B1, A2, B2, each with a T1, T2 and T3, planned 3 a week, so its four workouts rotate over Monday, Wednesday and Friday: `Program.perWeek` and `workoutsAWeek`, line 517, Dart only, Eric 2026-12-17), Bro split (five days: chest, back, shoulders, legs, arms), Push, pull, legs (six), Upper, lower (four), Full body (three), Chest, back, legs (three), Chest and back, arms, legs (three), and the Basic beginner routine and 5/3/1, whose rules are section 31 (ADR 97). Every other slot outside GZCLP runs the preset cycle (section 14), 3 sets a slot. A program's days run in order, one per workout, not on set weekdays, so how often a muscle is trained depends on how often the lifter trains.

**Sources.**

- Lefever 2016 (section 13) *(full text, read 2026-12-17)*: the only schedule it gives is an "Example Monthly Schedule for 3x Per Week": "Week 1: A1, B1, A2 Week 2: B2, A1, B1 Week 3: A2, B2, A1 Week 4: B1, A2, B2".
- The Fitness Wiki, GZCLP. <https://thefitness.wiki/routines/gzclp/> *(full text, read 2026-12-17)*: "This was laid out originally as a three day routine to be done on Mon/Wed/Fri. Since there are four different workouts, this means that you will not always be doing the same workout on the same day of the week."
- ACSM. Progression models in resistance training for healthy adults. *Med Sci Sports Exerc* 2009;41(3):687-708. <https://pubmed.ncbi.nlm.nih.gov/19204579/> *(abstract)*: "The recommendation for training frequency is 2-3 d x wk(-1) for novice training, 3-4 d x wk(-1) for intermediate training, and 4-5 d x wk(-1) for advanced training."
- Currier BS et al., ACSM 2026 (section 4) *(full text)*: "Our primary recommendation is that healthy adults perform RT with high effort ... at least twice weekly, with all major muscle groups being engaged", and "healthy adults are advised to complete at least two sets per exercise". On frequency at equal volume, "RT did not influence hypertrophy performed with low (1 d/wk) versus high (>5 d/wk) frequency when total volume was equated", while "strength was enhanced by RT performed with higher frequency (≥2 d/wk".
- Schoenfeld BJ, Grgic J, Krieger J. How many times per week should a muscle be trained to maximize muscle hypertrophy? A systematic review and meta-analysis of studies examining the effects of resistance training frequency. *J Sports Sci* 2019;37(11):1286-1295. <https://pubmed.ncbi.nlm.nih.gov/30558493/> *(abstract)*: "there is strong evidence that resistance training frequency does not significantly or meaningfully impact muscle hypertrophy when volume is equated."

**Check.** Each muscle's sessions a week are the workouts a week divided by the program's days, times the days that train it. At three workouts a week: Full body trains each major muscle two or three times; Upper, lower about 1.5 times; GZCLP's main lifts about 1.5 times; Push, pull, legs, Chest, back, legs and the three-day split once; Bro split 0.6 times. Three sets a slot meets ACSM 2026's two sets per exercise.

**Verdict.**

- Full body at three or more workouts a week, and Upper, lower and GZCLP at four or more: **matches** ACSM 2026's twice a week; Full body also matches ACSM 2009's 2 to 3 full-body days for novices. Upper, lower and GZCLP at three workouts a week reach 1.5 sessions a muscle, a simplification.
- Push, pull, legs, the two three-day splits and the Bro split: **simplification**. They reach twice a week per muscle only at six or more workouts a week (ten for the Bro split). At fewer, the muscle gets its week's sets in one session; ACSM 2026 and Schoenfeld 2019 find that costs no growth at equal volume, but ACSM 2026 finds strength gains more at two days or more.
- The choice of exercises in each preset: **still no source**. They are common gym splits, and none of these lists was tested as a program. Splitting the week at all is supported (searched 2026-12-15): Ramos-Campo DJ et al., *J Strength Cond Res* 2024;38(7):1330-1340, <https://pubmed.ncbi.nlm.nih.gov/38595233/> *(abstract)*, a meta-analysis of 14 studies, finds split or full-body routines do "not significantly impact either strength gains or muscle hypertrophy when volume is equated".

**Proposed change.** None. A preset's description could say how many workouts a week reach twice a week per muscle, but that is a feature.

## 23. Train at home

**Code.** `home/train_at_home.dart` (Dart only, ADR 54): a muscle is suggested when it was last trained `untrainedAfter` = 2 days ago or more (line 8) and the Recovery view counts it back (section 6); up to three muscles, each with a bodyweight move at 3 × 10 to 15 reps (3 × 8 for pike and diamond push-ups), 3 × 30 s for holds and 2 × 6 for the Nordic curl (`homeMoves`, line 21).

**Sources.** ADR 54 records two: ACSM 2009 (section 22) *(abstract)*, for novices "loads correspond to a repetition range of an 8-12 repetition maximum (RM)"; and Mjølsnes R et al. A 10-week randomized trial comparing eccentric vs. concentric hamstring strength training in well-trained soccer players. *Scand J Med Sci Sports* 2004;14(5):311-317. <https://pubmed.ncbi.nlm.nih.gov/15387805/> *(abstract)*: the Nordic program rose "from two sets of six reps to three sets of eight to 12 reps over 4 weeks". Added here:

- Schoenfeld BJ, Ogborn D, Krieger JW 2016 (section 7) *(abstract)*: "the major muscle groups should be trained at least twice a week to maximize muscle growth".
- Schoenfeld BJ, Grgic J, Ogborn D, Krieger JW. Strength and Hypertrophy Adaptations Between Low- vs. High-Load Resistance Training: A Systematic Review and Meta-analysis. *J Strength Cond Res* 2017;31(12):3508-3523. <https://pubmed.ncbi.nlm.nih.gov/28834797/> *(abstract)*: "muscle hypertrophy can be equally achieved across a spectrum of loading ranges". The studies took sets to failure.
- ACSM 2026 (section 4) *(full text)*: "home-based RT improved strength, muscular endurance, and balance."

**Verdict.**

- 3 × 10 to 15 bodyweight reps: **simplification**. Body weight is a light load for most of these moves; Schoenfeld 2017 finds light loads build muscle when sets go near failure, and the suggestion does not ask for that.
- The Nordic curl's 2 × 6: **matches** Mjølsnes's first week.
- Two days since a muscle was trained: **matches** ACSM 2011. Garber 2011 (section 11), Table 1 *(full text, read 2026-12-15)*: "A rest of ≥48 h between sessions for any single muscle group is recommended." (The 48 hours is not in ACSM 2009, whose full text gives "two to three alternating days per week".)
- 3 × 30 s holds: **still no source**.

**Proposed change.** None.

## 24. Cardio weekly goal

**Code.** `settings/prefs.dart:219` (Kotlin `Prefs.kt:105`): the weekly cardio goal starts at 150 minutes, which the user can change in Settings, Goals. Cardio's week bars (`cardio/week_bars.dart`) measure every logged cardio minute against it. A setup plan with cardio sets it to the minutes its time a week has room for (Leaner 30; No goal 30, 50 or 90), and a plan without cardio puts it back to 150 (section 28, W12-C). A past session logged by hand starts at the median length of that activity's sessions, to the minute, once it has three, else 30 minutes (`log/picks.dart` `usualSec`, ADR 100); the median has no source beyond being the user's own typical session.

**Sources.**

- Bull FC et al. World Health Organization 2020 guidelines on physical activity and sedentary behaviour. *Br J Sports Med* 2020;54(24):1451-1462. <https://pmc.ncbi.nlm.nih.gov/articles/PMC7719906/> *(full text)*: "Adults should do at least 150-300 min of moderate-intensity aerobic physical activity, or at least 75-150 min of vigorous-intensity aerobic physical activity, or an equivalent combination of moderate-intensity and vigorous-intensity activity throughout the week". It also asks for "muscle-strengthening activities at moderate or greater intensity that involve all major muscle groups on 2 or more days a week".
- Piercy KL et al. The Physical Activity Guidelines for Americans. *JAMA* 2018;320(19):2020-2028. <https://pubmed.ncbi.nlm.nih.gov/30418471/> *(abstract)*: "150 minutes to 300 minutes a week of moderate-intensity" aerobic activity.

**Verdict.** Simplification. 150 minutes is the bottom of both guidelines' range for moderate activity. The app counts every cardio minute the same, while the guidelines count a vigorous minute as two moderate ones and do not count light activity, so a week of hard running meets the guideline sooner than the bar shows, and a week of slow walking or stretching later. No change proposed.

## 25. The daily streak: a meal, water and a weigh-in

**Code.** `log/streak.dart:15` (Kotlin `log/Streak.kt:9`): a day counts toward the streak when it has a meal logged, water logged and a weigh-in (`DayNeeds.done`). The weigh-in reminder is on by default (`settings/prefs.dart:202`).

**Sources.**

- Burke LE, Wang J, Sevick MA. Self-monitoring in weight loss: a systematic review of the literature. *J Am Diet Assoc* 2011;111(1):92-102. <https://pmc.ncbi.nlm.nih.gov/articles/PMC3268700/> *(abstract)*: "A significant association between self-monitoring and weight loss was consistently found; however, the level of evidence was weak because of methodologic limitations."
- Steinberg DM, Bennett GG, Askew S, Tate DF. Weighing every day matters: daily weighing improves weight loss and adoption of weight control behaviors. *J Acad Nutr Diet* 2015;115(4):511-518. <https://pmc.ncbi.nlm.nih.gov/articles/PMC4380831/> *(abstract)*: "Daily weighers lost significantly more weight compared to those weighing less than daily (mean difference, -6.1kg; 95% CI -10.2, -2.1; p=.004)." The comparison is within one trial arm, not randomized by how often people weighed.
- Zheng Y et al. Self-weighing in weight management: a systematic literature review. *Obesity* 2015;23(2):256-265. <https://pubmed.ncbi.nlm.nih.gov/25521523/> *(abstract)*: "regular self-weighing was associated with more weight loss and not with adverse psychological outcomes (e.g., depression, anxiety)."
- Madigan CD et al. Is self-weighing an effective tool for weight loss: a systematic literature review and meta-analysis. *Int J Behav Nutr Phys Act* 2015;12:104. <https://pubmed.ncbi.nlm.nih.gov/26293454/> *(abstract)*: "There was no significant difference in the interventions with weekly or daily weighing."

**Verdict.** Simplification. Logging food and weighing in are the self-monitoring these reviews tie to weight loss, so a streak that asks for both follows them. The evidence is from people trying to lose weight, is mostly associational, and does not show daily weighing beats weekly (Madigan). Water in the streak has no source; it is a habit nudge. No change proposed.

## 26. Minutes of a set with no clock

**Code.** `home/year_activity.dart:33` (Dart only): a lifting set in a workout with no clock (top sets, quick log, one-off sets) counts as 3 minutes on the Past year chart, the set and its rest. Top sets estimate their own length from 40 s a set and 2 minutes between exercises (`log/commands.dart:1520`).

**Source.** Rest timers, section 12 (ACSM 2009): 1 to 3 minutes of rest by load.

**Verdict.** Simplification. About 40 s of work and 2 minutes of rest (the custom tier's default) make 2 minutes 40 s, which rounds to 3 minutes; the rounding adds 20 s a set. No change proposed.

## 27. Learn in this order (progression ladders)

**Code.** `engine/ladders.dart:4` (Kotlin `engine/Ladders.kt`): six orders of bodyweight moves that a lift's page shows as "Learn in this order", easiest first. Push-ups: incline, knee, push-up, diamond, archer, one-arm. The others run pike to handstand press, inverted row to one-arm pull-up, bench dip to ring dip, bodyweight squat to pistol squat, and hanging knee raise to toes to bar.

**Source.** Wurm, Ebben et al. 2010 (section 16) *(full text)*: hands elevated 60.96 cm 0.41, bent knee 0.49, hands elevated 30.48 cm 0.55, regular 0.64 of body weight.

Searched again (2026-12-15): McKenzie A et al. Bench, Bar, and Ring Dips: Do Kinematics and Muscle Activity Differ? *Int J Environ Res Public Health* 2022;19(20):13211. <https://pmc.ncbi.nlm.nih.gov/articles/PMC9603242/> *(full text)*: "The bar dip is an appropriate progression from the bench dip due to the higher peak muscle activations. The ring dip had similar peak activations to the bar dip". Vural 2023 (section 16) measured an inverted row at 69 to 76% of body weight, under a pull-up's whole body.

**Verdict.** The dip ladder's first step (bench dip, then dip) **matches** McKenzie; dip to ring dip is a simplification (similar activation). The push-up ladder's first three steps: **simplification**. Incline and knee push-ups both sit well under the regular push-up, as Wurm measured, but which of the two is easier depends on the bench height (a high bench under the knee push-up, a low one above it). The steps past the push-up, and the other five ladders: **still no source**. They follow load where section 16 has a factor (bench dip 0.6 under dip 0.96; bodyweight squat 0.88 per two legs, 0.44 a leg, under the split squat's 0.6 on its front leg and the pistol's 0.94 on one; inverted row 0.7 under the pull-up's 1.0), and otherwise common coaching order. No change proposed.


## 28. First weights with no 5RM, and the plan suggested for a goal and a week

**Code.**

- `log/commands.dart:206` `firstWeight` (Dart only, ADR 78): with no 5RM typed, `setupLight` (line 107) starts every exercise of the program light, so no workout asks for a weight: 45 lb (the empty bar) on a barbell lift, 95 lb on the deadlift, no added weight on a bodyweight move, and 10 lb on a dumbbell, cable, machine or other lift. The four main lifts' first weights also stand in their 5RMs in the `program_start` line, so the log starts as it does in Kotlin.
- `log/commands.dart:123` `startProgram` (Dart only, ADR 78, Eric 2026-12-16): any of the program's lifts may get a 5RM. An exercise on a typed lift starts from it (`fromFiveRm`: T1 85% and T2 65% as in section 13, a 3-week cycle's week 1 at 65% as in section 14, and a built program's exercise at `suggestLoad(e1rm(5RM, 5), reps, 3 RIR)`, section 2); every other exercise starts at its first weight. A lift left empty writes its first weight as its 5RM in `program_start`.
- `log/commands.dart:169` `nextWeight` (Dart only): the weight a lift is done at next, the same on the workout page's weight sheet and Top sets: its own weight, else the strength model's estimate from its last workout (section 2), else its light start (`lightWeight`).
- `log/picks.dart` `relatedWeight` (Dart only, ADR 100, Eric 2026-12-18): a lift with no sets of its own and no weight starts from the user's lifts with the same primary and secondary muscles and the same equipment. Each one's best Epley e1RM in its latest workout becomes a load for the new lift's reps (`epleyLoad`, section 19), capped at the top weight lifted there; the lightest of them is used. With none logged, a bodyweight move or a hold, it starts at its first weight. `lightWeights`, `startProgram` and `nextWeight` all go through `Commands.lightWeight`.
- `onboarding/onboarding.dart` `WeekTime` (Dart only, ADR 78, W12-C, Eric 2026-12-17): each time a week is one span of training days, lifting and cardio together, and one span of hours, the same for every goal, and no two share a day or an hour: Less, 2 to 3 days and 1 to 1.5 hours (60 to 90 min); Normal, 4 days and 2 to 3 hours (120 to 180 min); More, 5 to 6 days and 3.5 to 4 hours (210 to 240 min). The hours are whole sessions, warm-ups included (`workoutMinutes` below, Eric 2026-12-17).
- `planFor` (Dart only): the setup's Your plan step suggests one preset for the level, goal, time and place, its workouts a week, and the cardio days it adds with their minutes, so that the lifting days and the cardio days together lie in the time's days, and the lifting and the cardio minutes together, rounded to the half hour, fall inside the time's hours (Eric 2026-12-17: "Inside the budget"). No goal is a health mix (Eric 2026-12-17): lifting on 2 or 3 days and hard (vigorous) cardio. The level picks the lifting (ADR 97, Eric 2026-12-17, the research of 2026-12-17): a Noob starts on the Basic beginner routine where it fits or on Full body, a Hacker on 5/3/1 (section 31), and Stronger with Less time is GZCLP twice a week for a Noob and a Regular (Eric 2026-12-18). Each cell gives the minutes a week, lifting plus cardio, at a gym:

  | Level | Goal | Less | Normal | More |
  |---|---|---|---|---|
  | Noob | Stronger | GZCLP, 2 (80) | GZCLP, 4 (165) | GZCLP, 5 (205) |
  | Noob | Bigger | Full body, 2 (70) | Full body, 4 (145) | Push, pull, legs, 6 (220) |
  | Noob | Leaner | Basic beginner routine, 2, and 1 day of 15 min cardio (100) | Basic beginner routine, 3, and 1 day of 30 min (160) | Basic beginner routine, 3, and 3 days of 35 min (235) |
  | Noob | No goal | as Leaner, the cardio hard (100) | (160) | (235) |
  | Regular | Stronger | GZCLP, 2 (80) | GZCLP, 4 (165) | GZCLP, 5 (205) |
  | Regular | Bigger | Full body, 2 (70) | Upper, lower, 4 (155) | Push, pull, legs, 6 (220) |
  | Regular | Leaner | Full body, 2, and 1 day of 30 min cardio (100) | Full body, 3, and 1 day of 30 min (140) | Upper, lower, 4, and 2 days of 30 min (215) |
  | Regular | No goal | Full body, 2, and 1 day of 30 min hard cardio (100) | Full body, 2, and 2 days of 25 min (120) | Full body, 3, and 3 days of 35 min (215) |
  | Hacker | Stronger | 5/3/1, 2 (90) | 5/3/1, 4 (175) | 5/3/1, 4, and 1 day of 30 min hard cardio (205) |
  | Hacker | Bigger | 5/3/1 Boring But Big, 2 (75) | Upper, lower, 4 (155) | Push, pull, legs, 6 (220) |
  | Hacker | Leaner | 5/3/1 Boring But Big, 2, and 1 day of 20 min cardio (95) | 5/3/1, 3, and 1 day of 20 min (150) | 5/3/1, 4, and 1 day of 30 min (205) |
  | Hacker | No goal | as Leaner at Less and Normal, the cardio hard (95, 150) | | 5/3/1, 3, and 3 days of 35 min hard cardio (235) |

  At home (W12-B's Where do you train) the cell's program is fitted to the gear (`fitPlace`, section 23), except a barbell program (GZCLP, the Basic beginner routine, 5/3/1) whose exercises the place lacks: with a barbell (Home gym) it becomes the Basic beginner routine on the cell's days, and without one Full body on 2 days at Less and on the time's last day count less the cardio days otherwise (`runsAt`). The research of 2026-12-17 (section 4, home lifters) finds size and health carry over to home training with sets near failure, while barbell 1RM strength does not; the home programs it names (the r/bodyweightfitness Recommended Routine, Dumbbell Stopgap) have no preset here, so Full body fitted to the gear (section 23) stands in for them: **simplification**. `flutter/test/onboarding/plan_test.dart` checks every level, goal, time and place on the program as fitted.

  The plan's workouts a week are written on its `program` line as `per_week` (`docs/log-format.md`), so Home's Days trained, Upcoming and Your plan read one number (`AppState.workoutsAWeek`), and a Your days copy of the preset keeps it. A program picked on Your plan instead runs at `daysFor`: of the time's days less the plan's cardio days, the count whose week, with the plan's cardio, lies nearest the time's hours, and on a tie nearest the program's own count (Upper, lower picked on Leaner at Normal runs 3 a week: 115 + 30 = 145 min). Every table cell is its own `daysFor`. A plan's cardio minutes a week become the weekly cardio goal (section 24): 30 for a Regular's Leaner at Less and Normal, and 30, 50 and 105 for a Regular's no goal (each cell's days times its minutes for the others); Stronger and Bigger put it back to 150.

  The second choice listed under it is the first preset of the goal's two (`settings_ui/body_goal.dart:10`), then Full body and Upper, lower, that is not the plan's and that the place runs as it is (`otherProgram`). See other programs lists every preset once at every level, and Build your own; a program picked there runs at its own `daysFor` with no warning (ADR 85).
- `timesAWeek`: a muscle group's sessions a week are the workouts a week divided by the program's days, times the days that train it (section 22). The plan shows the least, rounded down, and the most, rounded up, over the groups, core left out: a group trained 1.5 times a week on average is trained once one week and twice the next, so it reads "1 to 2 times a week" (W12-C).
- `workoutMinutes`: a workout's minutes are a 10-minute warm-up (`warmUpMin`, Eric 2026-12-17: the hours shown match a real session) and then its sets times 40 s of work (`Commands.topSetSec`, section 26) plus each set's rest (T1 180 s, T2 120 s, T3 60 s; a preset cycle slot by its reps, section 4), averaged over the program's days and rounded to the minute. The walk between exercises is left out. The time cards do not derive their hours from it: they are fixed (`WeekTime`), and `flutter/test/onboarding/plan_test.dart` checks every plan against them.

**Sources.**

- Lefever's GZCLP post (section 13) *(full text)*: "Take the last weight from previous LP program (or start new with GZCLP!)". It names no starting load for someone new.
- ACSM 2009 (section 13) *(abstract)*: "it is recommended that 2-10% increase in load be applied when the individual can perform the current workload for one to two repetitions over the desired number."
- ACSM 2009 (section 22) *(abstract)*: "The recommendation for training frequency is 2-3 d x wk(-1) for novice training, 3-4 d x wk(-1) for intermediate training, and 4-5 d x wk(-1) for advanced training."
- Currier BS et al., ACSM 2026 (section 22) *(full text)*: "at least twice weekly, with all major muscle groups being engaged", and "strength was enhanced by RT performed with higher frequency (≥2 d/wk".
- Schoenfeld BJ, Grgic J, Ogborn D, Krieger JW 2017 (section 23) *(abstract, read 2026-12-16 through Europe PMC)*: "Gains in 1RM strength were significantly greater in favor of high- vs. low-load training", and "The findings indicate that maximal strength benefits are obtained from the use of heavy loads".
- Ramos-Campo 2024 (section 22) *(abstract)*: split or full-body routines do "not significantly impact either strength gains or muscle hypertrophy when volume is equated".
- WHO 2020 (section 24): the cardio goal's 150 minutes a week. Bull FC et al. World Health Organization 2020 guidelines on physical activity and sedentary behaviour. *Br J Sports Med* 2020;54(24):1451-1462. <https://pubmed.ncbi.nlm.nih.gov/33239350/> *(abstract)*: "All adults should undertake 150-300 min of moderate-intensity, or 75-150 min of vigorous-intensity physical activity, or some equivalent combination of moderate-intensity and vigorous-intensity aerobic physical activity, per week." The guideline counts a vigorous minute as two moderate ones.
- Ratamess, as quoted in EuropeActive, *Essential warm-up techniques for resistance training* (Human Kinetics excerpt). <https://us.humankinetics.com/blogs/excerpt/essential-warm-up-techniques-for-resistance-training> *(excerpt, read 2026-12-17)*: "A typical general warm-up can last 5 to 10 minutes (Ratamess 2012b)".
- The Fitness Wiki, r/Fitness Basic Beginner Routine. <https://thefitness.wiki/routines/r-fitness-basic-beginner-routine/> *(full text, read 2026-12-17)*: "In addition to the barbell strength training, you will also do a minimum of two days a week of cardio and conditioning work. One day of lower intensity. ... This should be something you can sustain for 15-30 minutes at a time without trouble. One day of higher intensity. ... 10-15 minutes is usually plenty if done right." And: "If you do it on the same day you are lifting weights, it's best to do it after the lifting".
- Willis LH et al. Effects of aerobic and/or resistance training on body mass and fat mass in overweight or obese adults. *J Appl Physiol* 2012;113(12):1831-1837. <https://pubmed.ncbi.nlm.nih.gov/23019316/> *(abstract, read 2026-12-17)*: "The AT and AT/RT groups reduced total body mass and fat mass more than RT", "RT and AT/RT increased lean body mass more than AT", and "a program including RT is needed for increasing lean mass".
- Donnelly JE et al. ACSM Position Stand. Appropriate physical activity intervention strategies for weight loss and prevention of weight regain for adults. *Med Sci Sports Exerc* 2009;41(2):459-471. <https://pubmed.ncbi.nlm.nih.gov/19127177/> *(abstract, read 2026-12-17)*: "Moderate-intensity PA between 150 and 250 min wk(-1) will provide only modest weight loss", and "Resistance training does not enhance weight loss but may increase fat-free mass and increase loss of fat mass".
- Wilson JM et al. Concurrent training: a meta-analysis examining interference of aerobic and resistance exercises. *J Strength Cond Res* 2012;26(8):2293-2307. <https://pubmed.ncbi.nlm.nih.gov/22002517/> *(abstract, read 2026-12-17)*: "resistance training concurrently with running, but not cycling, resulted in significant decrements in both hypertrophy and strength", with "significant negative relationships between frequency (-0.26 to -0.35) and duration (-0.29 to -0.75) of endurance training for hypertrophy, strength, and power."

**Check.** Sessions a week per muscle group at the plan's workouts a week: GZCLP 1 to 2 at 2, 2 to 4 at 4, 2.5 to 5 at 5; Full body 0.67 to 2 at 2 and 1 to 3 at 3 (shoulders least: the overhead press is on one day of three); Upper, lower 2 to 3 at 4 and 2.5 to 3.75 at 5; Push, pull, legs 2 to 4 at 6. Shown as "Each muscle up to 2 times a week" (Full body at 2), "1 to 2", "1 to 3", "2 to 3", "2 to 4" and "2 to 5". Minutes a workout, warm-up included: GZCLP 41, Full body 36, Upper, lower 39, Push, pull, legs 37. The ADR 97 presets: the Basic beginner routine 43 a workout, each muscle 1 to 2 times a week at 2 and 1 to 3 at 3 (chest, shoulders and arms on one workout of two); 5/3/1 44, up to 2 times at 2, up to 3 at 3 and 1 to 4 at 4 (shoulders on one workout of four, so half a time a week at 2); 5/3/1 Boring But Big 38, up to 2 times at 2. Each cell's lifting plus cardio, rounded to the half hour, lies in its time's hours (table above; `flutter/test/onboarding/plan_test.dart`).

**Verdict.**

- First weights: **still no source** for the numbers. They are a light start the program raises: GZCLP adds 5 or 10 lb a session that reaches its target (section 13), and the presets add a step a week (section 14), so an easy first weight climbs to a working one within a few sessions. A load that is too light costs a few easy sessions; one that is too heavy for someone new costs a failed first workout. The deadlift starts one step above the bar because it is the strongest of the four lifts for most lifters, and 10 lb is the lightest common dumbbell pair and a low stack setting. Someone who knows their numbers still types a 5RM, and the program starts from it as before (section 13).
- Days a week per time: **simplification** of ACSM 2009. Less (2 to 3) is its novice range; Normal (4) the top of its intermediate 3 to 4 and the bottom of its advanced 4 to 5, so that no day is shared; More (5 to 6) is one day past its advanced range, so that Push, pull, legs can run each day once a week. The days count cardio days too, so a plan with cardio lifts on fewer. Every plan lifts on 2 or more days, WHO 2020's muscle strengthening "on 2 or more days a week" (section 24).
- Hours a week: **simplification**. They count each workout's warm-up at the top of the excerpt's 5 to 10 minutes, as one general warm-up; a lift's own warm-up sets fall inside it. The walk between exercises is left out.
- Every cell at Normal and More reaches ACSM 2026's twice a week for every group: **matches**. Less (GZCLP at 2, a main lift once a week; Full body at 2, shoulders every other week) and Full body at 3 (shoulders once) are a **simplification**: at 2 days the week has room for little more.
- Stronger gets GZCLP at every time below Hacker: its T1 sets of 1 to 3 reps are the heaviest of the presets, Schoenfeld 2017's finding for 1RM; the research of 2026-12-17 puts the Basic beginner routine at a Noob's Less, but Eric chose GZCLP twice a week there (2026-12-18). A Hacker gets 5/3/1, a post-linear program for lifters past GZCLP (section 31); at More its fifth day is hard cardio, as Wendler's own conditioning days. Its workouts a week follow the time: 2, 4 and 5, the counts whose minutes fall in each time's hours. A heavy-T1 Upper, lower has no preset, so More stays GZCLP at 5: **no source** for that choice.
- Bigger gets the preset with the most sets a week that still reaches twice a week per muscle at the days given (section 22's set counts). Ramos-Campo 2024 finds the split matters little at equal volume, so which split is **no source**; the choice is volume.
- Leaner's cardio is inside the time, not on top of it (Eric 2026-12-17: "Inside the budget"): for a Regular one day of 30 minutes at Less and Normal and two at More, a Noob's from the Basic beginner routine's own dose fitted to the time, a Hacker's 20 to 30 minutes beside 5/3/1 (ADR 97). The Regular's day is the Basic Beginner Routine's dose (one easy session of 15 to 30 minutes and one hard one of 10 to 15) as one session, its own day of the time's days. It lifts as Bigger does a step down (Full body at Less and Normal, Upper, lower at More), so the lifting plus the cardio stays within the hours. The dose is a beginner routine's, not a trial's: **simplification**. Willis 2012 supports keeping both, since the aerobic groups lost the most fat and the groups that lifted gained the most lean mass; WHO 2020's 150 minutes no longer fit any time here, and Donnelly 2009 finds even 150 to 250 minutes give "only modest weight loss", so a Leaner week's weight loss comes mostly from the diet, which the app does not plan. Wilson 2012 finds running, not cycling, cut strength and size gains, so cycling or walking suits the cardio; the plan does not name an activity.
- No goal is WHO 2020's two parts inside the time (Eric 2026-12-17): lifting on 2 or 3 days for its muscle strengthening (Full body for a Regular, the Basic beginner routine for a Noob, 5/3/1 for a Hacker, ADR 97), and hard cardio, since a vigorous minute counts as two moderate ones and so fits the most health into the hours. A Regular's vigorous minutes a week are 30, 50 and 105 (60, 100 and 210 moderate ones): More meets WHO's 75 vigorous minutes, and Less and Normal fall short of it because their hours hold no more beside 2 days of lifting: **simplification**. More has 3 days of 35 minutes, so that its week reaches the time's 3.5 hours on every level and at home (ADR 97). Which split and which cardio days are **no source**, the app's choice.
- Minutes a workout: **simplification**. 40 s a set has no source (section 26), the warm-up is one figure for every workout, and moving between exercises is left out.

**Proposed change.** None.

## 29. Built programs: suggested sets, reps and rules

**Code.** `log/commands.dart:1217` (Dart only: ADR 81 adds no Kotlin features; Kotlin reads a built program's exercises as flat 3-week cycles, `docs/log-format.md`). The guided builder suggests, for each exercise added:

- A compound barbell lift (one that works three muscles or more, first or helping, `Commands.compoundMuscles`): 3 sets of 5, adding the lift's step (5 lb upper, 10 lb lower, section 13) after every workout where each set reaches 5.
- Any other exercise, a barbell curl or skullcrusher included: 3 sets of 8, a rep more each workout up to 10, then the step with the reps back at 8 (double progression).
- A hold: 3 sets of 30 s, 5 s more each workout up to 45 s, where it stays: it adds no weight (`RepsPlan(45, 0)`). Double progression with nothing to add holds at its top (`Plans.advance`).
- A new program from scratch: 3 workouts a week, each full body (`settings_ui/day_planner.dart`, `suggestedParts`). Upcoming spaces every program's workouts 7 / N days apart, rounded, N its workouts a week (its weekdays, its workouts with exercises, or a preset's workouts a week: GZCLP 3, section 22, every other preset its workouts; `engine/programs.dart`, `Program.workoutsAWeek`, read by `workout/upcoming.dart` `likelyDays`, the setup's Your plan, Home's Days trained and the New program sheet): at 3, the next five fall 0, 2, 5, 7 and 9 days on; at 4, 0, 2, 4, 5 and 7.

Every number can be changed. The rules the user can pick (`engine/program.dart`, `Plans.advance`): add weight after every workout or once every 1 to 4 calendar weeks when each set reaches its reps; double progression; or keep the weight. A short workout keeps the weight; nothing deloads.

**Sources.**

- ACSM 2009 (section 12) *(abstract, read through Europe PMC 2026-12-16)*: "For novice (untrained individuals with no RT experience or who have not trained for several years) training, it is recommended that loads correspond to a repetition range of an 8-12 repetition maximum (RM)." For strength, "eventual emphasis on heavy loading (1-6 RM)". "When training at a specific RM load, it is recommended that 2-10% increase in load be applied when the individual can perform the current workload for one to two repetitions over the desired number." And (section 22): "2-3 d x wk(-1) for novice training".
- Plotkin D, Coleman M, Van Every D, et al. Progressive overload without progressing load? The effects of load or repetition progression on muscular adaptations. *PeerJ* 2022;10:e14142. <https://pmc.ncbi.nlm.nih.gov/articles/PMC9528903/> *(abstract and methods, read through Europe PMC 2026-12-16)*: one group "aimed to increase load while keeping repetitions constant", the other "aimed to increase repetitions while keeping load constant"; "Both progressions of repetitions and load appear to be viable strategies for enhancing muscular adaptations over an 8-week training cycle".
- Lefever 2016 (section 13) *(full text)*: "no more than 5/2.5 to 10/4.5 (LB/KG) be added workout to workout for novices and early intermediates".

**Verdict.** 3×5 for a barbell lift sits in ACSM's 1 to 6 RM strength range, and 3×8 to 10 in its 8 to 12 RM novice range. Double progression **matches** ACSM's rule of adding load once the lifter beats the target reps; Plotkin found adding reps and adding load both work, so both are offered. Adding weight every workout matches Lefever's novice step. Adding weight only every 1 to 4 weeks, the 45 s top and the 5 s step for holds, and three muscles as the line between a compound and an isolation barbell lift have **no source**: they are the app's choices, there for lifters who stall when adding every workout. No deload on a miss is the app's choice too (GZCLP's stage changes are its own rules, section 13). Three days a week matches ACSM's 2 to 3 for novices.

## 30. The next set's gray weight and reps

**Code.** `log/predict.dart` `predictSet`, `predictWeight` (Dart only, ADR 90). Each set of the workout page not yet logged shows a weight and reps in gray (`workout/session.dart` `SetRow`); the check logs them as shown, and a number typed replaces one without deleting it first.

- Weight: the weight of the closest earlier set of the exercise logged this workout; else, when the last workout with this set was given the same weight by the program and the lifter did another, that other weight; else the program's weight; else, for an exercise with none, the weight typed above it or set for a swap (ADR 58). With none of these there is no gray weight, and the check asks for one, as before.
- Reps: an earlier set's reps this workout when it fell short of the target at the same weight and was not a single (a single is a max attempt or a miss, not a pace to repeat, ADR 113); else the target. The AMRAP set always guesses the target. History alone never guesses a set short.
- The workout bar and its notification give the next set at `predictWeight`'s weight (ADR 83).

**Source.** Miranda H, Fleck SJ, Simão R, et al. Effect of two different rest period lengths on the number of repetitions performed during resistance training. *J Strength Cond Res* 2007;21(4):1032-6. <https://pubmed.ncbi.nlm.nih.gov/18076244/> *(abstract, read through Europe PMC 2026-12-17)*: at an 8 RM load, "The 3- and 1-minute protocols both resulted in a significant decrease from set 1 to set 3 in 4 of the 6 exercises".

**Verdict.** The short-set rule **matches** the direction Miranda found: at a fixed load, reps fall from set to set, so a set that fell short is followed by one no longer. Keeping that set's reps, rather than a set lower still, is a simplification. Carrying the weight forward, coming back to a weight the lifter chose over the same program weight, and expecting a short set to stay short at the same weight are kept because each did no worse than the plain prescription in a walk-forward check over one lifter's own log (every set guessed from the log before it; the result kept private, hard rule 1). Other rules did no better there and are not used: a drop-off copied from past workouts, a ramp across sets, the lifter's usual offset from the program carried to a new program weight, and the AMRAP reps that Epley (section 1) gives at the weight from the estimated 1RM, with or without a rep in reserve. The AMRAP rule also had a cost: a one-tap AMRAP set above the target feeds personal records and the strength model (section 2) with reps nobody saw done.

**Proposed change.** None. Revisit with a longer log.

## 31. Basic beginner routine and 5/3/1

**Code.** `engine/programs.dart` (Dart only, ADR 97): the presets `bbr` (Basic beginner routine), `wendler` (5/3/1 with First Set Last) and `wendler_bbb` (5/3/1 Boring But Big); `engine/program.dart` `LinearPlan`, `Linear.advance`, `MaxPlan` and `Wendler`; `log/commands.dart` `_progressions`, `startingWeight`, `editWeight`, `fromFiveRm` and `lightWeight`.

- Basic beginner routine: Workout A is barbell row, bench press and squat, Workout B chin-up, overhead press and deadlift, each 3×5 with the last set as many reps as possible, run A, B in turn, 3 a week. After a workout whose sets reach 15 reps in total, add 5 lb; when the last set passed 10 reps, add 10 lb to the squat or deadlift and 5 lb to the others. Once all three sets are logged under 15 reps in total, take 10% off, rounded to 5 lb. With no 5RM every lift starts light (section 28).
- 5/3/1: four workouts (press, deadlift, bench, squat), each its main lift's top set, then its supplemental sets, then three (First Set Last: a push, a pull, a leg or core move) or two (Boring But Big: a pull, a core move) assistance moves on the preset cycle (section 14). A lift's training max is 90% of the one-rep max its 5RM estimates (Epley, section 1: 5RM × 7/6 × 0.9 = 5RM × 21/20, rounded to 5 lb). Week 1 is a top set of 5+ at 85% of the training max, week 2 3+ at 90%, week 3 1+ at 95%; First Set Last is 5×5 at the week's first set, 65, 70 and 75%, and Boring But Big 5×10 at 50%. Each week the lifter's warm-up sets lead to the top set (section 15). After week 3, a top set of at least one rep raises the training max 5 lb on the bench and press, 10 lb on the squat and deadlift. A share is never under the empty bar, 45 lb. A weight changed by hand moves the training max it is that week's share of. With no 5RM typed a lift starts from the 5RM its latest set of 5 reps or more estimates (`Commands.fiveRmGuess`, section 19), else light.

**Sources.**

- The Fitness Wiki, r/Fitness Basic Beginner Routine. <https://thefitness.wiki/routines/r-fitness-basic-beginner-routine/> *(full text, read 2026-12-18)*: Workout A "3×5+ Barbell Rows", "3×5+ Bench Press", "3×5+ Squats"; Workout B "3×5+ Chinups (or equivalent)", "3×5+ Overhead Press", "3×5+ Deadlifts". "Add 2.5 lbs to the upper body lifts (Bench, Overhead Press, Row, Chinup) each day you do the lift." "Add 5 lbs to the lower body lifts (Squat, Deadlift) each day you do the lift." "If you do more than 10 reps on your AMRAP set, add 5lbs/10lbs instead." "If you fail to complete at least 15 total reps for a lift", "deload by subtracting 10% from the weight the next time you do that lift." Without small plates: "Move up in 5 lb increments instead."
- The Fitness Wiki, 5/3/1 Primer. <https://thefitness.wiki/5-3-1-primer/> *(full text, read 2026-12-18)*: "If this is not specified, it should be taken to be 90%." Week 1 "5 reps at 65%, 5 reps at 75%, 5+ reps at 85%", week 2 "3 reps at 70%, 3 reps at 80%, 3+ reps at 90%", week 3 "5 reps at 75%, 3 reps at 85%, 1+ rep at 95%". "The Press and Bench Press add 5lbs, and the Squat and Deadlift add 10lbs." First Set Last "is 65, 70, and 75% for Weeks 1, 2, and 3, respectively. Done for 5 sets of 5 reps." The deload week "is outdated and no longer used." Assistance: "one exercise that falls into each category – Push, Pull, Single Leg/Core".
- Wendler J. Boring But Big. <https://jimwendler.com/blogs/jimwendler-com/101077382-boring-but-big> *(full text, read 2026-12-18)*: each day the main lift for 5/3/1, then the same lift 5×10, then lat work or abs; "The general rule of thumb is to use 50-60% of your Training Max for the 5 sets of 10 reps."

**Verdict.**

- Basic beginner routine: **matches** its source, except the upper-body step: weights here are whole 5 lb, so the upper lifts add 5 lb a workout, the source's own fallback without small plates ("Move up in 5 lb increments instead"), and the bonus above 10 reps is 5 lb there too. The source's starting weights (work up from the empty bar within the first workout) are replaced by the app's light start: **simplification**.
- 5/3/1 weeks, training max, cycle raise, First Set Last and Boring But Big: **match** the Primer and Wendler. The app logs one weight a slot, so each week's first two work sets (65 and 75% in week 1) are not logged sets; they fall among the warm-up sets shown before the top set: **simplification**. Boring But Big runs at the bottom of Wendler's 50 to 60%. The rule for a top set of no reps (keep the training max) has **no source**: the Primer gives none outside its test week. The assistance moves, their 3 sets on the preset cycle, and the 3-day and 2-day rotations of the four workouts are the app's choices: **no source**.

**Proposed change.** None.

## Proofs (ADR 70)

`proofs/` is a Lean 4 project (Lean 4.37.0, Mathlib v4.37.0). `RepsilonProofs/Constants.lean` states every constant below as a plain definition, and every theorem uses those definitions. `flutter/test/proofs/lean_constants_test.dart` reads that file and checks each constant against the Dart code, both ways: a constant in Lean with no Dart match fails, and so does one in the test's list with no Lean definition. The CI job `Proofs` builds the project and audits it for `sorry` and new axioms; every theorem rests only on Lean's three standard axioms (`propext`, `Classical.choice`, `Quot.sound`).

The proofs work over the rationals (and the reals where a section uses `exp` or `ln`); the app computes in doubles, so floating-point error is outside them. Lean proves the arithmetic of a rule, never that its constant is right: that part is the source's job, or the app's own choice.

| # | Lean file | What is proved |
|---|---|---|
| 1, 19 | `Epley.lean` | More reps never lower the estimate (`epley_mono_reps`), and past 12 they change nothing (`epleyExact_capped`). Epley run backwards gives the load back exactly over the rationals (`epleyLoad_epleyExact`), within 0.5 lb after the estimate is rounded (`epleyLoad_rounded_near`), and exactly after rounding to 5 lb plates (`starting_weight_gives_back_plates`). Epley's reps at 90, 80 and 70% and the +5%, +4% and +2% of section 1. |
| 2, 3 | `Strength.lean` | The RPE to reps-in-reserve table, `RPE + RIR = 10`, a fixed set with no RPE at RIR 2 and a set to failure at 0. `e1rm` with reserve rises with reps from 1 to 12 and is 0 past 12; the suggested load inverts it. The moving average stays between the old estimate and the new set and moves toward the set; its rates are weights in [0, 1]. The rank stays in 1 to 99. |
| 4, 5, 12, 13, 22 | `Volume.lean` | A muscle's credit is 1, 0.5 or 0, and 1 when it is listed as both primary and secondary; a set's credits add up to `primary + secondary / 2`; a group's credit is the largest of its muscles' and at most 1. A stage passes exactly when the reps' surplus over the target adds up to 0 or more; every set at target passes; 3, 3, 3, 2, 4 passes at 5 × 3 with a set short; more reps never fail a passing stage. The rest buckets cover every rep count exactly once and fall as reps rise. Sessions a week per muscle for each preset. |
| 6, 7, 23 | `Recovery.lean` | Recovered stays in [0, 1] and falls as fatigue rises; fatigue fades; at "back in" the fatigue is exactly the 0.8 that reads 90%; "back in" grows with fatigue and is positive until then. A set to failure weighs 3, three of them outweigh six sets short of failure, and that order needs a factor above 2. Untrained's shade stays in [0, 1], rises with days and is full from 14. |
| 9, 10 | `Water.lean` | The goal stays in 500 to 8,000 ml, rises with weight and activity, and the activity part is at most 2 L; 180 lb gives 2,400 ml and no weigh-in 2,500. The expected intake is the share of the goal to the nearest ml, half up, stays between 0 and the goal, rises through the day and reaches the goal at 14 hours. A shortfall of exactly 500 ml does not remind. |
| 16, 21, 27 | `Bodyweight.lean` | de Leva's Table 4 as data: the male masses sum to 1 and the female to 0.9999; the pistol, squat and dip shares of each sex; each factor is the two sexes' mean rounded to a hundredth and lies between them. Wurm's push-up values; incline and decline as midpoints. Vural's inverted row values, each 0.7 to a tenth, with 0.7 between them; Arakawa's front-foot forces, with 0.6 between them and the old 0.84 above both. The push-up and dip ladders never fall; per working leg the squat ladder rises from squat to split squat to pistol; an inverted row loads less than a pull-up. Added weight comes back from the effective load. |
| 29 | `Program/Model.lean`, `Program/Theorems.lean` | A program's rules (ADR 82): keeping the weight never moves it; nothing logged moves nothing; the weight never drops and rises only after a workout with every set at its reps; every N weeks waits N weeks, adds once they pass, and two increases are at least N weeks apart; double progression adds weight only at the top and keeps the reps between the bottom and the top; a week starts on Monday. |
| 8, 11, 14, 15, 17, 18, 20, 21, 24 to 26 | `Misc.lean` | kJ to kcal round-trips; cardio kcal rises with each factor. An average lies between the least and the most value, a constant averages to itself, and any 7 consecutive days of a weekly cycle sum to the same total. Calendar shades stay in [0, 1]. The warm-up and cycle shapes, GZCLP's base volumes and starts, the ACSM step check, the 2 min 40 s behind 3 minutes a set, the WHO floor, the stretch split, the streak's three needs. |

**Where the doc and the code disagreed (the code ships; the doc above now follows it):**

- Section 7: the Untrained level is `days / 14` with no upper bound (28 days gives 2); the muscle map clamps it to 1 when it draws (`ui/muscle_map.dart:91`). The [0, 1] bound holds for the shade drawn, not for the level.
- Section 10: a reminder needs a shortfall of more than 500 ml, not 500.
- Section 18: each day counts its first weigh-in, and the average is over the days in the window that have one.
- Section 4: a muscle listed both as primary and secondary counts 1, not 1.5.
- Section 26: 40 s and 2 minutes make 2 minutes 40 s; the 3 minutes rounds up.

**What stays the app's own choice.** Of the 17 rules that had no published source before this check, the Lean files prove each one's math. Which numbers a source now backs, and which stay the app's choice, is ADR 70's table.
