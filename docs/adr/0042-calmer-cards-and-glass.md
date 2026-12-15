# 42. The Flutter app's cards are rounder and its tab bar is muted glass

Status: Accepted; the corner ladder is superseded by 68, the tab bar stands

## Context

After using the Flutter debug app on his phone, Eric found the tab bar's Liquid Glass "may be too tacky, I think I outgrew it", and found the cards of GymMane (a GPL-3.0 Flutter gym app) "cleaner and less vibe coded than ours" for their corner radius (2026-12-13). Measured on GymMane's screens: top-level cards 26 dp, tiles inside a screen 18 dp, other surfaces 16 to 22 dp. Only those numbers were taken. Repsilon's ladder was 6, 10, 14 and 20 dp, with cards and grouped lists on 14. Everything else (palettes, type, spacing, motion) stays Repsilon's own.

## Decision

- `Radii` in `flutter/lib/ui/theme.dart` is the ladder, by role, and every corner comes from it:

  | Token | dp | Role |
  |---|---|---|
  | `xs` | 3 | chart bars and other data marks |
  | `sm` | 6 | area tags and small figure thumbnails |
  | `md` | 10 | controls: inputs, the `Pressable` default, filter chips (DESIGN rule 8), the current-set highlight; a surface 16 dp inside a card |
  | `lg` | 18 | tiles and inner surfaces: figure wells, photos, the 3D view, a figure or next-move box on a page or a sheet; a surface 8 dp inside a card |
  | `xl` | 26 | cards and grouped lists (`Group`, `GroupSlice` and what wraps them), sheets' top corners, the stacked undo bar, a card over a scrim |

  A surface nested in another takes the outer radius minus the padding between them, which lands on the ladder for the two paddings cards use: 26 - 8 = 18 and 26 - 16 = 10. Capsules (pills, progress tracks, the tab bar) stay fully round through `StadiumBorder` or half their height, and the year chart's cells keep a corner of 22% of the cell, too small for a token. The corner shapes stay as they were: `RoundedRectangleBorder`, with `RoundedSuperellipseBorder` on the figure wells.
- A test (`flutter/test/ui/radii_test.dart`) fails on a numeric radius outside `theme.dart`, so a new corner cannot skip the ladder.
- The tab bar is muted glass: the page blurred as before under the page color at 80% or more (it was 60%), a hairline in the separator color as its edge, and nothing else. The white sheen over its top half and the 2 dp white rim are gone, the label halo is fainter (50% of the page color, was 80%), and the bar, the Track button, the Track menu and the undo bar cast a lower shadow (elevation 4, was 8). The Flutter app never had the Kotlin app's lens, so there is no refraction to remove and no shader is added. `Palette.bar` still searches every palette, light and dark, for the clearest tint from 80% at which the tab labels read at 4.5:1 over the page and over cards.
- The Track button and the Track menu stay solid fills: the accent button keeps its plus at the contrast `onAccent` guarantees.

## Consequences

- The Kotlin app keeps its own radii and Liquid Glass (ADR 19); the Flutter app's tab bar no longer matches it, which `oracle/parity.md` records as `changed (Eric 2026-12-13)`.
- A one-row group is 52 dp tall, so at 26 dp it is a capsule, the same shape as a `PillButton`.
- The desktop dashboard reads the same `Radii`, so its cards and tiles round the same way; its own glass mode and its few numeric radii are unchanged, and `radii_test.dart` skips `lib/desktop/`.
