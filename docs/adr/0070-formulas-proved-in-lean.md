# 70. The science page's formulas are proved in Lean, and derived constants take their source's value

Status: Accepted. Flutter port only (Eric, 2026-12-15; the inverted row and Bulgarian split squat, Eric, 2026-12-16); the Kotlin app keeps its load factors.

## Context

`docs/formulas.md` checks every formula the app uses against published research, and listed 17 rules with no published source. Eric, on 2026-12-15, asked whether to keep them: "Double check with lean to make sure they are right, write mathematical proofs and validate them, then we good". He also approved the pistol squat at 0.94 ("yes"), the value section 16 derived from de Leva 1996.

Rechecking de Leva's Table 4 against the PDF showed the dip's 0.95 sat below both sexes' derived shares (0.9554 men, 0.9612 women). The lead then set one rule for every constant derived from a source: it takes the value the source gives, rounded to the nearest hundredth, and goes to Eric as a choice with its old and new value.

## Decision

- **Lean project.** `proofs/` is a Lake project pinned to Lean 4.37.0 and Mathlib v4.37.0 (`lean-toolchain`, `lake-manifest.json`). `RepsilonProofs/Constants.lean` states each constant once as a plain definition; `Epley`, `Strength`, `Volume`, `Recovery`, `Water`, `Bodyweight` and `Misc` state each formula as the Dart code computes it and prove its claims from those definitions: 142 theorems, no `sorry`, no axiom beyond `propext`, `Classical.choice` and `Quot.sound`. `docs/formulas.md` ("Proofs") lists what each file proves.
- **Tie to the code.** `flutter/test/proofs/lean_constants_test.dart` reads every `def` in `Constants.lean` and checks it against the Dart constant, or against what the Dart function returns where the number is a literal inside it (Epley's 30, the moving average's rates, the rest buckets' edges, the 7-day window). It fails when Lean states a constant the test does not check and when the test checks one Lean does not state. To make the constants readable, `manualAlpha` (`engine/strength.dart`), `fullLoad` and `defaultRpe` (`log/day_mix.dart`) and `OpenFoodFacts.kjPerKcal` became public names; their values did not change.
- **CI.** `.github/workflows/proofs.yml` runs when `proofs/**` changes: `leanprover/lean-action` fetches Mathlib's build cache (`lake exe cache get`), builds, and runs its axiom audit over every module of the `RepsilonProofs` library. The toolchain (`~/.elan/toolchains`) and `proofs/.lake` are cached.
- **Derived constants take their source's value** (`log/load.dart`, Dart only):

  | Move | Source | Was | Now |
  |---|---|---|---|
  | Pistol squat | de Leva 1996: 1 - one shank and foot, 0.939 F, 0.943 M | 0.8 | 0.94 |
  | Dip, ring dip | de Leva 1996: 1 - two forearms and hands, 0.9612 F, 0.9554 M | 0.95 | 0.96 |
  | Push-up | Wurm 2010: 0.64 peak force | 0.65 | 0.64 |
  | Decline push-up | Wurm 2010: 0.70 (30 cm) and 0.74 (61 cm), midpoint | 0.75 | 0.72 |
  | Bodyweight squat | de Leva 1996: 0.878 F, 0.886 M, mean 0.882 | 0.88 | 0.88 |
  | Inverted row | Vural 2023: 0.6949 held and 0.7338 moving, body near flat, both 0.7 to a tenth | 0.5 | 0.7 |
  | Bulgarian split squat | Arakawa 2025: the front foot's 364 to 427 N of 666 N, 0.55 to 0.64 | 0.84 | 0.6 |

  The last two are Eric's (2026-12-16, "Do the change to reflect research"), not the hundredth rule: neither study measured the app's exact move, so each takes the value Eric was asked about, which `Bodyweight.lean` proves lies inside its source's range.

  Each de Leva factor is the two sexes' mean rounded to the nearest hundredth and lies between them; `Bodyweight.lean` proves it from the table entered as data. The incline push-up's 0.48 was already the midpoint of Wurm's 0.55 and 0.41.
- **The 17 rules with no source.** Lean proves each one's math. A second search (2026-12-15) found a source for one number and evidence for or against several others; only sources whose text was opened and read are cited.

  | # | Rule (section) | Proved in Lean | The number |
  |---|---|---|---|
  | 1 | RIR 2 for a set with no RPE (2) | RIR table, the default, the estimate rising with reps | App's choice. Glass 2004 brackets it (novices self-select 42 to 57% 1RM) |
  | 2 | Moving-average rates 0.4, 0.15, 0.6 (2) | Stays between old and new, moves toward the set, rates in [0, 1] | App's choice. Nothing found |
  | 3 | Standing's 90-day window (3) | Rank in 1 to 99 | App's choice. McMaster 2013: elite athletes lost 14.5% strength over about 7 weeks off |
  | 4 | Recovery's 8 sets, 90% line, big and small split (6) | Bounds, "back in" lands on the 90% line, failure order | App's choice. Jamurtas 2005 and Chen 2019 found arms recover slower than legs, against the split; Bartolomei 2017 found 8 × 10 still costing strength at 72 h |
  | 5 | Untrained's 14 days (7) | Shade in [0, 1] (with the map's clamp), rising, full from 14 | App's choice. Hortobágyi 1993: fiber size fell at 14 days, strength did not |
  | 6 | Water's 30 ml per kg (9) | Goal in 500 to 8,000 ml, rising with weight and activity | App's choice. NICE CG174 gives 25 to 30 ml/kg for hospital patients on a drip |
  | 7 | 0.5 L per hour of lifting, 2 L cap (9) | Activity water at most 2 L | Partly: Gordon 1985 measured 0.69 ± 0.18 L/h lifting; the cap is the app's choice |
  | 8 | Water pace over 14 hours, 500 ml, 90 min (10) | Expected intake in [0, goal], rising, full at 14 h | App's choice. Athanasatou 2019 and Vieux 2019 found drinking front-loaded in the morning |
  | 9 | Preset cycle 12, 10, 8 from 65% of a 5RM; holds 30, 40, 50 s (14) | Inside 6 to 12 reps, falling reps, rising holds | Partly: Neves 2022 used 12, 10, 8RM in three-week steps; the 65% and the holds are the app's choice |
  | 10 | Diamond, archer, one-arm push-ups 0.65 (16) | The push-up ladder never falls | App's choice |
  | 11 | Pike 0.74, inverted row 0.5, bench dip 0.6, split squat 0.84, core holds (16) | Dip ladder never falls | App's choice for the pike, bench dip and core holds. Vural 2023 measured inverted rows at 0.69 to 0.73 (body near flat; 0.58 at 20.8°), and Arakawa 2025's front foot carries 0.55 to 0.64 at the bottom of a split squat (arithmetic on its table): since 2026-12-16 those two take 0.7 and 0.6 (above) |
  | 12 | Meal ranges and the 400 to 650 default (17) | The default is a range | App's choice. Urban 2016 and Roberts 2018 measured whole restaurant meals above it |
  | 13 | Calendar: RPE 6 default, full at 75, 60 × 7 and 30 min (20) | Shades in [0, 1] | App's choice |
  | 14 | Exercises in each preset (22) | Sessions a week per muscle | Partly: Ramos-Campo 2024 finds split or full body equal at equal volume; the lists are the app's choice |
  | 15 | Train at home's 2 days (23) | 2 days within twice-a-week spacing | Sourced: Garber 2011 (ACSM), "A rest of ≥48 h between sessions for any single muscle group is recommended" |
  | 16 | Train at home's 3 × 30 s holds (23) | The suggestion's shape | App's choice |
  | 17 | Learn in this order, past the push-up (27) | Ladders never fall in load | Partly: McKenzie 2022 puts the bench dip before the bar dip; the rest is common coaching order |

- **What Lean cannot prove.** A theorem shows the app computes what the rule says, the rule's bounds hold, its inverses round-trip and its thresholds leave no gap; it never shows that 14 days, 30 ml per kg or a 0.5 load factor is right for a person. That part is a source's, or stays the app's choice as the table says. The proofs are over the rationals and reals; the app computes in doubles, so floating-point error is outside them, as are the numeric values of section 6's back-in table, which take a logarithm.

## Consequences

- A change to a constant in `Constants.lean` or in the Dart code fails the tie test until the other side and the proofs agree, and a change to a proof fails the `Proofs` job until it checks.
- Past bodyweight sets are re-read at the new default factors, since a set stores body weight and not the factor: a pistol squat's estimated 1RM rises about 18%, a dip's about 1%, a push-up's falls about 1.5% and a decline push-up's 4%; since 2026-12-16 an inverted row's rises 40% and a Bulgarian split squat's falls about 29%. A factor the lifter set on the exercise is kept.
- `flutter/test/engine/catalog_test.dart` lets the seven changed factors differ from Kotlin's `Load.kt`; every other factor still matches.
- Writing the proofs turned up five places where `docs/formulas.md` and the Dart code disagreed; the doc now follows the code ("Proofs", in `docs/formulas.md`). The Untrained level itself is unbounded (28 days gives 2) and only the muscle map clamps it.
- Eric made the inverted row 0.5 to 0.7 and the Bulgarian split squat 0.84 to 0.6 on 2026-12-16, knowing neither study measured the app's exact move: the row's share depends on body angle, and the split squat figure is the front leg's force only.
