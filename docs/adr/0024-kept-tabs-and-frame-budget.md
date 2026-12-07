# 24. Tabs and pages stay composed; nothing out of sight spends frames

Status: Accepted

## Context

Switching tabs or pages should show the destination on the next frame, which means keeping them composed. Kept screens and live 3D figures must not then cost frames when nobody sees them.

## Decision

- Every tab stays composed after a 400 ms delay that clears the first screen's opening frames. The selected tab is read only where it matters, so a switch recomposes nothing in the screens, and each kept screen is measured every pass so a switch finds it laid out. Paged screens (Workout, History, Cardio) keep all three pages composed; Cardio must, because a thumb dragged from Lifting to Stretching outlives the page sliding off. Pages wait 400 ms to clear the 300 ms screen transition before composing neighbors, unless a swipe starts first.
- Pages slide without blur, because a blur across a whole page hid it for half a swipe and cost frames, and a page wholly out of view is not drawn.
- A kept tab out of sight stops its figure's clock. The Social tab, kept behind the others, reads nothing while signed out.
- Figures solve their balance once per launch, off the main thread, so the first fling does not stall; the stretch library does it only once Stretching is the page shown, so Lifting keeps the cores. The stretch library is lazy, so rows with 3D figures compose only as they scroll in.
- A still render (preview or screenshot without a test clock) must go idle: the figure's frame loop is skipped in inspection mode, and figure animations use infinite-animation frames so a test's clock skips them. The water wave runs only while the water moves. The stretch progress bar reads its value while drawing, so it creeps every frame without recomposing.

## Consequences

New animated content must stop when out of sight and go idle in still renders, or screenshot tests never settle.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/Cardio.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/FormView.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/History.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Library.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Pages.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Stretch.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Water.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SocialAppTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/TabSpeedTest.kt`
