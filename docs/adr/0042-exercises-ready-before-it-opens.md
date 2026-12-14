# 42. Exercises is ready before it opens, and its row figures are saved on disk

Status: Accepted. Amends ADR 40 for the Exercises tab.

## Context

On a phone, the Exercises tab's row figures appeared a while after their rows did when scrolling, even after #272 drew one still a frame, and opening the tab took 50 to 250 ms on its first frame (host, profile build). Eric asked that a thumbnail never shows blank, including in the first seconds after launch, and that opening the tab has no lag (2026-12-13). Moves solve one at a time on a background isolate, about 100 to 200 ms each, so the 117 row figures need about 14 s of solving on the host: an app that only warms up at launch cannot have them all ready within seconds.

## Decision

- `ExercisesAhead` (`flutter/lib/exercises/exercises_ahead.dart`) wraps the shell. From launch, and again when the log, palette, density, body or day changes, it reads the row figures saved last time, works out what the tab's first build would (`tabSteps`: lists, filter choices, body weight average, Strength, each logged row's line, the muscle map's paths), and then solves each move and draws its figure in the tab's order. Each step and each figure waits until a frame's time has passed with no frame drawn or asked for, so it never runs during an animation, scroll or drag.
- Row figures are saved as PNG under `Directory.systemTemp/repsilon-figures/<body>-<palette>-<density>/`, read back at launch before any move is solved, and shown by a kept `FormView` before its move is solved. The set is keyed by body, palette and density, not by app build: a build key would make every update's first launch blank. Instead each saved figure is checked against a fresh drawing once its move solves, and replaced on screen and on disk only if a channel differs by more than one level (two drawings of one figure differ by one level at most). A changed move therefore shows its old figure for at most one launch's warm-up. A file that cannot be read or decoded is passed over and drawn again. The four sets used most recently are kept; the rest are deleted.
- ADR 40 builds a tab the first time it is chosen. Exercises is the exception: once its steps are first done, the shell builds it hidden, then paints it for one frame at 1/255 opacity under no pointer or semantics, so its first open has nothing left to build, lay out or draw for the first time. `ExercisesTab` keeps a hidden tab on the state its steps were last done for, so a write while it is hidden rebuilds nothing until the steps have the new state ready in idle time; shown again over an older state, it shows that state, runs the steps a frame apart, and swaps in the new one when they are done. Shown, it follows the log at once, as before.
- The shell turns `ExercisesAhead` on in `main`; widget tests leave it off, so they start no timers, isolates or files.

## Consequences

- Host, profile, density 3, 150-week log: a later launch shows 0 blank thumbnails on a 5000 dp/s flick from 3 s, every row figure is kept 0.3 to 1.5 s after launch, and the tab's first frame takes about 2.5 ms UI and 7.5 ms raster. A set logged while the tab is hidden costs one frame of about 2 ms UI, and the hidden tab's refresh one idle frame of about 8 ms.
- The very first launch of an install has no saved figures; rows on screen draw first, the rest within about 14 s.
- The saved figures take about 1.9 MB a set on disk (16 KB a figure at density 3), and the kept stills about 13 MB of memory. The hidden tab holds about 10 to 20 MB more from launch.
- Everyone pays for building Exercises at launch, in idle time, whether they open it or not.
