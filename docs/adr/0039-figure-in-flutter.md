# 39. The figure in Flutter is posed bit for bit and drawn with drawVertices

Status: Accepted

## Context

The form figure (ADR 16 to 18) poses a skinned mesh with a solver and draws it, cel-shaded and outlined, with the app's own rasterising code on an Android canvas. The Flutter port must pose the same figure and draw it on Skia in tests and on Impeller on phones, in one frame of 8 ms or less.

## Decision

- `flutter/lib/form/` is plain Dart with no Flutter import, replayed against the Kotlin app's own output (`oracle/cases/figure_*.json`) at an absolute tolerance of 1e-6 m: joint frames, gear and sampled skinned vertices of every move at four points of its rep. Skinning stores and blends in 32-bit floats as `Figure.kt` does, so the two agree to the JSON's rounding.
- Only the mesh figure is drawn. The pieces, their cuts at the joints, and the other looks are not ported: Kotlin draws them only with `Figure.on` off, which no user can reach.
- The cel step is a 256 by 1 image strip sampled through an `ImageShader`, with each vertex's light level as its texture coordinate and the vertex colours modulated by it. Impeller ignores texture coordinates on a gradient shader (every triangle came out one tone), and samples an image strip the way Skia does.
- The scene draws in physical pixels, as Kotlin's native canvas does: the fringe, the ink width and the drag rate are in pixels.
- Triangles sort far to near with a stable radix sort on their depth's float bits, so equal depths keep the order they were queued in, as Kotlin's `(depth, index)` keys do. `List.sort` on 64-bit keys took half of a frame.
- A drag on the figure claims the pointer at touch slop, before a list around it can take a vertical drag for a scroll, as the figure's own pointer input does in Compose.
- A move solves on first use (its pose, still view, centre or reach), on the body it was made for; its tempo, yaw and side cost nothing. A `FormView` asks `Motions.solved`, which solves on a background isolate with a copy of the body (`Figure.apart`), one move at a time: those asked in the latest frame first, and within a frame in the order asked, so a list fills from its top row and a figure opened over it (a page, a sheet) is not queued behind the list's. The first open of a squat took about 250 ms on the UI thread before.
- A `FormView` holds the last body and move it drew and paints wearing that body, so when Settings change the body it keeps the old figure until the new body is read and its move solved, and never reads a body that is not loaded.
- Futures that every caller shares (a body's read, a move's solve, a focus's weights) are made in the root zone (`Figure.shared`), so a widget test's fake clock does not own them. Each comes back to its callers as a function that returns what it made or throws its failure, called in the caller's own zone: a future's error never reaches a listener in another error zone, and every test runs in its own.
- The weights of a `FormView`'s focus on the body (`Focus.figure`, 1 to 5 ms a move in a release build) are worked out on a background isolate too (`Focus.weigh`), and the figure draws plain until they are, as Kotlin's `FigureWell` draws plain any frame they are not ready in. A view asks for them only once its move is solved, so a list's weights follow its solves rather than all start at once.
- A body that cannot be read, a move that cannot be solved, or weights that cannot be worked out are reported to `FlutterError` with the move and the body. The `FormView` keeps what it drew and asks again only once its move or the body changes, so a broken move is not solved again every frame. A failed solve is tried again when asked again; a failed read or weighing is kept and fails again. `Motions.solving` is the seam a test swaps for a move that throws in its isolate.
- `Motions.apart` is a test switch, like `debugDisableShadows`: the test configs set it false and load the default body, so a figure solves its move and weighs its focus on its own thread and draws in its first frame, and no isolate finishes in the middle of a test. Tests of the background path turn it back on (`solvedApart`).
- A still `FormView` that `keep`s draws once into an image, kept by move, body, size in pixels, palette, pose, angle, focus and glow (the 256 most recent), as Kotlin's `Still` keeps a library row's figure.
- The library page plays its figure from the row's still pose on `Motion.zoom`, as Kotlin's `FigureWell` does, but Flutter's pages open with no shared element, so the row's figure is not handed to the page and back. Under Remove animations the page stands still at the row's pose, fully lit. Tests open an exercise page with Remove animations on: its play never ends, and `pumpAndSettle` waits on every frame where Compose's idling skips an infinite animation.
- The benchmark runs only when `CI` is set and prints its median: it is wall-clock time, and it failed once at 8.6 ms on a machine running another worktree's whole suite. CI gives each shard its own runner.
- The meshes are bundled through a symlink to `app/src/main/resources/dev/gzclp/tracker/form` until the Kotlin app is removed (`oracle/carryover.md`).

## Consequences

- A change to a move or to the rig fails its oracle case until the Kotlin app makes the same change, or the case is re-recorded.
- The renderer has no oracle; its goldens are checked against the Kotlin app's Roborazzi stills of the same poses by eye and by RMSE.
- The benchmark (`flutter/test/form_ui/bench_test.dart`) records a frame of three moves and fails at a median of 8 ms on CI. A local run skips it unless `CI` is set.
- A figure with a focus draws plain for its first few milliseconds, until its weights come back.
- A list that mounts many figures in one frame fills from its top row down: in a debug build, the five rows of the Exercises screen are drawn by 1.0 s, the top one at 0.2 s, and the 13 thumbs the Stretching moves list mounts after a 900 px scroll by 3.8 s, the top one at 0.3 s (`ankles_plantar_sit` alone takes 2 s). Rows a slow scroll reveals over several frames solve the newest frame first, so there the lowest new row can fill before those above it (this follows from the order and is not measured: in a widget test the root zone's microtasks wait for real time, so every frame of a scroll counts as one), and a row scrolled away before its move solves still solves it.
- Web has no isolates, so `Motions.solved` would fail there; the app has no web build (Android, iOS and Linux run isolates).

## Code paths

- `flutter/lib/form/`
- `flutter/lib/form_ui/scene.dart`
- `flutter/lib/form_ui/form_view.dart`
- `flutter/lib/form/motions.dart`
- `flutter/lib/exercises/library.dart`
- `flutter/lib/stretch_ui/parts.dart`
- `flutter/test/form/`
- `flutter/test/form_ui/`
- `flutter/test/exercises/fill_order_test.dart`
- `app/src/test/java/dev/gzclp/tracker/oracle/FigureCases.kt`
