# 53. Home's Past year shades each day by its minutes of lifting, stretching or cardio

Status: Accepted. Changes the Flutter port's Past year card on purpose (Eric, 2026-12-14); the Kotlin app has no such card. ADR 63 keeps the switch's choice across restarts.

## Context

The Past year card (`flutter/lib/home/year_chart.dart`) filled each day by its done sets, in four steps of the accent, so stretching and cardio never showed and a short heavy workout looked like a long one. Eric asked that a day's shade say how long it trained, with a switch between lifting, stretching, cardio and all three, each in its own colors, and that the shades mean the same time all year.

## Decision

- **A day's minutes.** `dailySeconds` (`flutter/lib/home/year_activity.dart`) adds up each activity on the day it began:
  - **Lifting:** a workout's `duration_sec`, from start to end; the open workout until now. A workout without a clock (top sets, quick log) and one-off sets count `minutesPerSet` = 3 minutes for each done set (grouped sets by their count), because their `duration_sec` is not a time the lifter spent. Three minutes is a set and its rest averaged over a GZCLP day: 5 T1 sets at 180 s rest, 3 T2 at 120 s and 3 T3 at 60 s, each about 45 s of lifting, average 2.9 minutes.
  - **Stretching:** the routine's `duration_sec`, on the day of its start (`at`, when it was finished, less its duration). History still files it under `at`'s day, so only a routine across midnight lands on different days.
  - **Cardio:** the activity's `duration_sec`; the one under way until now.
  - **All:** the three added up.
  A view rounds the day's seconds to whole minutes, at least 1 for any time, and the shade and the spoken minutes both come from that number.
- **Five shades at fixed minutes.** A day under 15 minutes takes the faintest, then 15, 30, 60 and 90 minutes or more each start one deeper (`yearMinutes`, `yearStep`). Fixed bounds keep a shade meaning the same time all year and in every view. The bounds roughly double: a short routine (under 15), a long one or a short run (15 to 30), a workout or a long run (30 to 60), a full GZCLP day (60 to 90), and a day of more than one (90 on). One set of bounds serves all four views, so a 10 minute stretch is faint even in its own view; per-view bounds would make a stretch look as deep as a workout.
- **Colors.** `Palette.year` (`flutter/lib/ui/theme.dart`, `yearShades`) gives each view five shades over the empty cell (`fill` over `elevated`). Lifting ends on the accent; Stretch (pink, Oklch hue 350), Cardio (orange, 55) and All (green, 150) end on their hue at the accent's Oklch lightness and chroma, so the four deepest shades weigh the same. Pink and orange are the hues History already marks stretching and cardio with; green is the usual activity color. A view whose hue lies within 30 degrees of the accent's takes the first of blue (255), violet (300) and teal (200) that is 30 degrees clear of the accent and the other three (`spareHues`): on the Pink tint Stretch turns blue, on Orange Cardio does, on Green All does. Every other tint keeps the four hues. Shade i of 5 is the empty cell blended toward that end until its contrast with the empty cell reaches the end's contrast to the power i / 5, so each shade is the same step deeper on every scale. `flutter/test/ui/contrast_test.dart` holds, in all 14 palettes: each shade at least 1.3:1 from the one before (the empty cell before the first), the deepest at least 4:1 from the empty cell, and the four deepest at least 25 degrees of hue apart (30 less gamut clipping). Measured, the first shades are 1.33 to 1.45:1 and the deepest 4.17 to 5.93:1.
- **The switch.** A `Segmented` over the chart, the Muscles card's control, labelled Lifting, Stretch, Cardio, All: Eric's Workouts, Stretching, Cardio, All are cut at 320 dp (each of four cells gives 62 dp, and "Stretching" needs 70 at its 100% size), so the lead chose the shorter words (#181). A screen reader hears Lifting workouts, Stretching, Cardio, All activity (`Segmented.said`). Like the Muscles card, the choice is the card's state with an `initial` view: it lasts while the app runs, through tab switches and log changes, not across a restart. There is no `pager`, so a sideways swipe on the chart still scrolls the year.
- **The key.** Under the chart, "Less", a cell of each shade from empty to deepest, and "More"; a screen reader hears "Less to More: under 15 minutes to 90 minutes or more".
- **TalkBack.** Each day up to today is its own node, in date order: "Tuesday 12 March, 45 minutes of stretching", "no stretching" on an empty day, and "today" on today. The card says "Past year: N days with a workout" (with stretching, cardio, activity).

## Consequences

- A clockless workout's minutes are an estimate, so a top-sets day of 6 sets reads 18 minutes however long it took.
- On the Pink, Orange and Green tints one view is blue instead of its usual hue, so its color differs between tints.
- All is the sum, not the day's main activity. Coloring each All cell by its biggest share would show what kind of day it was, at the cost of a key per hue; Eric asked for the sum.

## Code paths

- `flutter/lib/home/year_activity.dart`
- `flutter/lib/home/year_chart.dart`
- `flutter/lib/home/home_screen.dart`
- `flutter/lib/ui/theme.dart`
- `flutter/lib/ui/components.dart` (`Segmented.said`)
- `flutter/test/home/year_activity_test.dart`
- `flutter/test/home/year_chart_test.dart`
- `flutter/test/home/home_golden_test.dart`
- `flutter/test/ui/contrast_test.dart`
