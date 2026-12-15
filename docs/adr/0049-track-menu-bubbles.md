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
  - A bubble moves only by `Transform` and `Opacity`, read from the controllers in an `AnimatedBuilder`. Its caption and glyph sit in their own `RepaintBoundary`, so a frame lays nothing out and repaints neither.
- **The held finger (W8-E, Eric 2026-12-14: "the look is right but the feel is not").** A held finger is one that opened the menu by a hold, or one pressed anywhere on a menu opened by a tap and moved past the platform's touch slop. The slop is the one the tap recognizers use (`computeHitSlop`), so a press that stays put is still a tap: a tap on a bubble picks it, a tap on Workout blooms its three, a tap on empty space closes.
  - **Gravity.** Each bubble has three values on `Motion.magnify` (stiffness 520, damping ratio 0.78): its magnify and the two parts of a pull vector. Each finger move retargets all three, and each value's own ticker steps its spring by the time since the last frame, from its current value and velocity. So the bubbles roll after a finger that moves on every frame, never snap and never wait for it to stop.
    - Magnify aims at `1 + 0.3 * reach * exp(-d^2 / (2 * 50^2))` while no bubble is captured, where `d` is the finger's distance from the bubble's rest center, and `reach` eases from 0 to 1 over the first 64 dp past the + button's edge.
    - The pull aims along the line to the finger, at `12 dp * reach * exp(-d^2 / (2 * 110^2))`, for every bubble but the captured one, including while another is captured (lead's ruling, 2026-12-15).
    - The pull moves the circle toward the finger by its length and stretches it about its center: `1 + 0.5u` along the line and `1 - 0.18u` across, where `u` is the pull over 12 dp. The glyph gets the inverse stretch, so it stays upright and undistorted. The caption never stretches.
    - **Room.** A free bubble's pull, both its target and the one drawn on each frame, is cut to the longest along its line at which its ellipse, as drawn with its magnify, stays 8 dp from the finger, 4 dp from the captured bubble at its current size, and 4 dp from every other bubble's caption shown, at its current size. The cut is found by bisection in 12 steps. Because the drawn pull is cut too, a spring that lags behind a fast finger still never carries a bubble over it. A bubble's own caption is drawn over its circle, so a bubble may lean down under its own caption.
    - **Why it was invisible (W9-F, Eric 2026-12-15: "I didnt see this in the app, the app that I got is has no gravity, just the size increase on hover").** Three causes, found on his Galaxy S21 (411 dp wide) with a profile build:
      - Each finger move restarted an `AnimationController`'s spring simulation. A restarted controller's first tick is at time 0, so with a move on every frame the lean and swell never moved while the finger did. Capture moved, because its target stays put.
      - Every bubble's pull needed no bubble captured, and the capture discs, with their 12 dp of let-go, tile the arc: along a drag through the five centers no sample is uncaptured at 360 dp, and 6% are at 411 dp.
      - The pull faded to 0 at the capture edge, and `exp(-d^2 / (2 * 70^2))` times that fade never exceeded 0.58: at most 7 dp of lean and 1.17x along, in a thin ring outside capture.
      - #302's checks held the finger still at chosen points in that ring, so none of the three showed.
  - **Capture.** A finger within a bubble's radius plus 16 dp captures it: 45 dp from Workout's center, 40 dp from one of its three. A finger also captures a bubble that is nearer than the one it holds and within its own reach. It lets go only 12 dp further out.
    - A captured bubble aims at 1.45, with no pull, so it springs round and larger. Every other bubble aims at its rest size but keeps leaning toward the finger (lead's ruling, 2026-12-15), so the captured bubble is the only one larger and the only one round.
    - Each new capture gives one selection tick.
    - Lifting the finger picks the captured bubble; with none, it closes the menu.
- **Workout's three.**
  - They bloom only while no workout runs and the log has a program start. Otherwise Workout opens the workout page as before.
  - A tap on Workout blooms them, and so does a finger that keeps Workout captured and rests, moving less than 12 dp, for 180 ms. A finger that only passes over Workout does not bloom them. The rest is asked only once they are fully back inside Workout: a finger that reaches Workout while they are still falling blooms them again at once. They bloom on a value stepped each frame like the gravity's, driven by `Motion.bloom` (stiffness 400, damping ratio 0.62), which overshoots about 8% and settles in about 300 ms.
  - They stay while a held finger is within 69 dp (half a bubble plus a 40 dp finger) of the convex hull of the rest centers of Workout and its three. The hull of four points is the union of the triangles of any three, so the test is one triangle check and one segment distance per pair.
  - Once a held finger leaves that region, they fall back into Workout on `Motion.collapse` (stiffness 700, critically damped): each shrinks and travels back along its bloom path into Workout's center and fades only in the second half. Workout is painted over its three, so they disappear into it. Both springs retarget the same controller, so a finger that comes back to Workout re-blooms them from wherever they are, with no jump. A bloom from a tap or from TalkBack stays until a finger dragged on the menu leaves that region, or the menu closes.
  - Lifting on Workout itself means Program.
  - The workout page takes a `WorkoutAction` (program, quick, top) and runs it once, in the frame after it opens, through the page's own Start workout, Quick log and Log top sets code. So the starting-weight sheet still asks first, and a running cardio session still makes the start commands refuse. No new event and no session mode are written.
- **Closing.** Material's rule, that exits are faster than entrances and accelerate away, and the follow-through of the parts that hang on a moving body, shape the close:
  - These values come from an Impeccable motion review of 16 ms frame strips, which also caught the X turning back through + and X, Workout's three painted over Workout, and a bloom set off by a finger passing over Workout.
  - The bubbles fall back into the + button along the paths they came out on, the reverse of the tap's opening: Workout at 0 ms, the inner pair at 25 ms, the outer pair at 50 ms. Each falls for 150 ms on `Motion.trackFall`, `Cubic(0.3, 0, 1, 1)`, Material's standard accelerate, which moves Workout 10% of the way in the first 32 ms, so the release shows at once (emphasized accelerate moved it 2.5% and read as a lag). Each shrinks to 0.3x and fades in its last 40%, inside the button.
  - The close takes `Motion.trackClose`, 200 ms, against 510 ms for the tap's opening and 220 ms for the hold's. The scrim fades evenly over the same 200 ms, so the page stays dimmed while the bubbles are still out, and the + button turns from X back to + over the same 200 ms.
  - Workout's three collapse into Workout on `Motion.collapse` and ride on Workout as it falls, so they follow it into the button rather than leave on their own.
  - A bubble leaning toward the finger at the release keeps its lean and stretch, and both shrink with it as it falls, so it never springs back away from the button on the way in.
  - A bubble picked keeps its place, its capture size and full opacity, while the rest fall, and the page grows from it as a circle (the ripple below). The menu goes once the fall ends, at 200 ms, when the circle already covers the picked bubble.
- **The ripple.** `RippleRoute` clips the pushed page to a circle centered on the bubble. The circle grows from the bubble's size to cover the screen in 440 ms, ease out, and Back shrinks it into the same point in 320 ms. Once the page covers the screen the clip is off. The route hands the page under it a transition that leaves it still. Only pushes from the menu use it: every other push keeps `PushRoute`'s slide. Weight opens the Log weight sheet over the shell, not a page, so it has no ripple.
- **Kept from ADR 44.**
  - `open` is the menu's state, which Back, a tab change and a tap outside close.
  - Hold, drag and lift pick.
  - The page is dimmed and blurred once, as a still. The menu has its own `RepaintBoundary`, and nothing behind it rebuilds on a frame.
  - The + button grows to 1.16x and turns its plus into an X, by one eighth of a turn, so the close turns it back once with no X in between (the earlier three eighths passed through + and X again on the way back).
  - TalkBack and the keyboard reach every bubble by its caption. Activating Workout moves focus to Program.
  - With Remove animations, everything appears and disappears in one frame. A held finger neither leans, stretches nor swells the bubbles; a captured bubble shows by its 1.45x size alone.
- **Checks.**
  - `track_menu_test` drives the gestures: the pull points at the finger and leaves the glyph square; a finger moving on every frame is followed as it moves; a drag through the five bubbles, held and after a tap, at every 20 dp from 320 to 440 dp and at 411 dp, one frame every 8 dp, has a bubble drawn at least 1.15 times longer than wide on every frame at 100% text (at least 1.19 measured), and at 100% and 200% text no leaning bubble over the finger, into the captured bubble or over another caption. At 200% text the captions leave less room: the least stretch on a frame is 1.02 to 1.10; capture, its 12 dp of hysteresis and its one tick; the three staying along paths between Workout and each of them and collapsing once the finger leaves, falling into Workout with no outward step and fading only in the second half, and blooming again at once from mid-fall; a drag from a tap-opened menu; the fall order and the 200 ms close; and Remove animations.
  - `track_golden_test` pins four mid-gesture frames: stretch, capture, collapse and fall.
  - On a Galaxy S21 at 120 Hz, a profile build with synthetic data drew 4,415 frames across six recorded gestures (stretch, capture, corridor, collapse, tap then drag, release on nothing), read from SurfaceFlinger's present times for the app's surface. The median and 90th percentile frame interval were 8.3 and 8.4 ms, the 99th 16.7 ms, and 1.4% of frames missed a vsync. `dumpsys gfxinfo` counts no frames here, since Flutter draws to its own surface.
  - W9-F, on the same phone at 411 dp, profile builds of `.playtest`, the same scripted drags (a hold from the +, and a press after a tap, each across the arc and back, then a slow approach to Workout from below), with the screen recording on, from SurfaceFlinger's present times (`dumpsys gfxinfo` again counted 0 frames). Before: 1,006 and 1,179 frame intervals, median 8.3 ms, 3.3% and 0.7% missing a 120 Hz vsync, 9 and 0 over 17 ms. After, three runs, the last on the final code and the first two before the caption room: median 8.3 to 8.4 ms, the hold path missing 10.0%, 5.7% and 7.3% of vsyncs and the tap path 2.9%, 1.1% and 0.8%, with 13 to 17 and 3 intervals over 17 ms. Before the fix nothing leaned while the finger moved, so the two do not draw the same work. Why the hold path misses more than the tap path on the same drag is not known. Workout's drawn outline, measured from the recordings, was at least 1.10 times longer than wide on 25% of frames before and 81% after, at most 1.22 before and 1.63 after.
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
