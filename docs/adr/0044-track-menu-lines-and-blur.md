# 44. The Track menu draws its lines in one painter and blurs the page once

Status: Superseded by 49

## Context

Eric picked a new Track menu from mockups (W5-H, 2026-12-13): a stem rises from the + button to a node and branches to three pills, a tap draws the lines and unfolds the pills one after another, and a hold blooms them all at once over a dimmed, slightly blurred page. It must run at 60 fps on a mid-range phone. A `BackdropFilter` blurs the page again on every frame anything above it moves, which is every frame of the opening and of a hover. Rendered on the test host's CPU, the blur made a frame of the open menu about five times as costly to draw (about 50 ms against 10 ms at 720 by 1600 pixels). The phone's GPU cost was not measured: no phone was available.

## Decision

- One `AnimationController` runs each opening on a timeline in milliseconds, one plan for a tap and one for a hold, and every part reads its progress from it (`TrackMotion`). Closing scales every part's progress to zero together over 180 ms rather than replaying the timeline. The stem, the node and the three lines are one `CustomPainter`; the pills move by `Transform` and `Opacity` only. Nothing rebuilds the page behind on a frame: the menu sits in its own `RepaintBoundary`, the + button in another, and only the button's scale and turn listen to the menu's state.
- The blur is a still: the page, in its own `RepaintBoundary`, is drawn once at a quarter of the screen's pixels (as ADR 19 does) and blurred once into an image, which the scrim fades in under its tint. The page under it stays still while the menu is open, and the still is taken again if the undo bar moves the menu.
- The still is taken, and the menu's layer put on stage (still invisible), in the frame after the finger lands on the button, so the frames of the opening carry neither. TalkBack and the keyboard, which open the menu without a press, take the still in the opening's first frame.
- `track_bench_test` checks that every frame of either opening builds and paints in under 8 ms on CI, each frame at its best of ten runs, because the test runs beside other tests on a shared runner.
- At 320 dp and 200% text the side pills put the glyph over the label, both or neither, when a word of either label would not fit beside it; text wraps only between words. `track_menu_test` checks every width from 320 to 440 dp at six text sizes and two densities.

## Consequences

- A page that animates behind the open menu shows its state from the moment of the press until the menu closes.
- Pixel tests of the open menu capture the menu's own layer, not the blurred page, so they do not depend on how a platform blurs.

## Code paths

- `flutter/lib/app/track_menu.dart`
- `flutter/lib/ui/components.dart`
- `flutter/test/app/track_menu_test.dart`
- `flutter/test/app/track_bench_test.dart`
