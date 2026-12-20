# 57. Sheets scroll above the keyboard, the lift page keeps its height, and row layouts are chosen once for the list

Status: Accepted

## Context

The 2026-12-14 playtest found layouts that moved or broke when their content changed:

- The Muscle filter sheet overflowed with the keyboard up (B1). With an extra 340 dp bottom inset over the whole Flutter suite, nine sheets overflowed: weigh-in, type, 3D, body-weight edit, new split, add exercise, quick log and two gallery sheets. Kotlin's sheet is a `Column` over `imePadding()` (`ui/Components.kt`) that clips unless a child scrolls on its own.
- On a lift's page, switching Progress between Weight, Per body weight and Percentile changed the page's height, so a page scrolled to the end jumped under the finger (R9). Kotlin does the same (`ui/Exercises.kt`, a plain `if/else`).
- Train at home rows chose beside or under one row at a time, so at one width one row had its pills beside the text and the next under it (R12).
- The gym pass's five barcode kinds wrapped one chip onto its own row (R16).

## Decision

- `Sheet` wraps its content in a scroll view, unless one of its children is `Flexible`. A `Flexible` child (the filter and add-to-split lists, each capped at 460 dp) already shrinks to the room left, and a scroll view would give it unbounded height and throw.
- The lift page's Progress views go through `_Tallest` (ADR 51): the shown view takes the room of the tallest. A shorter view (No body weight yet) leaves blank room below it rather than moving the page.
- Train at home measures every row's name and line against How to and Log at the card's width. If any row does not fit beside them, every row puts them under its text.
- `ChipRows` lays chips in as few rows as fit, never leaving one chip alone on the last row under fuller ones; where no such rows fit, it puts one chip a row. It is in `ui/components.dart` so other chip sets can use it.

## Consequences

- `flutter/test/app/keyboard_test.dart` checks the Muscle sheet with a 356 dp keyboard at 360 dp and at 320 dp with 200% text, and a sheet of 20 rows and a sheet with a `Flexible` child.
- `flutter/test/exercises/progress_switch_test.dart` switches every view at the end of the page at 320 to 440 dp and 100% and 200% text, and checks the switch and scroll offset stay put and the tapped view shows.
- `flutter/test/home/train_at_home_ui_test.dart` and `flutter/test/account/gym_pass_test.dart` sweep every width from 320 to 440 dp at 100%, 130% and 200% text.
- At 360 dp the demo's Side plank does not fit beside its pills, so all three Train at home rows stack.

## Code paths

- `flutter/lib/ui/sheets.dart` (`Sheet._fitted`)
- `flutter/lib/exercises/lift_screen.dart` (`_Logged`, `_Tallest`)
- `flutter/lib/home/muscles_card.dart` (`_HomeRow.fits`)
- `flutter/lib/ui/components.dart` (`ChipRows`, `FilterChip.widthOf`, `SmallPill.widthOf`)
