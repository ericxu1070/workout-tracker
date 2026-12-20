# 43. Flutter pages run under their top and bottom controls

Status: Accepted

## Context

After using the Flutter debug app, Eric asked that every page read as one surface that fills the screen, top and bottom (2026-12-13). Scrolling showed a hard edge under the pinned search and filters on Exercises, under the fixed Week, Month, All switch on Progress, and a hairline over an opaque band above every bottom bar ("Log weight", "End workout", "Take photo"). He also asked for Progress's title to scroll away while the switch stays at the top as see-through glass, and for the segmented thumb to follow a swipe of the pages as it does in the Kotlin app.

## Decision

- `BottomBar` floats. `OverBottom` (`flutter/lib/ui/components.dart`) lays a page's body full height and its bottom controls over the body's end, measures them (`Measured`) and hands their height to the body, which pads its end by it so the last row scrolls clear. The bar has no hairline: its pills sit on the page color, which fades in over 36 dp above them from clear, so rows pass under with no edge. `PageFrame` and `WorkoutPage` use it, and so do Exercises and Stretching, which lay their own lists; the undo bar rides above the pills in the same floating column, so ADR 40's guarantee holds (it covers nothing, and nothing covers its buttons).
- Pinned top controls sit on the page color and fade out over 16 dp below themselves, outside their own height (`ScrollEdge`): at rest the fade lies over the gap below them and shows nothing.
- Progress (`HistoryScreen`): the pages run to the top of the screen under the header. The title scrolls away with the shown page, blended between two pages through a swipe so the header never jumps, and the switch stays 16 dp below the status bar on the page color, fading out below itself like any pinned control (`ScrollEdge`), under the status bar's own page color (`StatusEdge`). It was on the tab bar's see-through glass until the playtest of 2026-12-16 found the title sliding under the clock and content showing through the switch; Account gained the same `StatusEdge`, and `status_edge_test` checks the status strip on every tab at every scroll.
- `Segmented` and `ThumbRow` take the pages' `PageController`. While a finger swipes the pages the thumb chases the page position on Kotlin's follow spring (stiffness 1600, damping 0.7), stretching with its speed, and lands on the settled page with a small overshoot (under 10% of a segment). A tap still glides there on the critically damped highlight spring (DESIGN rule 3), as in Kotlin. With Remove animations the thumb sits on the page position: no overshoot, no stretch. The tab bar and every other segmented control share the same `ThumbMotion`.

## Inline titles on scrolling pages (2026-12-20)

- Each page declares one `PageTitle` among its `PageFrame` children. Both the large heading and the inline bar read that declaration. The bar gets the current name on every rebuild, even if the list discarded the heading before a ladder tap, day rename or photo group change.
- Only the threshold is measured and saved. A second `PageStorageBucket` in the route keeps it under the same key path as the scroll offset. This lets a rebuilt page show its bar from the first frame without saving a stale title or Back callback.
- Kotlin's `Frame` uses the solid bar and 1 dp separator outside Liquid Glass. The Flutter port uses that version for `shell.inline-title`. The fixed filters and switches on Exercises and Progress keep their existing scroll edge.
- The bar overlays the list. A sliver reports the space it can cover to Flutter's viewport without taking any scroll extent. Otherwise revealing a focused control aligns it under Back. Both lazy pages and the workout's eager column use the same viewport.
- Compose's default fades use a critically damped spring of stiffness 400, the same spring as `Motion.lift`. The bar follows it until the opacity is within 0.01 of its target. Remove animations skips the spring.
- `flutter/test/ui/shell_bar_test.dart` checks the threshold, fade, Back handoff, scroll restoration and the space for revealed controls in `flutter/lib/ui/components/page_frame.dart`.

## Consequences

- A page that adds bottom controls passes them as the frame's `bottom` (or uses `OverBottom`) and pads its list by the height it is given.
- The pinned Progress switch has no glass and no shadow: it reads like Exercises' pinned filters.
- `NavRow`, when History is pushed with a back button, scrolls away with the title; Back still works.
