# 18. The figure is drawn as cel-shaded, outlined geometry on a canvas

Status: Accepted

## Context

`FormView` draws the figure, its gear and an ink outline with the app's own rasterising code, in every theme, in list rows, pages and a viewer. It must look the same everywhere and cost nothing when still.

## Decision

- Shading: the cel step is the body's shaded tone over its lit tone, channel by channel, and other materials darken by the same amount. In dark themes the ink is the foreground color, so the body's lit ramp stops short of it.
- Gear seen through the body: a ghost pass redraws every triangle far to near, each replacing what is under it, in one layer, so faded gear loses its color where the body is in front and overlapping faces do not darken.
- Cuts and outlines: gear segments lie along the line through their frames, so the far face of one is the near face of the next, which locates the seam. A cut triangle can add two vertices, so room is reserved only for meshes that are cut. What a cut hides is drawn behind everything so it shows only through pinholes where the cut edges fall short of the crease. An outline corner is one ring of vertices shared by every edge at it, so no wedge opens on the outside of a turn; a crisp crease splits per face and meets at its weld. A vertex with no normal gets a zero offset.
- Framing: a flow's still is framed on its own pose, not on every pose the flow passes through. The review sheets use the same camera FormView sets for a canvas of that size.
- Gestures are keyed on the orbit, because a gesture bound to an old orbit would turn nothing after a new motion. Mirroring flips the picture and the drag with it, so the figure still turns under the finger.
- In lists, each row's still is drawn live once and kept; at rest nothing waits on a frame. A row whose picture capture fails stays live. The icon is 24 dp in a row's 56 dp well and scales to a page's bigger well. The shared figure flies from its row into the page without an overlay clip (the well rounds itself, and a clip hid it mid-flight), riding the zoom fraction so it follows a swipe. A kept tab out of sight skips the shared figure so it never flies into a page opened from another tab. Without its settle spring (Remove animations) the figure is still returned to its row.
- The build setting shapes only the mesh figure, so its rows show only when the mesh is on, in Settings and in onboarding; onboarding solves the figure for the chosen body so a tap redraws it, and it stands still while animations are off.
- The benchmark runs one untimed pass first so the JIT is warm, as a move played a while is.
- The muscle map's female front uses the back's view box moved onto the front (paths shifted 822 units), because the source package frames the front larger, which drew it smaller and lower than the back.
- The outline tests light the body in the accent so skin is told from the grey page and ink by hue, use a pose with no gear, and first prove the count sees a bare edge without the line. The look sheets include a fold with skin close behind it, the hardest place for a line.

## Consequences

Rendering changes are verified by pixel tests and review sheets, not by eye on one theme.

## Code paths

- `app/src/debug/java/dev/gzclp/tracker/FormBench.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/FormView.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Library.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Onboarding.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Settings.kt`
- `app/src/test/java/dev/gzclp/tracker/form/FigureSheets.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/FormLookShots.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/FormOutlineTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/MuscleMapTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/LibraryAtRestTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SharedFigureTest.kt`
- `tools/muscle-paths.py`
