# 51. A ladder step switches the lift page in place, and the page keeps its room

Status: Accepted

## Context

On a lift's page, a tap on another step of "Learn in this order" should show that step where the reader is: the title, the figure and How to change where they stand, and the ladder stays at the same spot on screen. The Kotlin app does this. It swaps the page at the same depth with a cut (ADR 22) and opens the step's page at the scroll and title position it had (`LadderTap` in `ui/Exercises.kt`).

The Flutter port pushed a new lift page for the step from its first version (#258, `Pages.lift`). The push slid in from the right and opened at the top, so the whole screen changed (Eric, 2026-12-14). `_Tallest` already gave the title and How to the room of the ladder's tallest step, so everything above the ladder had one height on every step. Even so, the page could still move after a switch: when the step's page is shorter below the ladder (no log of it, a smaller muscle map, a shorter note in a ladder row), a reader scrolled near the end is past the new end, and the scroll clamps and pulls the ladder up.

## Decision

- `LiftScreen` holds the id it shows. A ladder tap sets it with `setState` on the same route and scroll view: no push, no replace, no motion. Per-lift state goes back to how a newly opened page starts: Progress on Weight, no "Added to" line, and `_Logged` keyed by the id.
- `LiftScreen` passes the selected name directly to `PageFrame.inlineTitle`. The lazy list can discard the large title before a tap on the ladder. The bar keeps the measured scroll threshold and shows the new name on the first frame after the tap.
- At the tap, the page measures how far the ladder's top is from the bottom of the scroll view. The ladder and everything after it sit in one box with at least that height. The new page cannot end above the reader's screen, so the ladder keeps its place. When the new step's page is shorter, the blank room appears at the end of the page, below the last control.
- A page opened on a variant that is not itself a step (weighted push-up, assisted chin-up) adds its own title and How to to `_Tallest`'s hidden ones. A variant's name or How to can be longer than any step's (a variant's How to adds a line), so without this the first tap from it shrank the room above the ladder.
- Back closes the lift page, the same as Kotlin, whose swap leaves one page at that depth.

## Consequences

- `flutter/test/exercises/ladder_test.dart` taps every step of every ladder through `Pages.lift`, at 360 dp and at 320 dp with 200% text. It checks that no route is pushed, replaced or popped, that the ladder's `localToGlobal` is the same at 0 and 200 ms, and that the title, figure and first How to step are the new step's. It also starts from every variant that is not a step, and the demo log there has the second step of every ladder logged, so taps go from unlogged pages to logged ones and back. It fails on the push, without the minimum height (the pike and push-up ladders), and without the variant in the hidden ones (variants on the push-up and inverted row ladders).
- `LiftScreen` no longer takes `onOpen`.
- Unlike Kotlin, Flutter does not clamp: a shorter page keeps its blank room until the reader leaves it.

## Code paths

- `flutter/lib/exercises/lift_screen.dart` (`_LiftScreenState._step`, `_floor`)
- `flutter/lib/app/pages.dart` (`Pages.lift`)
- `flutter/test/exercises/ladder_test.dart`
