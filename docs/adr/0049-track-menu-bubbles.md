# 49. The Track menu is five bubbles on springs, and its pages grow from them

Status: Accepted

## Context

Eric picked a new Track menu from animated mockups on 2026-12-14 (variant "B. Workout opens three"). Five round bubbles sit on an arc over the + button, each with its caption: Cardio, Stretch, Workout, Food and Weight. Resting a held finger on Workout, or tapping it, blooms three smaller bubbles over it: Quick set, Program and Top sets. A bubble picked opens its page as a circle that grows from it. It replaces ADR 44's stem, node, lines and three pills, and must still run at 60 fps on a mid-range phone.

The mockup's arc puts Cardio and Weight 47 dp over the + button's center at 360 dp, so their captions fall inside the tab bar. The mockup hides this by drawing over its bar. The app's menu lies under the live tab bar, and nothing in it may overlap the bar.

## Decision

- **Layout.** The arc is the mockup's table: a radius and an angle from the + button's center for each bubble, scaled by the screen's width over 360 dp. The layout is solved once per layout, never per frame, and in this order:
  - The arc is pulled in sideways, by one share for all five, until every bubble and caption stays 4 dp inside the screen's edge. At 360 dp and 100% text the table already leaves Cardio and Weight 6.4 dp from the edge, so nothing moves there.
  - A bubble rises only as far as it must to clear the ring under it: the outer pair, then the inner pair, then Workout.
  - The whole arc is then lifted as one piece until the lowest caption clears the tab bar, or the undo bar, by 8 dp. Its angles and radii stay the same. At 360 dp and 100% text the lift is about 40 dp, and more at larger text. The bubbles still pop out of the + button.
  - Workout's three keep their table offsets over Workout, so they lift with it. Quick set and Top sets spread apart until Program's caption keeps 12 dp from their bubbles, then all three are pulled in sideways like the arc. Quick set and Top sets rise together, as far as the higher of them must, then Program rises clear of everything under it. If one would cross the status bar, their offsets shrink toward Workout.
  - A caption wraps only between words, and only when nothing else fits. A one-word caption never wraps. Quick set and Top sets stay on one line unless the three cannot fit under the status bar that way even with their offsets shrunk; only then do they wrap at their space.
  - Every bubble and caption keeps at least 4 dp from every other bubble and caption. A wrapped caption is laid out as wide as its longest line, so the solver's shapes are the ones drawn.
- **Motion.**
  - One `AnimationController` runs each opening on a timeline in milliseconds. A tap pops the rings out one after another on the theme's overshoot curve, the outer pair first and Workout last. A hold blooms all five together in 220 ms.
  - Closing scales every part toward the button together over 180 ms. A bubble that opens a page instead leaves the menu still under the growing circle, and the menu goes in one frame once the page covers it, as the mockup does. So a frame of the ripple draws the circle and the page, not the menu's close as well.
  - Each bubble has its own unbounded controller for its magnify, driven by a `SpringSimulation` at stiffness 520 and damping ratio 0.78. A held finger retargets it to `1 + 0.45 * reach * exp(-d^2 / (2 * 50^2))`. Here `d` is the finger's distance from the bubble's center at rest, and `reach` eases from 0 to 1 over the first 64 dp past the + button's edge. Each retarget starts from the spring's current value and velocity, so sliding across the bubbles rolls instead of snapping.
  - A bubble moves only by `Transform` and `Opacity`, read from the controllers in an `AnimatedBuilder`. Its content sits in its own `RepaintBoundary`, so a frame lays nothing out and repaints no bubble.
- **Workout's three.**
  - They bloom only while no workout runs and the log has a program start. Otherwise Workout opens the workout page as before.
  - Lifting on Workout itself means Program.
  - The workout page takes a `WorkoutAction` (program, quick, top) and runs it once, in the frame after it opens, through the page's own Start workout, Quick log and Log top sets code. So the starting-weight sheet still asks first, and a running cardio session still makes the start commands refuse. No new event and no session mode are written.
- **The ripple.** `RippleRoute` clips the pushed page to a circle centered on the bubble. The circle grows from the bubble's size to cover the screen in 440 ms, ease out, and Back shrinks it into the same point in 320 ms. Once the page covers the screen the clip is off. The route hands the page under it a transition that leaves it still. Only pushes from the menu use it: every other push keeps `PushRoute`'s slide. Weight opens the Log weight sheet over the shell, not a page, so it has no ripple.
- **Kept from ADR 44.**
  - `open` is the menu's state, which Back, a tab change and a tap outside close.
  - Hold, drag and lift pick, with a selection tick each time the nearest bubble in reach changes.
  - The page is dimmed and blurred once, as a still. The menu has its own `RepaintBoundary`, and nothing behind it rebuilds on a frame.
  - The + button grows to 1.16x and turns its plus into an X.
  - TalkBack and the keyboard reach every bubble by its caption. Activating Workout moves focus to Program.
  - With Remove animations, everything appears and disappears in one frame.
- **Checks.**
  - `track_menu_test` sweeps every width from 320 to 440 dp at six text sizes and two densities, open and with Workout's three, and fails when any two bubbles or captions come closer than 4 dp.
  - `track_bench_test` holds every frame of the tap opening, the hold bloom, a drag across all five, the bloom of Workout's three and the ripple to the 8 ms rule. The exception is the ripple's first two frames, which build and lay out the page as any push does: each must cost no more than the same frame of the slide push of the same page, plus 2 ms. On the test host at a load average near 10, the slide push's first two frames of the Food page took about 107 and 10 ms, and the ripple's about 43 and 10 ms.

## Consequences

- The arc sits higher over the tab bar than in the mockup, by the lift above.
- The first frame of a page opened from the menu still builds the whole page. The ripple adds no cost to that frame, but it does not hide it either.
- Pixel tests capture the bubbles' own layer, not the blurred page.

## Code paths

- `flutter/lib/app/track_menu.dart`
- `flutter/lib/ui/ripple_route.dart`
- `flutter/lib/app/pages.dart`
- `flutter/lib/workout/flow.dart`
- `flutter/lib/main.dart`
- `flutter/test/app/track_menu_test.dart`
- `flutter/test/app/track_bench_test.dart`
