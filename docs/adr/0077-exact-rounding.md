# 77. A value worked out from decimals is worked out exactly, and a double is read as its shortest decimal

Status: Accepted. Flutter port only (Eric, 2026-12-16); the Kotlin app keeps its rounding.

## Context

Eric, on 2026-12-16: "do lean on ... rounding error", and earlier, that Kotlin bugs are fixed only in the Dart app. W9-M (ADR 74) proves rounding error bounds in Lean and found shown or stored numbers that flip at exact ties, each confirmed through the Dart functions. Kotlin computes the same expressions in doubles, so it keeps them:

| Site | Input | Showed | Exact |
|---|---|---|---|
| 7-day average to tenths (`log/body_weight.dart` `sevenDayAverage`) | 180.1, 180.2 lb | 180.1 | 180.15, shown 180.2 |
| kJ to kcal (`food/open_food_facts.dart`) | 31.38 kJ a serving | 7 | 7.5, so 8 |
| Epley on a bodyweight load (`log/stats.dart` `epley`) | 0.5 × 85 lb, 12 reps | 59 | 59.5, so 60 |
| Weight field from a best set (`log/load.dart` `weightFieldFor`) | e1rm 70, 5 reps, factor 0.5, 85 lb | 15 | 17.5 to the nearest 5, so 20 |
| A peer's body weight (`strength_ui/rated.dart`, `exercises/lift_math.dart`) | 84.5 lb | 84 | 85 |
| Suggested load (`engine/strength.dart` `suggestLoad`) | 63.25 for 1 at 2 in reserve | 55 | 57.5 to the nearest 5, so 60 |
| A child exercise's weight from its parent (`log/commands.dart` `suggestWeight`) | 50 × 1.15 | 55 | 57.5, so 60 |
| Weight a margin supports (`log/strength_state.dart` `suggestFromMargin`) | the weight times the margin | either way | the product of the two as stored |
| A peer's body weight to a tenth (`strength_ui/strength_screen.dart`) | 180.1, 180.2 lb | 180.1 | 180.2 |
| kJ per 100 g times a serving (`food/open_food_facts.dart`) | 11 kJ per 100 g × 1046 g | 27 | 27.5, so 28 |

Each flip has the same cause. `roundToInt`, `round5` and `javaFixed` never flip on their own: a tie such as 59.5 or 17.5 is a double exactly, and a single correctly rounded division of two exact numbers lands on the tie when the exact result is one. The flips come from an earlier step that rounds: a decimal that has no exact double (0.65, 4.184, 0.45359237, 1 + 12/30), or a sum, product or quotient that rounds before the final round.

## Decision

- **One helper.** `flutter/lib/log/exact.dart` holds `Exact`, a fraction of two `BigInt`s with `+`, `-`, `*`, `/`, `round()` (the nearest whole number, a tie rounding up, clamped to an `Int` as Kotlin's `roundToInt` is), `fixed(places)` (a tie rounding away from zero, as Java's `%.Nf`) and `toDouble()` (the nearest double). `round5Of` (`engine/program.dart`) rounds an `Exact` to the nearest 5, and `round5Times` a whole weight times a factor (a margin, a parent ratio); `exactMean` and `exactMinus` give a mean and a difference of doubles as the nearest double to the exact result, and `ratioChange` (`log/body_weight.dart`) the change between two per-body-weight ratios. No epsilon is used anywhere: an epsilon moves the ties, it does not remove them.
- **A double is read as its shortest decimal.** `Exact.of(v)` takes the digits Kotlin prints for `v`, the ones the log stores and Java's `%.Nf` rounds, never the double's binary value. It is the only place the app turns a double into an exact number; `javaFixed` reads through it. A chart point is a 32-bit float, as Kotlin's is, and is read the same way at float precision: its shortest float digits (180.15, not the widened 180.14999389648438), through `floatDecimal` in the same file. For a typed value (a weigh-in in tenths, a factor in hundredths, a kJ count, a parent ratio) that is exactly what was typed. For a computed double (an estimate or a margin, each a moving average) the shortest decimal and the binary value differ by under half a unit in the last place, so they round alike except where the shortest decimal is itself a tie; there the decimal is what someone working from the numbers the app shows would get. Taking the binary value instead would show 50.1 lb for weigh-ins of 50.1 and 50.2, where the Body weight page shows their 7-day average as 50.2 (the lead accepted this rule for W9-M's vectors on 2026-12-16).
- **Compute exactly, round once.** At every site the value about to be rounded is worked out in `Exact` from its decimal inputs. Where the value is kept as a double (an effective load, a 7-day average, `epleyLoad`), it is the nearest double to the exact value, so its shortest decimal is the exact value whenever that has 15 or fewer significant digits, and a later `Exact.of` gets it back.
- **A peer carries its lb.** `Peer` gained `bodyLb`, the 7-day average it was built from. "men at 85 lb" and the Strength page's "Body weight 180.2 lb" show it as it is, where they divided `bodyKg` by `kgPerLb` and lost the tie in the round trip. `bodyKg` is still `bodyLb × kgPerLb` in doubles, as the norms take it.
- **Non-finite inputs keep Kotlin's arithmetic.** An infinity or NaN has no decimal, so where a site can meet one (the oracle cases feed `1e300`, `Infinity` and `NaN`), it falls back to the double expression Kotlin uses and gives Kotlin's answer.

### Where a mean is not a whole decimal

A 7-day average of three or six or seven weigh-ins may not end (180.1, 180.2, 180.4 average 180.2333...). `toDouble` gives the nearest double, and the screen rounds its shortest decimal. That cannot misround: weigh-ins are in tenths, so the mean is S / (10n) with S a whole number and n at most 7, and its distance to any tenths tie (2j + 1) / 20 is a nonzero multiple of 1 / (20n), at least 1/140 lb. A double near 1,000 lb is within 1.2e-13 of its value, far inside that gap. The same bound, with 1/(2n) for whole lb, covers "men at N lb". The ratio deltas and the week-on-week change are differences of such quotients, with gaps no smaller than 1e-9, also far above a double's error.

## Log compatibility

No line is read differently and no folded history changes. The fold's strength state (`StrengthState.observeSets`, whose estimates and margins the digest prints and the progression reads) takes a bodyweight set's load from `foldLoad`, Kotlin's double sum, so it replays bit for bit; `effectiveLoad`, the exact sum, is for what is shown. A bodyweight estimate reaches the screen only as a suggested weight, through `suggestLoad`, which reads its shortest decimal; the estimate is a moving average of products, which differs from the exact-sum one in the last place at most and lands on a tie only by chance, so replaying history bit for bit is the better trade. A test folds 0.64 × 100.5 + 10 lb, a sum whose double differs from the exact 74.32, and checks the estimate is Kotlin's. The week's `bodyWeight=` in the digest now comes from `exactMean`; it can move in the last place of the double, but the digest prints six decimals, and a mean of n ≤ 7 weigh-ins in tenths never comes within 1/(1.4 × 10^7) of a tie at the seventh (a tie needs 2 × 10^5 × S = n(2k + 1), and 2^6 divides the left side but at most 2^2 the right), far beyond a double's error, so the printed line is unchanged. Two kinds of replayed value move:

- **Cases pinned from Dart (ADR 59).** `oracle/cases/strength_changed.json`: 22 `epleyLoad` cases, now the nearest double to 30 × e1rm / (30 + reps), one or two units in the last place from Kotlin's. `oracle/cases/load_changed.json`: 49 more `load` cases, whose `effective` is now the nearest double to factor × body weight + added (103.01 where Kotlin gives 103.00999999999999); of the 111 cases ADR 70 pinned, written again, 10 moved in `effective` the same way and nothing else, and 101 are unchanged. `oracle/cases/state_changed.json`: 13 `state` cases whose peer `bodyKg` moves in the last place, because the 7-day average under it is now the exact mean.
- **Unchanged.** The golden logs' digests, every fold trap, `epley` and `suggestLoad` in `strength.json` (none of its cases sits on a tie), `round5.json` and `standing.json`.

The Epley estimate enters the digest through each session's best (`e1rm=` on a `record` line). On whole-pound loads it cannot flip (checked for every load to 2,000 lb and 2 to 12 reps), so a log of barbell work digests as before. A bodyweight set at a tie now records the exact estimate: 82.5 lb of push-ups for 12 records 116, where Kotlin records 115 (a test checks the `record` line). The two counts of such ties cover different ranges and need not agree: this ADR's sweep, through the Dart functions, finds 31 over the 18 built-in factors, 50.0 to 400.0 lb in tenths, 1 to 12 reps and no added weight, all at 12 reps; ADR 74 counts 67 over the same 18 factors, 50.0 to 1,000.0 lb in tenths, by exact binary64 replay in Lean. No Kotlin oracle case calls `epley` on a tie, so there is no Epley case to pin; W9-M's vectors call the Dart code itself (the lead, 2026-12-16).

## Sites checked

Every `roundToInt`, `mathRound`, `round()`, `toStringAsFixed`, `javaFixed`, `tenths`, `round5`, `~/`, `toInt`, `floor` and `ceil` in `flutter/lib` was listed (347 hits) and given one of these verdicts.

| Site | Verdict |
|---|---|
| `log/stats.dart` `epley`, `epleyLoad`; `log/load.dart` `effectiveLoad`, `weightFieldFor`; `engine/strength.dart` `suggestLoad`; `log/commands.dart` `suggestWeight` (parent ratio); `log/strength_state.dart` `suggestFromMargin` | Flipped. Exact. |
| `log/strength_state.dart` `observeSets`, the load under each estimate and margin | Never shown, and folded. Kotlin's double sum (`foldLoad`), so the fold replays. |
| `log/body_weight.dart` `sevenDayAverage`; `log/week.dart` the week's mean | Flipped (180.1 and 180.2). `exactMean`. |
| `exercises/body_weight_screen.dart` the change since the first day; `history/week_view.dart` the change on the week before | Flipped (179.7 then 180.6 showed "up 0.4", exact 0.45). `exactMinus`. |
| `exercises/lift_screen.dart` a ratio's change since the first | Flipped (150 and 162 lb at 160.0 lb showed 0.07, exact 0.075). `ratioChange`. |
| `strength_ui/rated.dart` `describe`, `exercises/lift_math.dart` `describePeer`, `strength_ui/strength_screen.dart` the Body weight row, `exercises/standing.dart` and `strength_ui/standing_curve.dart` the body weight multiple | Flipped (the kg round trip). `Peer.bodyLb`. |
| `food/open_food_facts.dart` per serving, per 100 g, per 100 g times the serving | Flipped (31.38 kJ; 11 kJ per 100 g times 1046 g). Exact. |
| `cardio/cardio_math.dart` `cardioPace`, speed in mph | Flipped (20,955 m in 2:05:00 showed 6.2, exact 6.25; 105 of the 351 ties to 100 km and 10 h). Exact. |
| `home/week_numbers.dart` the week's volume | Flipped (0.3 × 51.0 lb × 15 showed 229, exact 229.5). Exact sum. |
| `history/charts.dart` a point's value in labels, the readout and the chart's sentence | Flipped: points are 32-bit floats, as Kotlin's, and the widened float of 180.15 is 180.14999389648438. A float is read as its shortest float decimal before formatting. |
| `desktop/metrics.dart` Epley, the ratio and the 7-day average; `desktop/dashboard.dart` the body weight average and the ratio | The same expressions as the phone's. Exact, and the dashboard reads through `Exact.of` where it used `toStringAsFixed`. |
| `cardio/cardio_math.dart` miles to two places, yards and meters, the pace per mile, 100 yd or 500 m; `CardioDraft.distanceM`; `desktop/dashboard.dart` miles | No flip in range: every tie (checked to 200 km for miles, 100 km and 10 h for the pace, typed hundredths to 10,000 for the stored meters) lands on its double exactly. Left alone. |
| `engine/program.dart` and `engine/cycle.dart` T1, T2 and cycle weights from a 5RM, `engine/warmup.dart`, `log/water.dart` the goal, `log/cardio_kcal.dart`, `history/month_grid.dart` per week, `ratioText`, typed weigh-ins (`log/commands.dart`, `exercises/weigh_in.dart`, `onboarding/onboarding.dart`), 8-bit alpha | No flip in range (W9-M, ADR 74). Left alone. |
| Each rounding of one whole-number quotient or product: minutes from seconds (`history/history_math.dart` `signedMinutes`, `home/year_activity.dart`, `cardio/week_bars.dart`), `log/commands.dart` the top-set duration step, `food_ui/scan_sheet.dart` kcal times servings in halves, `engine/plates.dart`, `log/water.dart` the pace (ADR 73), `account/timelapse.dart` the slot in seconds (its slots never end in 5 ms) | Cannot flip: a tie of one correctly rounded operation on exact values is the double itself, and a non-tie lies at least 1 / (2 × divisor) away. Left alone. |
| Percentiles, recovery, fatigue and density (`log/standing.dart` rank, `home/muscles_card.dart`, `log/recovery.dart`, `exercises/standing.dart` stops) | Values of `exp`, `log` and a normal curve, never a decimal tie. Left alone. |
| Time, layout, pixels, colors, animation, indices, JSON parsing and every `~/` on whole numbers (the other 250 or so hits) | Not a value worked out from decimals. Left alone. |

## Consequences

- `flutter/test/log/rounding_test.dart` checks each site at its tie and across a range against whole-number arithmetic written separately in the test: every two- and three-day mean from 50.0 to 400.0 lb, every kJ count in hundredths to 400.00, every factor from 50.0 to 400.0 lb at 1 to 12 reps, the weight field for every factor and e1rm to 300 at 85.0 to 86.0 lb, every e1rm in quarters to 500 for the suggested load, and every one-day average from 50.0 to 1,000.0 lb for a peer. W9-M's Lean vectors (ADR 74) cover the full ranges, and `flutter/test/proofs/rounding_test.dart` replays every one through the code that shows it, with none skipped.
- Exact arithmetic is slower than a double's, so `Exact.of` takes a whole number without reading its digits and a sum stays in lowest terms. On a synthetic log of 14,089 sets (`demoLog`, 400 weeks, three runs each under `dart test`), the fold took 1.1 to 1.6 s against 2.0 to 2.1 s before, Home's week numbers 55 to 109 ms against 71 to 106 ms, and the digest 21 s against 20 to 23 s.
- A new site that rounds a value worked out from decimals uses `Exact`; a new site that reads a double as a number uses `Exact.of`.

## Code paths

- `flutter/lib/log/exact.dart`
- `flutter/lib/engine/program.dart` (`round5Of`), `flutter/lib/engine/strength.dart`, `flutter/lib/engine/norms.dart` (`Peer`)
- `flutter/lib/log/stats.dart`, `flutter/lib/log/load.dart`, `flutter/lib/log/body_weight.dart`, `flutter/lib/log/standing.dart`, `flutter/lib/log/strength_state.dart`, `flutter/lib/log/commands.dart`
- `flutter/lib/log/week.dart`, `flutter/lib/home/week_numbers.dart`, `flutter/lib/cardio/cardio_math.dart`, `flutter/lib/history/charts.dart`, `flutter/lib/history/week_view.dart`, `flutter/lib/exercises/body_weight_screen.dart`, `flutter/lib/exercises/lift_screen.dart`, `flutter/lib/exercises/standing.dart`, `flutter/lib/strength_ui/standing_curve.dart`, `flutter/lib/desktop/metrics.dart`, `flutter/lib/desktop/dashboard.dart`
- `flutter/lib/food/open_food_facts.dart`, `flutter/lib/history/history_math.dart`, `flutter/lib/strength_ui/rated.dart`, `flutter/lib/strength_ui/strength_screen.dart`, `flutter/lib/exercises/lift_math.dart`
- `flutter/test/log/rounding_test.dart` (each site, and the fold), `flutter/test/exercises/body_weight_rounding_test.dart` (the Body weight page, the week change on History and the ratio change on a lift, each at a tie), `flutter/test/home/week_numbers_test.dart`, `flutter/test/desktop/metrics_test.dart`, `flutter/test/strength_ui/strength_screen_test.dart`
- `oracle/cases/strength_changed.json`, `oracle/cases/load_changed.json`, `oracle/cases/state_changed.json`
