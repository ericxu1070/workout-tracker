# 97. Programs by level: the Basic beginner routine and 5/3/1, and the picker shows the cycle

Status: Accepted. Flutter port (W13-F, Eric 2026-12-17 and 2026-12-18). Builds on ADR 78's setup, ADR 82's builder and ADR 85's rule against explainer text.

## Context

Your plan suggested one program per goal and time, the same for every level. Eric asked that a Noob get beginner programs where they are good, that 5/3/1 be offered where the research supports it, that Stronger with Less time be GZCLP twice a week, and that every program stay reachable from every level. The program picker showed one figure per workout with no sense of the week, and "Start first workout" wrapped on Your plan's bar at 360 dp.

## Decision

- **Two programs with rules of their own.** The r/Fitness Basic beginner routine (`bbr`) and Wendler's 5/3/1, as First Set Last (`wendler`) and Boring But Big (`wendler_bbb`), are presets whose slots carry a rule (`LinearPlan`, `MaxPlan`) on the `custom` tier. Their state lives in the custom map the fold already keeps: a BBR lift under its `3x5` scheme, a 5/3/1 lift's training max under the scheme `tm`, which no wave or built rule can name. So their lines are `progression` lines of the existing shape, Kotlin folds them to the same state, and no line written before reads differently. The numbers are `docs/formulas.md` section 31.
- **One training max per lift.** A 5/3/1 top set and its First Set Last or Boring But Big sets all read the lift's one training max, so switching between the two 5/3/1 presets keeps it. Only the top set moves it. The supplemental sets are `cycle` sets of the same lift and write no line. A 5/3/1 lift starts from a typed 5RM, else from the 5RM its latest set of 5 or more estimates, else light; nothing asks for a max before the first workout.
- **No share under the bar.** A 5/3/1 weight is its percent of the training max, never under the empty bar (45 lb, `Wendler.bar`): a light start's First Set Last would otherwise ask for 35 lb on a barbell. Where a lift is in a workout twice, Your plan names each row's sets ("1×5+", "5×5").
- **A preset's ruled slots are kept.** Change workouts in Settings and a copy into the builder treat a rule's slot as GZCLP treats T1 and T2: the days keep it, only the other exercises change (`Slot.fixed`). A copy into a program of the user's own drops the rules, as a GZCLP copy drops its tiers, and keeps each exercise once a day.
- **The plan by level.** `planFor` takes the level and the place. The table is the research's (`specs/research-programs-by-level.md` section 2) fitted to W12-C's time spans and minutes; each cell is in `docs/formulas.md` section 28. At a place that cannot run a barbell program as written, it becomes the Basic beginner routine where there is a barbell and full body where there is none. The research's section 4 names bodyweight and dumbbell routines the app has no preset for; Full body fitted to the gear stands in for them.
- **Every program, every level.** See other programs lists every preset once and Build your own, for every level, with no warning text (ADR 85). A program picked there runs at the days that fit the time.
- **The picker shows the cycle.** Each program row shows one figure per workout of its cycle, a light line after every week's workouts, and, where the cycle ends mid-week, the cycle continued greyed to the end of that week (`cycleFigures`). The same `DayStrip` draws setup's rows, See other programs, Settings > Program and the builder's presets. A figure's grey half is a half the workout does not train, which is why Upper, lower's lower days looked grey; a continued figure is the whole figure faded, its trained half grey too.
- **A bar's labels stay whole.** Where an equal half would wrap a label of `BottomBar` but both labels fit side by side, the width is shared in proportion to each label plus its pill's padding, so the short label keeps its word whole too. Where they do not fit, the bar stacks as before (the Lean `Font` model's rule).

## Consequences

- The Kotlin app reads the new presets' sessions as sessions of an unknown program and drops them; their `progression` lines fold the same (trap log `the_beginner_routine_and_531_keep_their_weights_on_custom_tier_lines`).
- 5/3/1's first two work sets of each week are not logged sets: the app logs one weight a slot.
- Weights stay whole 5 lb, so the Basic beginner routine's upper lifts add 5 lb a workout, its source's fallback without small plates.

## Code paths

- `flutter/lib/engine/program.dart` (`LinearPlan`, `MaxPlan`, `Linear`, `Wendler`), `flutter/lib/engine/programs.dart` (`Slot.fixed`, the presets)
- `flutter/lib/log/app_state.dart` (`slots`, `exercise`), `flutter/lib/log/commands.dart` (`_progressions`, `startingWeight`, `editWeight`, `fromFiveRm`, `lightWeight`, `dayList`, `copySplit`)
- `flutter/lib/onboarding/onboarding.dart` (`planFor`, `runsAt`, `otherProgram`), `flutter/lib/onboarding/onboarding_screen.dart` (`_plan`, `_perWeek`)
- `flutter/lib/settings_ui/rows.dart` (`cycleFigures`, `DayStrip`), `flutter/lib/ui/components.dart` (`BottomBar`)
