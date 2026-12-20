# 74. Label widths and displayed rounding are proved in Lean

Status: Accepted. Flutter port. The rounding flips are fixed by W9-R (ADR 77); the font findings are fixed by W9 font fixes (below).

## Context

ADR 73 left font metrics and floating-point error out of the proofs. On 2026-12-16 Eric asked for them: "do lean on font measurement, rounding error, animation timing, and scroll physics". Animation timing and scroll physics are ADR 76. This ADR covers the other two: does every label fit the box it is set in at 320 dp and 200% text, or fall back as the code says, and does every number the app shows equal the exact rational result.

## Decision

- **Ties as in ADR 73.** Every claim is tied to the code by vectors (V), constants (C) or an existing test (E), and each area's tie was checked by breaking the Dart code:

  | Area | Flipped in Dart | The tie's failure |
  |---|---|---|
  | Fonts | `TextStyles.subhead` size 15 to 15.5 (`ui/theme.dart`) | `font_test.dart:250` "Expected: <15.0> Actual: <15.5>", and `:279` a width of 48.41 outside Lean's 46.79 to 46.91 |
  | Segment wrap | `twoLines` splits at the first space, not the one that balances the lines (`ui/components.dart`) | `font_test.dart:381` at seg.lift: the shown lines do not contain "Per body\nweight" |
  | Rounding | `epley`'s `roundToInt` to `floor` (`log/stats.dart`) | `rounding_test.dart:64` epleyWhole `[3, 5, 4, 4]`: "Expected: <4> Actual: <3>" |

### Fonts (`proofs/RepsilonProofs/Font/`, `flutter/test/proofs/font_test.dart`)

- **Data.** `proofs/tools/font_data.py` reads Roboto's advances and pair kerns at weights 400, 500, 600 and 700 (the wght instances Flutter draws) with HarfBuzz, checks them against fontTools' instancer and a HarfBuzz shaping of each whole string, and writes `Font/Data.lean`. Rerun it when the font, a label, a style or a box changes.
- **Model.** A label's width is (sum of advances + sum of pair kerns) x (size x text scale) / 2048 + characters x letter spacing, with the size cut to 1/64 px. Letter spacing does not scale with the text, and no label in the model contains Roboto's one ligature, `fi`. The setup's "Start first workout" does, so its bar is left out of the model and its fit rests on the setup's goldens at 320 dp and 200% text (ADR 78). Each width is bounded by giving every glyph and pair a slack of 1/64 unit either way, and the size 1/64 px either way.
- **Hypotheses.**
  - `H_measure`: Flutter lays a label out at the model's width. Tied: the test measures all 857 label and word widths with `TextPainter` at text scales 1, 1.3 and 2 and checks each lies in Lean's interval; the largest gap to the model is 6.6e-4 dp.
  - `H_box`: each box is `m x screen width + c`, read from the layout code by hand; `font_data.py` names the file and line of each. Tied only for the strings: each of the 154 labels is a literal in `flutter/lib`, or for four of them a template filled with its widest value ("Keep 99 photos", "Save 1000.0 lb", "7-day average 1000.0 lb", "Total 99999 lb among lifters like you"). The box widths themselves are model only.

  | Strings | Claim | Proved | Tie |
  |---|---|---|---|
  | All | Every glyph and pair is in the tables; the slack never decides a verdict | `every_glyph_and_pair_is_in_the_tables`, `the_slack_never_decides_a_verdict` | V: 857 widths |
  | Any screen width | A fit at 320 dp holds to 440 dp, since every box grows with the screen | `a_fit_at_320_holds_to_440`, `every_box_is_monotone` | the boxes are Lean data |
  | Segmented controls (9 sites, `fitLabels`) and the tab bar | Each label fits its segment on one line, or wraps at a word to two lines that fit; `fitLabels` keeps a label that fits at 100% inside the segment at any text scale | `everything_fits_but_the_findings`, `a_wrapped_label_does_not_fit_one_line`, `fit_labels_stays_inside`, `fit_labels_within`, `a_fitting_label_survives_any_text_scale`, `the_tab_bar_labels_fit_at_100_percent` | V: the real `Segmented` at each site at scales 1, 1.3, 2 shows the lines Lean wraps, each no wider than Lean's box |
  | Settings' theme control | "System" beside its glyph is the one label that does not fit, so the control shows its glyphs alone, as the code does | `the_theme_control_falls_back_to_glyphs` | V: the real `Segmented` drops its words exactly where `fallbacks` says |
  | The + menu (Track) | No word is wider than its line after wrap | `track_words_fit_their_wrap` | V |
  | Pill pairs (`BesideOrUnder`, 37 sites) | No word is wider than its row; a pair stacks exactly where Lean says, and every other pair keeps its halves | `no_pill_label_has_a_word_wider_than_its_line`, `the_stacked_pairs_really_stack`, `every_other_pair_keeps_its_halves_or_is_borderline` | V |
  | Bottom bars (`BottomBar`) | A bar stacks its pills exactly where a word and its glyph would not fit a half: Food's at 130% | `a_bar_stacks_exactly_where_a_word_would_break_its_half`, `the_foods_photo_pills_stack_at_130_percent` | V; E: `fit_food_test.dart` at 130% |
  | Onboarding's display weight (`FitTxt`) | Shrinks to its box at any text scale, never below its 100% size, and "1000.0" fits at 100% | `fit_text_within`, `a_fitting_label_survives_any_text_scale` | E: `onboarding_fit_test.dart`, linear scaling 100% to 200% |
  | Numerals | A number's width depends only on its length (tabular digits, no kerns between digits) | `numerals_depend_only_on_their_length` | V |
  | Program values | 1 to 50 fit the 56 dp box at 200% | `every_program_value_fits_its_56_dp_box` | V |

- **Left out.** Labels that end in an ellipsis are out: the ellipsis is their intended behavior. So are labels made of user data (a `BesideOrUnder` lead the user typed; a friend's name in the lead bars' 64 dp header box is fitted by `fitLabels`, so `fit_labels_within` keeps a name that fits at 100% whole at any scale, and a longer one ends in an ellipsis on one line), `SettingsRow` titles, the water "Log VOLUME" label, three-line pills, and Android 14's nonlinear text scaler (the model scales linearly).

### Rounding (`proofs/RepsilonProofs/Float/`, `flutter/test/proofs/rounding_test.dart`)

- **Model.** `fl` rounds a rational to binary64, to nearest with ties to even (`Binary64.lean`; |fl x - x| <= u|x|, u = 2^-53). An expression tree of decimal constants, sums, products and quotients carries proved bounds lo x exact <= double <= hi x exact (`Expr.lean`). The app's roundings are modeled as the code does them: Dart's `roundToInt` and `mathRound` half up, `round5` as `roundToInt(lb / 5.0) * 5`, and `javaFixed` as half up on the shortest round-trip decimal.
- **Reading a double.** A stored or computed double means its shortest round-trip decimal, the digits Kotlin prints and the log stores, never its binary value (lead, 2026-12-16). The exact column of every vector reads its inputs that way. The four theorems whose input is a double (the peer weight and tenths, `suggestLoad`, the margin) compare with its binary value; off their band the two readings round alike, since |S - a| <= u|a| lies far inside the band (`shown_agrees` with no expression error), but that step is not stated as a theorem per site.
- **The claim.** At each site, the displayed value equals the exact result rounded the same way, except where the exact value lies within a proved distance of a rounding boundary. Where the exact value lies on a lattice (1/D)Z, the distance is the lattice gap 1/(2D), and only exact ties remain (`halfUp_agrees`). Otherwise the theorem states the distance (`halfUp_agrees_far`). The vectors enumerate every exact tie and, where the input is itself a double, its neighbors one unit in the last place either side (four for the peer weight).
- **Hypotheses.** `H_shortest`: Dart's shortest decimal S of a double c has |S - c| <= u|c| (`shown_agrees`). Tied: on every vector the code shows the exact result; at the ten W9-R sites that is the code ADR 77 made exact, replayed through the site that shows it. `H_libm`: `exp`, `log` and `pow` are not modeled.

  | Site (code) | Claim | Proved | Tie | Flips |
  |---|---|---|---|---|
  | Epley e1RM of a whole load (`log/stats.dart` `epley`) | Shows the exact half-up result, loads to 2,000, reps 2 to 12 | `epley_whole_loads_round_exactly_off_ties` | V: 867 ties | 0 |
  | Bodyweight load and its Epley (`log/load.dart` `effectiveLoad`) | Same, for every factor and body weight 50.0 to 1,000.0 | `bodyweight_load_rounds_exactly_off_ties`, `epley_bodyweight_rounds_exactly_off_ties` | V: 4,502 ties (4,391 before the inverted row and split squat factors changed, 2026-12-16); C: the 18 factors equal `defaultBodyweightFactors` | 67 (W9-R) |
  | `weightFieldFor` (`log/load.dart`) | Same | `weight_field_rounds_exactly_off_ties` | V: 24,665 (22,999 before 2026-12-16) | 396 (W9-R) |
  | 7-day average (`history_math.dart` `tenths(average)`) | Up to 7 weigh-ins show the exact tenth | `the_average_shows_its_exact_tenth_off_ties` | V: 12,012 | 1,318 (W9-R) |
  | kJ to kcal per serving, and per 100 g times the serving (`food/open_food_facts.dart`) | Shows the exact kcal | `kj_per_serving_rounds_exactly_off_ties`, `kj_per_100g_times_grams_rounds_exactly_off_ties` | V: 600 and 3,104 | 144 and 347 (W9-R) |
  | Peer weight, whole lb and tenths (`strength_ui/rated.dart`, `strength_screen.dart`) | Exact off a 2^-40 (whole) and 2^-36 (tenths) band | `the_peer_weight_rounds_exactly_off_ties`, `the_peer_tenths_show_exactly_off_ties` | V: 8,550 and 28,500 | 79 and 783 (W9-R) |
  | `suggestLoad` (`engine/strength.dart`) | Exact off a 2^-36 band | `suggest_load_rounds_exactly_off_ties` | V: 8,640 | 804 (W9-R) |
  | Parent ratio (`Commands.suggestWeight`) | Exact | `a_parent_ratio_rounds_exactly_off_ties` | V: 1,560 | 54 (W9-R) |
  | `suggestFromMargin` (`log/strength_state.dart`) | Exact off a 2^-38 band | `a_margin_rounds_exactly_off_ties` | V: 22,950 | 3,595 (W9-R) |
  | 5RM to T1 and T2, warm-ups (`engine/program.dart`, `engine/warmup.dart`) | Exact for every 5RM to 2,000 and work weight to 2,000 | `five_rm_and_warm_up_round_exactly_off_ties` | V: 2,001 and 6,003 | 0 |
  | Sessions per week (`log/day_mix.dart`) | Exact for every count and span to 30 days | no; the vectors cover every input | V: 527 | 0 |
  | Ratio to body weight (`ratioText`) | Exact at every tie | no; vectors only | V: 745 | 0 |
  | A typed weight's tenths (`exercises/weigh_in.dart`) | Exact for every weight 50.05 to 1,000.05 that ends in 5 hundredths | no; the vectors cover every such input | V: 9,501 | 0 |
  | Shade alpha, 8 bits (`ui/theme.dart` `withAlpha`) | Exact for every thousandth | no; vectors only | V: 1,001 | 0 |
  | Water goal (`log/water.dart` `recommendedMl`) | Exact | no; vectors only | V: 1,285 | 0 |
  | Cardio kcal (`engine/mets.dart`) | Exact | no; vectors only, as the lattice is too fine for the gap argument | V: 1,488 | 0 |

- **No rounding to check.** Plates, a scanned food's kcal (read as whole tenths), the year chart's steps, the water ring and the water pace (whole numbers since #321) compute in integers. The muscles key's `round()` cannot meet a tie: 10d/7 is never a half integer.
- **Not covered.** Sites through `exp`, `log` or `pow` (recovery percent, hours until back, a percentile rank) are left out under `H_libm`.
- **Vectors.** `proofs/Vectors.lean` writes `proofs/vectors/rounding.json` from `Float/Cases.lean`; `proofs.yml` regenerates it like the others.

## Consequences

- A change to a tied label, style, glyph table or rounding fails its test until Lean agrees, and `font_data.py` must be rerun for a new label.
- **Rounding findings.** Ten sites showed a value one step from the exact result at some ties: the five ADR 77 names (7-day average, kJ to kcal, bodyweight Epley, `weightFieldFor`, peer lb), and five found here (`suggestLoad`, the parent ratio, `suggestFromMargin`, the strength screen's peer tenths, kJ per 100 g). W9-R fixes them by computing on the shortest decimals in exact rational or integer arithmetic. Until it merges, one list in `rounding_test.dart` (`_w9r`) skips the exact test at these ten sites and instead checks that the code shows what Lean computes in doubles; the PR that merges second removes the list.
- **Font findings, fixed.** Each was first a skipped failing test in `font_test.dart`, then a live test that failed on the base, then passed with its fix:
  - Lift's "Per body weight" (108.3 dp in an 85.3 dp segment at 320 dp) wraps at a word to "Per body" over "weight", and the switch grows to hold two lines. It wraps on any screen narrower than about 389 dp, so at 360 dp and 100% text too. `fitLabels` never shrinks a label below its 100% size, so a label wider than its segment at 100% was cut, not shrunk.
  - The Past year card's "Lifting", "Stretch" and "Cardio", the Muscles card's "Recovery" and "Untrained", and onboarding's "Bodybuilder" were wrongly flagged: Lean's box was the text room inside the thumb (a segment's width minus 24 dp), where a label is laid out in its whole segment (its width minus 8 dp). With the box corrected they fit, at the same width the code wraps at. No visible change.
  - Food's bottom bar at 130% stacks "Take photo" over "Choose photo": `BottomBar` stacks above 130% text, or where a word of a label and its glyph would not fit its half.
  - Onboarding's display weight is a `FitTxt`: under linear text scaling (iOS) it shrinks to its box instead of cutting "80.0" past 160%. Android 14's nonlinear scaler barely grows 64 pt text, so it did not cut there.
  - A friend's name in the lead bars' header is fitted with `fitLabels`, then ends in an ellipsis on one line; it never breaks mid-word.
  - Settings' "System" with its glyph (50.5 in 47.3) falls back to glyphs, as designed; `fallbacks` in `Data.lean` names it and `the_theme_control_falls_back_to_glyphs` proves it is the only one.
- **Limit.** At 13 to 14 pt and 130%, Android 14's nonlinear scaler draws text up to 3% larger than linear; the model is linear.

## Code paths

- `proofs/RepsilonProofs/Float/`
- `proofs/RepsilonProofs/Font/`
- `proofs/tools/font_data.py`
- `proofs/Vectors.lean`
- `proofs/vectors/rounding.json`
- `flutter/test/proofs/font_test.dart`
- `flutter/test/proofs/rounding_test.dart`
