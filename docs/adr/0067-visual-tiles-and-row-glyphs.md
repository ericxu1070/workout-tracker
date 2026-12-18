# 67. A picture says it where a word was slower: Account tiles and row glyphs

Status: Accepted; the tile's corners follow 68 (a `Radii.lg` card, a `Radii.sm` picture), and before the first photo the photos tile shows a camera's outline, not the figure (71)

## Context

After the phone playtest, Eric asked on 2026-12-14 for the Account tab's "Edit gym pass" and "Progress photos" rows to become buttons with a picture, and for the rest of the app to get the same where a picture says it faster: "An app full of text is not intuitive or fun." The Kotlin app has neither the pass nor the photos, and its rows are text only.

## Decision

- `VisualTile` in `ui/components.dart` is the one tile: a picture rounded `Radii.lg` 8 dp inside a `Radii.xl` card over a short label, pressed with `Pressable`, spoken as one label, with a hold offered to a screen reader as a named action. `TileRow` sets tiles side by side while no word of a label breaks and stacks them otherwise, first on top.
- On Account, the gym pass tile paints the pass's own modules (`PassFormat.modules`), small and black on white, as a likeness, not a code to scan; the full-screen pass stays the one to scan. Before there is a pass it shows a barcode's outline. A tap shows the pass, or adds one; a hold, or TalkBack's "Edit gym pass", changes it. The photos tile shows the newest photo cropped, with the count, or before the first the camera guide's standing figure (`bodyOutline`, ADR 66), and reads the folder again when Progress photos closes.
- A row that names a place gets a leading glyph through `GroupRow.glyph`, in the accent, its text column and hairline at `GroupRow.glyphInset`. Settings' rows, Home's Today rows and its Stretching and Cardio cards, Cardio's quick start, and Food's "Scan barcode" use it. Stretching's routine rows lead with their first move's figure, as move rows do.
- On 2026-12-15 Eric asked for six more places to get pictures in place of text, on the same parts:
  - Program choice (Settings, setup and onboarding share `ProgramPicker`): a strip of the rotation under each preset's name, a figure a day, the half the day trains in the accent and the rest in the muscle map's untrained shade (`DayStrip`, `DayFocus`). A day is upper body when the primary muscles of all its lifts are upper-body muscles, lower body when they are all hips and legs, and full body otherwise. The trunk (abs, obliques, lower back) counts for neither half, so a deadlift is a lower-body lift and a back day with deadlifts is full body. TalkBack reads "N days: upper body, ...", so the count the strip replaced is still spoken. A custom program (Settings, Program, "Your programs") shows the same strip and "3-week cycle" through `CheckRow`, built from the exercises it holds now and read through its log's own catalog (`state.builtins`, ADR 46), so it follows every edit (Eric, 2026-12-16: "Custom routines should also get the images based on the exercises added"). A day with no lift whose muscles are known (`DayFocus.known` gives null; `DayFocus.of` still answers full body, as before) shows the plain figure with no accent, read as "no exercises" when the day is empty and "muscles not known" otherwise; a day of only trunk lifts stays full body. A custom program has no day limit, so the strip wraps onto more lines.
  - Settings, Stretching, Default routine: each routine leads with its first move's figure, the same `RoutineFigure` the Stretching page shows, and like there only while every routine name keeps its words beside one.
  - The Exercises Type sheet: a stopwatch leads Isometric and a repeat glyph Dynamic (`filterSheet`'s `glyph`), and the sentence explaining them goes; TalkBack hears it as each row's hint.
  - Goals: the pulse leads Cardio each week and the droplet Water each day (`StepRow.glyph`); a stepper set under its label spans the row, glyph column included.
  - Appearance: a sun, a moon and a half circle lead Light, Dark and System (`Segmented.glyphs`). Where a label would not fit beside its glyph, even shrunk to its 100% size, every segment shows its glyph alone and TalkBack still reads the label.
  - The Account tab: a trophy leads Strength, and the people glyph Compare with friends and Add a friend; friend rows keep their text only.
- On 2026-12-17 Eric asked for the setup's one-answer steps to stop reading as a list: "make them separate buttons to press not all part of one pill ... visually separate and large when pressed there is a visual selection then they can press continue". Your level, Your goal and Time a week show each choice as its own `VisualTile`, one a row with `Space.md` between them, and the tile grew for it:
  - `detail` puts a footnote line under the label (the level's meaning, the time's days and hours); a screen reader hears the label and the line.
  - `beside` sets the picture as a 112 dp square beside the text while the label fits there on one line and no word of the line breaks, else over it as before. At 112 dp the three goal tiles, "No goal" and Continue show at once on a 360 x 800 dp phone with a 24 dp status bar and a 48 dp button bar; at 128 dp the goal step scrolled 48 dp.
  - A selected tile, besides the accent ring it had, is tinted in `Palette.stepPill` (proved to keep body text at 4.5:1), shows a check in an accent disc at its picture's corner, and springs its picture to `Motion.swellScale` on DESIGN rule 3's spring (`Motion.highlightCurve`), so the state does not rest on color alone. Tapping an unselected choice plays `Haptics.selectionClick`. This reaches every choice tile: the builder's "What do you want to train with?" and Settings' Goals tiles too.
  - "No goal" stays the quiet link under the goal tiles but is a pick like them (the phone audit of 2026-12-17 found it moved on at once and showed nothing chosen on Back): a tap saves `body_goal` as `none` (`Aim.none`, which no `BodyGoal` reads, so the plan is the no-goal plan as before) and checks the link, Continue moves on and marks the step `finished` with the answer `none` in `onboarding_steps.jsonl` (W12-B; it was `skipped`), and Back and a resumed setup find it checked. The Lean model (ADR 86) is unchanged: No goal is an `answer`, then a `next`.
  - The setup's Back and Leave setup, and No goal, take at least 48 dp (`Sizes.touchTarget`, Android's least target; the audit measured 44 dp). The rest of the app keeps 44 dp (`Sizes.tapTarget`, tied to Lean's `Tokens`).
  - The pictures are the app's own: the form figures still at the far end of a squat (Stronger), a dumbbell curl (Bigger) and a jump squat (Leaner), each with its worked muscles lit (`Worked.of`); three rising bars for the levels, filled up to the level; a week of seven marks for the times, solid for the fewest days, outlined up to the most (`onboarding/pictures.dart`).
- New glyphs are drawn here on Lucide's 24 grid at its stroke, never copied from another app's art. An activity maps to one of five families (`activityGlyph` in `cardio/cardio_screen.dart`), the pulse for the rest, rather than a glyph per activity.

## Consequences

- No log line changes; this is what is shown, not what is written.
- The Account tab's pass card (`PassCard`) is gone; the tile replaced it.
- A row added beside led rows in the same group passes their `inset`, so the hairlines stay on one column.

## Code paths

- `flutter/lib/ui/components.dart` (`VisualTile`, `VisualTile.detail`, `VisualTile.beside`, `TileRow`, `GroupRow.glyph`, `AddRow.glyph`, `Pressable.actions`, `Segmented.glyphs`)
- `flutter/lib/ui/icons.dart`
- `flutter/lib/account/account_tab.dart` (`AccountTiles`, `PassMark`, `_Link.glyph`)
- `flutter/lib/settings_ui/rows.dart` (`ProgramPicker`, `DayStrip`, `DayFocus`, `CheckRow.picture`, `CheckRow.lead`, `CheckRow.trailing`, `StepRow.glyph`); `flutter/lib/settings_ui/settings_screen.dart` ("Your programs")
- `flutter/lib/settings_ui/settings_screen.dart` (default routine, `GoalRows`, `ThemeControls`)
- `flutter/lib/stretch_ui/parts.dart` (`RoutineFigure`)
- `flutter/lib/exercises/library.dart` (`filterSheet`)
- `flutter/lib/app/pages.dart`
- `flutter/lib/onboarding/onboarding_screen.dart`, `flutter/lib/onboarding/pictures.dart`
- `flutter/test/account/tiles_test.dart`, `flutter/test/account/link_rows_test.dart`, `flutter/test/onboarding/choice_tiles_test.dart`
- `flutter/test/settings_ui/day_focus_test.dart`, `flutter/test/ui/segmented_glyph_test.dart`
