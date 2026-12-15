# 68. The Flutter app's corners are the Kotlin app's again

Status: Accepted. Supersedes the corner half of ADR 42; its muted-glass tab bar stays.

## Context

ADR 42 gave the Flutter app a GymMane-like ladder (3, 6, 10, 18, 26 dp) with cards and grouped lists at 26 dp. A one-row group is 52 dp tall, so at 26 dp it was a capsule: "Edit gym pass", "Log past session" and "Progress photos" all read as pills. Eric, on 2026-12-14: "The radius on the current pills for everything in the Dart app is different from the OG app. The design of the Dart test app looks so AI-slop right now with those radiuses. Fix that please."

## Decision

- `Radii` in `flutter/lib/ui/theme.dart` is the Kotlin app's `Radius` (`ui/Theme.kt`) by name and value, plus `xs` for chart marks, which Kotlin draws at a literal 3 dp:

  | Role | Kotlin | Dart |
  |---|---|---|
  | cards and grouped lists (`Group`, `GroupSlice`, the Water card, the History swipe, a card over a scrim, Onboarding's figure box) | `Radius.lg` 14 | `Radii.lg` 14 |
  | sheets' top corners, the celebration card | `Radius.xl` 20 | `Radii.xl` 20 |
  | tiles: the 3D view, the stretch player's figure, a full meal photo, the Account tiles (`VisualTile`, ADR 67) | `Radius.lg` 14 | `Radii.lg` 14 |
  | figure wells (Exercises rows and the lift page), the next-move box, a figure on a sheet or a card | `Radius.md` 10 | `Radii.md` 10 |
  | controls and inputs, the `Pressable` default, the current-set highlight | `Radius.md` 10 | `Radii.md` 10 |
  | chips (`AreaChip`, `FilterChip`, DESIGN rule 8) | `Radius.md` 10 | `Radii.md` 10 |
  | area tags, small thumbnails, the picture inside a `VisualTile` (14 less its 8 dp padding) | `Radius.sm` 6 | `Radii.sm` 6 |
  | chart marks | 3 dp | `Radii.xs` 3 |

  Surfaces with no Kotlin twin take the nearest role: progress photos and the gym pass barcode are photos and tiles (14), the stacked undo bar at large text is a card (`Radii.xl`, as before ADR 42), and the desktop dashboard reads the same tokens. The pass screen's code card, the progress camera's preview and the timelapse frame are photos (`Radii.lg`); the Track menu's bubbles, the hold timer's ring and the photo count badge are capsules or circles. The year chart's cells keep a corner of 0.22 of the cell, a proportion and not a ladder step.
- Only true capsules are fully round, where the Kotlin app uses `CircleShape`: pill buttons, small pills, progress tracks, the tab bar, the Track button and its bubbles, the one-line undo bar. A row or a group is never a capsule; `flutter/test/ui/group_corners_test.dart` renders a one-row `Group` and `GroupSlice` and fails if a corner reaches half the row's height.
- Outer radius minus padding holds only where it lands on the ladder (a 14 dp card with 8 dp padding holds a 6 dp surface). The Kotlin app puts a 10 dp figure 16 dp inside a 14 dp card, so where Kotlin has the surface its radius wins over the rule.
- `flutter/test/ui/radii_test.dart` fails on any numeric or `Space` radius outside `theme.dart`, the desktop dashboard included; its capsules are `StadiumBorder`.

## Consequences

- `oracle/parity.md` row `shell.group` matches the Kotlin app again; `tabs.bar` stays changed by ADR 42.
- `FigureWell` loses the `radius` parameter ADR 42 added: every well is `Radii.md`, as Kotlin's `FigureWell` is.
