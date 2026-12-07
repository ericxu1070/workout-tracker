# 22. Navigation is a back stack of pages that zoom from the row that opened them

Status: Accepted

## Context

Tabs stay composed, and pages are pushed over them. A page opened from a row zooms out of that row and shrinks back into it, following the finger during a Back swipe, as iOS does.

## Decision

- Routing: the screens under the current route are remembered in order, so Back returns to each in turn rather than jumping to the tab. A split's settings page is kept apart from the route's argument so leaving it never changes what the sliding split screen shows. The exercise list's state lives above the stack, which drops the tabs while a page is pushed, so back from an exercise lands on the row it came from. The Back handler's condition is read in its own scope so a tab switch does not recompose every screen; a pushed page's pop belongs to the `BackStack` so it tracks the finger.
- Zoom: a tapped row arms the page it opens and the push claims it; a push that no row armed, at that depth or under it, clears the zoom, and an arm not claimed in the same composition is dropped. A page opened from elsewhere (History, say) does not zoom. The zoom fraction is linear in the finger during a swipe (a quarter of the way is a quarter of the way to the row), otherwise on its own spring. On the first frame the page is the row; nearly home it is still on the row before it goes. A row scrolled away is no longer a target. After its return the page stays composed one frame, on its row and unseen, so it is not drawn whole again (a flash once did). Swapping a page at the same depth (another step of a ladder) cuts. The zoomed page does its own moving and the tabs hold still. With Remove animations on, the page holds still under a swipe and goes on release.
- A cancelled Back swipe: the system has already eased progress to 0, so the stack snaps rather than animating, which would replay a push; it runs in the screen's scope because the gesture's coroutine is cancelled.
- Bars: once a large title scrolls under it, the title shows small in a bar with the page's Back, as iOS collapses it, except in a paged screen whose fixed header already holds the bar. A list whose place outlives it comes back with the bar as it left it. An exercise page opened on a stats view starts just below the 44 dp small bar; a page restored after rotation stays where it was scrolled.
- Tests pin the pixels: the bar under a returning page shows from the third frame (60 ms) dimmed only by the scrim, and the title does not draw over a row mid-zoom. A golden file records each exercise page's text once; the old "Show form" row is accepted as replaced by the figure beside the name.

## Consequences

Any new page opened from a row should arm the zoom; anything else slides in.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/BackStack.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/ExercisePageKeepsTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/BackToOriginTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/FixedHeaderTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/InlineBarReturnTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/ZoomAppTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/ZoomTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/ZoomTitleTest.kt`
