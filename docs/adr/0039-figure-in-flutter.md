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
- The meshes are bundled through a symlink to `app/src/main/resources/dev/gzclp/tracker/form` until the Kotlin app is removed (`oracle/carryover.md`).

## Consequences

- A change to a move or to the rig fails its oracle case until the Kotlin app makes the same change, or the case is re-recorded.
- The renderer has no oracle; its goldens are checked against the Kotlin app's Roborazzi stills of the same poses by eye and by RMSE.
- The benchmark (`flutter/test/form_ui/bench_test.dart`) records a frame of three moves and fails at a median of 8 ms.

## Code paths

- `flutter/lib/form/`
- `flutter/lib/form_ui/scene.dart`
- `flutter/lib/form_ui/form_view.dart`
- `flutter/test/form/`
- `flutter/test/form_ui/`
- `app/src/test/java/dev/gzclp/tracker/oracle/FigureCases.kt`
