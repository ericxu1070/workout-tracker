# 21. The segmented switch and tab bar behave like iOS's UISegmentedControl

Status: Accepted

## Context

The tab bar and every page switch are one segmented control with a sliding pill (the thumb). Users know the iOS control, so it copies that control's feel, and pages beside it must follow without fighting the finger.

## Decision

- Look: the thumb is a neutral pill one shade off the track, with a bolder label, so selection is not color alone; it turns to clear glass while held, over a glass-pane track when there is a backdrop. Lifted, it grows mostly taller (36 dp in a bar 4 dp taller each side), so it contrasts with the bar rather than looking like a bigger copy. The bar is its own layer behind the segments, so a clipping bar never clips the lifted thumb, and the header is drawn over the pages for the same reason. The thumb draws its own labels clipped to its pill, so each label turns as its edge crosses; the bar's labels give way under the resting pill.
- Taps: a segment is chosen as the finger lands, so a page shows a whole tap sooner; the later click is a no-op. The page changes on the next frame and only the thumb animates. A tap only slides the resting pill: nothing lifts, swells or clears. Segment buttons have no press fill; the sliding pill is the whole response.
- Drags: only a finger landing on the thumb holds or drags it; on the pill it holds after a drag or long press, in the margin only after a drag. If released without dragging, or the finger is taken, it stays held until the finger lifts. While dragging, the thumb follows the finger and the pages snap to the segment under it, as UISegmentedControl allows.
- Motion: the thumb's target is the finger while dragging, the pager position while swiping, else the destination page, so after a tap or fling it leads the pages. Its spring is stiff and lightly underdamped (stiffness 1600, damping 0.7: about 35 ms behind a finger, a small overshoot); a tap glides with stiffness 800 to within 2% at about 200 ms. At the end segments the overshoot is clamped to the bar. The tests require a glide, not a snap: no frame moves further than a four-tab glide at its fastest.
- Pages: a programmatic move never fights a scroll under way. An overlay held over a page dims and holds the header too, and header taps go only to the overlay that asked; a handler is cleared only if it is still its own.
- Tab bar: a tab's width is the window less margins and padding over five tabs, and its label keeps an inset because the pill's rounded ends would cut its corners (both drawn copies must fit; a label laid out too narrow was clipped to "Upcomin"). End tabs keep the 16 dp screen gutter. The label scales with its width, floored at 10 sp at 100% font scale. While the keyboard is up the bar steps aside and pages drop the space they keep for it; that space is read where it pads, at layout, so raising the keyboard recomposes no tab.
- The desktop's switch copies this: floating segments are equal width, inline ones fit their labels, and only a press on the pill holds it.

## Consequences

The thumb's springs and thresholds are pinned by frame-by-frame tests; changing them changes the feel users compare to iOS.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Pages.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Thumb.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/ThumbTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SwipePagesTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/TabBarPillTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/TabLabelScaleTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/TabSpeedTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/ThumbPressTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/ThumbTapTest.kt`
- `desktop/src/Segmented.qml`
