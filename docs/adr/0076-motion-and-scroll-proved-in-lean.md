# 76. Animation timing and scroll physics are proved in Lean and replayed against Flutter

Status: Accepted. Flutter port. The six findings below were fixed in Dart at their roots (lead 2026-12-16); each finding test now runs and fails on the code before its fix, and the Lean models state the fixed behavior.

## Context

ADR 73 left frame timing and Flutter's scroll physics out of scope. On 2026-12-16 Eric asked for Lean on "font measurement, rounding error, animation timing, and scroll physics"; this ADR covers the last two (W9-M keeps the first two). The app's motion is the `Motion` table in `ui/theme.dart`: Flutter springs (`SpringSimulation`), Bezier curves (`Cubic`), `Interval` staggers, the thumb's own spring step (`ui/thumb.dart`), and the page physics (`SpringPages`). Springs and curves are transcendental, so a model over the rationals is not enough: the spring proofs run over the reals with a verified interval evaluator.

## Decision

- **Models and theorems.** `proofs/RepsilonProofs/Motion/` (`SpringModel`, `Curves`, `Staggers`, `Thumb`, `Enclose`, `Springs`, `Rest`, `Cases`) and `proofs/RepsilonProofs/Scroll/` (`PagePhysics`, `Settle`, `Clamping`): 199 theorems, no `sorry`, no axiom beyond `propext`, `Classical.choice` and `Quot.sound` (checked over all 787 constants of these modules), no `native_decide`. `Motion/Cases.lean` writes `proofs/vectors/motion_*.json` through `proofs/Vectors.lean`.
- **How Flutter's doubles are stated.** Each spring is stated with Flutter's double coefficients taken as exact rationals (mass, stiffness, the rounded damping, `c² - 4mk` and the roots), and its regime is the sign of that rational, as `SpringSimulation` picks it. `Enclose.lean` gives proved enclosures of `exp`, `sin` and `cos` over rational boxes (Taylor bounds from Mathlib, range reduction with π known to 10⁻²⁰, outward rounding to 2⁻⁶⁴), and `Roots.box_has` proves that a spring's exact position and velocity lie in the computed box in all three regimes. One step is a hypothesis, not a proof: Flutter's double evaluation lies within `Roots.floatSlack` of the exact value, `2⁻⁴⁶ (|end| + |c₁| + |c₂| + |d|)` for the position. The replay checks the hypothesis on every sample it runs.
- **Ties** are as in ADR 73: V (Lean cases fed to the real code), C (values checked both ways between the Lean file and the code), E (a property test over the range). Each was broken on purpose, failed, and was reverted:

  | Area | Claims | Proved or model only | Hypothesis | Tie | Flipped | The tie's failure |
  |---|---|---|---|---|---|---|
  | Curves (`Motion.sheetEase`, `overshoot`, `trackFall`, `easeOutQuart`, `standard`, `rippleEase`, `Interval`, flipped curves) | Flutter's bisection is monotone and lands within 1/1000 of the exact curve; `overshoot` peaks at 123201/112225 (about 1.098); a rising curve stays in [0, 1]; an `Interval` never falls, is 0 at its begin and 1 at its end; the grow clamp is 1.15 | Proved over ℚ, the bisection as Flutter runs it | None: the bisection's arithmetic is exact in ℚ and the replay matches to 10⁻¹² | C: control points and the grow clamp; V: 6 curves × 257 points, plain and flipped | `sheetEase` 0.32 to 0.33 | `at location ['sheetEase'][0] is <0.32> instead of <0.33>` |
  | Staggers (`app/track_menu.dart` rings and falls, the water pour, sheet, undo, disclose and digit intervals, the route fade) | The tap plan lasts 510 ms and the bloom plan 220; every ring is out when its plan ends; every fall ends with the 200 ms close; every interval sits inside its controller; a pour ends within its run; the cup stays in [0, 1] and ends empty | Proved | None | C: spans parsed from `track_menu.dart`, durations from `Motion`, the player and route literals | `_tap` ring `at: 170` to `180` | `[50, 340, 110, 340, 180, 340]` expected, `170` found |
  | Springs (all 14: `highlight`, `follow`, `lift`, `swell`, `appear`, `zoom`, `pages`, `land`, `sheetSettle`, `magnify`, `bloom`, `collapse`, `SwipeToDelete.spring`, Flutter's default scroll spring) | Each runs the regime its rounded damping picks (`highlight`, `swell` and `zoom` round just past critical and run overdamped, within 10⁻⁶ of the exact critical curve); restarted each frame a spring follows one curve; nine never overshoot from rest, five overshoot by exactly their swing (land 9.47 to 9.48%, bloom 8.35 to 8.36%, follow 4.59 to 4.60%, magnify 1.99 to 2.00%, pages 0.152 to 0.153%); each is done (`isDone`, 10⁻³) from a proved time on (`settleBoundMs`, highlight 453 ms to the scroll default 1,063 ms); a `SpringCurve` ends within its proved jump of 1 | Proved over ℝ | `Roots.floatSlack`: Flutter's doubles lie within 2⁻⁴⁶ of the exact formula, scaled by its terms | C: every coefficient and regime; V: 8,680 samples of `SpringSimulation.x` and `dx` inside Lean's boxes plus slack; E: `isDone` at every ms from each proved time to 3 s later, the overshoots against the proved swings, the near-critical three against the exact curve, the curve jumps | `Motion.pages` stiffness 1500 to 1400 | damping `<67.349...>` expected, `<69.713...>` found; the boxes and the settle times fail too |
  | Thumb (`ThumbMotion`, `springStep`) | A substep is the linear map Lean states; for stiffness up to 1,600, damping up to 80 and a substep up to 1/80 s both roots lie inside the unit disc, so the step never blows up; `_tick` clamps a frame to 1/20 s, four substeps of at most 1/80 s; frames to rest as counted | Stability proved; frames to rest from the model | Double rounding of four substeps (replay to 10⁻⁹) | C: the four thumb springs and `_tick`'s 1/20 s clamp against the proved substep; V: 540 steps, 60 counts to rest (frames of 1/144 to 1/20 s) through the real `ThumbMotion` | four substeps to three | `-0.026823547342909038 (±1e-9)` expected, `-0.02623562198810199` found; rest on frame 55 expected |
  | Reduced motion (`Motion.of`) | Every `Motion` use outside `Motion.of` is reviewed: guarded, a share of a guarded duration, or scroll physics | Not a Lean claim: a source scan | None | E: the scan lists each use and the reviewed table must match it | `app/pages.dart` `Motion.of(context, Motion.rippleIn)` to `Motion.rippleIn` | `has extra map key 'app/pages.dart rippleIn'` |
  | Page let-go (`SpringPages`, which snaps its pages itself, over the platform's clamping parent) | The target is a page in range, at most one page from the let-go; a still let-go snaps to the nearest page; a fling never lands behind where it let go; out of range springs back to the edge | Proved over ℚ, with Flutter's tolerances and round-half-away | None: the cases are exact in doubles | V: 2,592 let-gos (2 widths × 4 page counts × 12 positions × 9 speeds × 3 densities), the target and the spring kind; `SpringPages` uses `Motion.pages` | `SpringPages.spring` to `Motion.land` | `same instance as SpringDescription(... stiffness: 1500.0 ...)` expected, `stiffness: 500.0` found |
  | Sheet and swipe settles (`Motion.sheetSettle`, `SwipeToDelete.spring`, the undo bar) | Both are critical at rate 20; a critical spring crosses its end at most once, and only when flung past it faster than its rate times its distance; it passes by at most `\|v - r d\| / (-r e)` and comes to rest; the undo bar never rises past its place | Proved over ℝ | None | V: 55 let-gos, bracketing the crossing speed at ±5%; E: undo drags, swipe rest within 1.5 s | `sheetSettle` stiffness 400 to 450 | `down 0.05 speed -1.05`: `<true>` expected, `<false>` found |
  | Desk fling (`ClampingScrollSimulation`) | Stays between start and end, never turns back, slows down, ends where it said; the clamped position stays in range | Proved over ℝ | None | E: the same properties on Flutter's simulation | (no app value to flip: the desk uses Flutter's physics unchanged) | |

- **Model only.** The page let-go cases bind Flutter's `PageScrollPhysics` over `SpringPages` as the test builds the chain; they do not read the `physics:` argument at `account/gym_pass_ui.dart` and `history/history_screen.dart`. The thumb's momentum mode (its `tanh` stretch) is not modeled. The + menu's frame-stepped springs (`_Aimed`) are replayed by stepping a `SpringSimulation` as `_Aimed` does, not through the private class.
- **CI.** As in ADR 73: `ci.yml` runs the replays, `proofs.yml` builds the proofs, audits axioms and fails if the regenerated vectors differ.

## Consequences

- A change to a tied duration, curve, spring or page rule fails its replay until the Lean model, its proofs and the regenerated vectors agree.
- Six claims did not hold. Each is fixed in Dart only; Kotlin keeps its own motion:
  - **M1, fixed.** `Motion.pagesCurve` stopped its spring at `pagesSettle` (200 ms) while the pages spring is done only from 320 ms on, so the curve ended at 1.00136 and jumped back to 1 on its last frame (`pages_spring_is_more_than_a_thousandth_past_one_at_200_ms`). `SpringCurve` now divides the spring by its value at the settle time, so every curve lands on exactly 1 (`every_spring_curve_ends_on_one`); the divisor lies within 22, 16 and 0.8 ten-thousandths of 1 for pages, land and follow. `springs_test.dart`.
  - **M2, fixed.** A sheet flicked up faster than 20 heights a second per height down sprang past open, by up to `\|v + 20 d\| / (20 e)` (`a_sheet_springs_past_open_only_when_flicked_up_hard`, still true of the bare spring). A sheet that springs back to open now starts at `landingSpeed`: its let-go speed, cut so a critical spring heads only toward its end and never passes it (`a_landing_spring_never_passes_its_end`, `a_landing_spring_never_heads_away`), so it neither passes open nor rises past where it was let go (`a_let_go_sheet_never_passes_open_or_rises`). The cut speed makes Flutter's second coefficient exactly 0, the same product it computes. A sheet that closes keeps its speed. `settle_test.dart` drags and flicks the real `Sheet`.
  - **M3, fixed.** A hard fling onto the last page asked its spring for pixels past the edge (720.75 for a 720 maximum from 700 at 2,000 px/s), which the clamping parent stopped dead. `SpringPages` now snaps its pages itself (its page views set `pageSnapping: false`, checked by a scan), and a let-go aimed at the first or last page lands on `Motion.pagesEdge` (stiffness 1,600, exactly critical at rate 40) at its `landingSpeed` (`a_fling_onto_an_edge_page_lands_without_passing_it`). The page vectors name these `land`; every in-range let-go stays inside the scroll range for 2 s. `page_physics_test.dart`.
  - **M4, fixed.** The desktop dashboard's tab thumb and lift read their durations through `Motion.of`, and the library figure's zoom lands at once when `Motion.on` is false. `reduced_motion_test.dart` lists no finding; `dashboard_test.dart` and `figure_well_test.dart` check the behavior.
  - **M5, fixed.** `follow`, `land`, `magnify` and `bloom` pass `isDone` once, then leave it as they swing back. The + menu's `_Aimed` stopped `magnify` and `bloom` at the first pass, 148 and 169 ms early. It now stops when `springRests`: the spring's energy `k x² + m v²` is below both `k tol²` and `m tol²`. A damped spring never gains energy (`a_damped_spring_never_gains_energy`, from its equation of motion, `a_spring_moves_as_its_equation_says`), so from then on it stays within the tolerance (`a_spring_at_rest_stays_done`). `springs_test.dart` steps the three + menu springs as `_Aimed` does and checks they stay done after the stop.
  - **M6, fixed.** `Motion.highlight`'s doc, `ui/step_pill.dart` and `DESIGN.md` rule 3 said about 210 ms with no overshoot; they now say it is 98% of the way in about 210 ms and settled in about 450 ms.
- `landingSpeed`'s and `springRests`' Lean statements assume mass 1 and the roots Flutter computes; every spring here has mass 1.

## Code paths

- `proofs/RepsilonProofs/Motion/`
- `proofs/RepsilonProofs/Scroll/PagePhysics.lean`
- `proofs/RepsilonProofs/Scroll/Settle.lean`
- `proofs/RepsilonProofs/Scroll/Clamping.lean`
- `proofs/Vectors.lean`
- `proofs/vectors/motion_curves.json`
- `proofs/vectors/motion_pages.json`
- `proofs/vectors/motion_thumb.json`
- `proofs/vectors/motion_springs.json`
- `proofs/vectors/motion_settle.json`
- `flutter/lib/ui/theme.dart`
- `flutter/lib/ui/thumb.dart`
- `flutter/lib/ui/components.dart`
- `flutter/lib/app/track_menu.dart`
- `flutter/test/proofs/motion/`
- `flutter/lib/ui/sheets.dart`
- `flutter/lib/ui/step_pill.dart`
- `flutter/lib/account/gym_pass_ui.dart`
- `flutter/lib/history/history_screen.dart`
- `flutter/lib/desktop/dashboard.dart`
- `flutter/lib/exercises/library.dart`
- `DESIGN.md`
