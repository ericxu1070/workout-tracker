# 67. A picture says it where a word was slower: Account tiles and row glyphs

Status: Accepted; the tile's corners follow 68 (a `Radii.lg` card, a `Radii.sm` picture), and before the first photo the photos tile shows a camera's outline, not the figure (71)

## Context

After the phone playtest, Eric asked on 2026-12-14 for the Account tab's "Edit gym pass" and "Progress photos" rows to become buttons with a picture, and for the rest of the app to get the same where a picture says it faster: "An app full of text is not intuitive or fun." The Kotlin app has neither the pass nor the photos, and its rows are text only.

## Decision

- `VisualTile` in `ui/components.dart` is the one tile: a picture rounded `Radii.lg` 8 dp inside a `Radii.xl` card over a short label, pressed with `Pressable`, spoken as one label, with a hold offered to a screen reader as a named action. `TileRow` sets tiles side by side while no word of a label breaks and stacks them otherwise, first on top.
- On Account, the gym pass tile paints the pass's own modules (`PassFormat.modules`), small and black on white, as a likeness, not a code to scan; the full-screen pass stays the one to scan. Before there is a pass it shows a barcode's outline. A tap shows the pass, or adds one; a hold, or TalkBack's "Edit gym pass", changes it. The photos tile shows the newest photo cropped, with the count, or before the first the camera guide's standing figure (`bodyOutline`, ADR 66), and reads the folder again when Progress photos closes.
- A row that names a place gets a leading glyph through `GroupRow.glyph`, in the accent, its text column and hairline at `GroupRow.glyphInset`. Settings' rows, Home's Today rows and its Stretching and Cardio cards, Cardio's quick start, and Food's "Scan barcode" use it. Stretching's routine rows lead with their first move's figure, as move rows do.
- New glyphs are drawn here on Lucide's 24 grid at its stroke, never copied from another app's art. An activity maps to one of five families (`activityGlyph` in `cardio/cardio_screen.dart`), the pulse for the rest, rather than a glyph per activity.

## Consequences

- No log line changes; this is what is shown, not what is written.
- The Account tab's pass card (`PassCard`) is gone; the tile replaced it.
- A row added beside led rows in the same group passes their `inset`, so the hairlines stay on one column.

## Code paths

- `flutter/lib/ui/components.dart` (`VisualTile`, `TileRow`, `GroupRow.glyph`, `AddRow.glyph`, `Pressable.actions`)
- `flutter/lib/ui/icons.dart`
- `flutter/lib/account/account_tab.dart` (`AccountTiles`, `PassMark`)
- `flutter/lib/app/pages.dart`
- `flutter/test/account/tiles_test.dart`
