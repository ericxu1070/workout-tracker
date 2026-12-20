# 63. The water cup rests empty, fills and drains as it pours, and the Past year view is kept

Status: Accepted. Amends ADR 52 (the cup) and ADR 53 (the switch) on purpose (Eric, 2026-12-14).

## Context

ADR 52 brought back Loaded's pour, its drops, ring surge and goal ring, but left the cup standing full, so nothing showed the water leaving it. In the Kotlin app before #227 (`ui/Water.kt` `pourOut` at `90eb93a3^`) a log drained the cup into the ring over 420 ms on EaseOutQuart and filled it again on a spring. Eric asked for the drain, then, after seeing the stills, that the cup start empty rather than full (2026-12-14).

ADR 53 kept the Past year card's Lifting, Stretch, Cardio, All choice only while the app ran. Eric asked that it survive a restart.

## Decision

- **The cup rests empty.** Only its outline and the empty fill show until water is logged or poured.
- **Log fills, then drains.** The Log pill and a tap on the cup fill it from where it stands to full over `Motion.cupFill` (200 ms), then empty it over `Motion.drain` (420 ms), both on `Motion.easeOutQuart`. A pour of 10% or more is already filled by the finger, so it empties from that level at once. One `Simulation` (`_FillDrain`, `flutter/lib/water/water_screen.dart`) runs both legs on the cup's controller, so the drain starts on the frame the fill ends, not a frame later. A pour under 10% drains back to empty over 320 ms.
- **Timed with the pour.** `Pour.burst` takes a lead: the drops start when the drain does, 200 ms after a pill or tap log and at once after a pour, and the ring keeps waiting `Motion.pourLand` after the drops start. A log during a fill or drain starts again from the cup's current level.
- **No rebuilds.** `CupPainter` reads the level and the wave's phase as it paints and repaints from their controllers, behind its own `RepaintBoundary`, so a pour still rebuilds no widget after the frame the log lands in (ADR 52).
- **Remove animations.** The cup stays empty: no fill, no drain, no ticker; the ring shows the new total at once.
- **The size slider does not preview the fill.** The vessel's outline already morphs with the size, and a preview would need a fill and drain of its own on each drag.
- **The year view is a setting.** The chosen view is kept in `Prefs.yearView` as the view's name under `year_view`, a key only the Flutter app writes, like `quick_log` (ADR 56). Home reads it at launch as the card's `initial`; an unknown name reads as Lifting. Choosing a view writes it at once and does not rebuild the app. It is never written to the log. The Muscles card's choice still lasts only for the app run.

## Consequences

- A log now takes 200 ms longer to reach the ring (530 ms from the tap instead of 330 ms), because the drops wait for the cup to fill.
- `pour_bench_test` covers the fill and drain in its 66 frames; on the host every frame after the one the log lands in builds and paints in about 2 ms.

## Code paths

- `flutter/lib/water/water_screen.dart`
- `flutter/lib/ui/theme.dart`
- `flutter/lib/home/year_chart.dart`
- `flutter/lib/home/home_screen.dart`
- `flutter/lib/settings/prefs.dart`
- `flutter/lib/main.dart`
- `flutter/test/water/pour_test.dart`
- `flutter/test/water/water_test.dart`
- `flutter/test/settings_ui/setup_test.dart`
