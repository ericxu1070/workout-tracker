# 52. Logged water pours into the day's ring, and a meal's photos follow the finger

Status: Accepted. Brings back, in the Flutter port, two things Eric used in the Kotlin app (2026-12-14). ADR 63 amends the cup: it rests empty, and fills and drains with each log.

## Context

Eric asked for two things he remembered from the app: the meal page swiping, and blue particles flying into the water ring when water is logged.

- The Kotlin Food tab never swiped between days. Its one swipe is the meal sheet's photos: a `HorizontalPager` that follows the finger and settles on a spring (`ui/Food.kt` `MealSheet`). The Flutter meal sheet turned a photo only on a fling, as a cut with no motion, so a slow drag did nothing.
- The particles were Loaded motion's water pour (#80, `ui/Water.kt` `Pour` and `pourStream`), cut with all of Loaded in #227. While Loaded was on, logging water sent ten drops from the cup's base into the day's ring, the ring waited for them, surged to its new length and rang out at the goal, and the cup drained and filled again. DESIGN rule 3 says the app carries no decorative motion; this effect is the exception, at Eric's request.

## Decision

- The meal sheet lays the shown photo and, while one is being dragged in, its neighbor side by side, a page and `Space.lg` apart, as `HorizontalPager` does with `pageSpacing`. One unbounded controller holds how far the pages have moved, in pages. A drag moves them under the finger. Letting go settles on `Motion.pages` toward the next photo after a fling, else toward the nearer one. The chevrons settle the same way. With Remove animations the photo cuts. A `PageView` is not used because it needs a fixed height, and the sheet's photos differ in height and sit in a scroll.
- The pour is always on, since Loaded no longer exists. One `AnimationController` per burst runs a 1,030 ms timeline (`Pour`, `flutter/lib/water/water_screen.dart`): the drops fall over `Motion.pour` (620 ms), along Kotlin's curve and sizes; the ring holds its length until `Motion.pourLand` (330 ms), then moves to the new one on `Motion.land` (damping 0.6, stiffness 500); a reached goal sends a ring out over `Motion.pourGoal` (700 ms). A second log restarts the drops. A total that changes with no log (Undo, another day) moves the ring on the same spring with no drops.
- The drops and the goal's ring are one `CustomPainter` over the cup and the ring's card, so the card does not clip them. The day ring's own painter reads its length from the same controller. Each painter has its own `RepaintBoundary` and repaints from the controller: no widget rebuilds during a burst. The drops' ends are read from the cup's and the ring's boxes when a log starts.
- The cup does not drain: it stays full, as it rests in the port today. Only the drops, the ring and the goal's ring come back.
- With Remove animations nothing falls, no ticker starts, and the ring shows the new total at once.
- `pour_bench_test` checks that every frame of a pour after the one the log lands in builds and paints in under 8 ms on CI, at its best of ten runs, as `track_bench_test` does (ADR 44). The frame the log lands in rebuilds the page for the new entry, with or without the pour.

## Consequences

- A slow drag that ends past half a photo turns the page; before, it did nothing.
- The Undo row now moves the ring on the land spring rather than the 200 ms ease.

## Code paths

- `flutter/lib/food_ui/meal_sheet.dart`
- `flutter/lib/water/water_screen.dart`
- `flutter/lib/ui/theme.dart`
- `flutter/test/food_ui/food_test.dart`
- `flutter/test/water/pour_test.dart`
- `flutter/test/water/pour_bench_test.dart`
