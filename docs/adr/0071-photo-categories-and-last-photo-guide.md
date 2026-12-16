# 71. Progress photos sort into your own categories, and the guide is the category's last photo

Status: Accepted. New in the Flutter port (Eric, 2026-12-15); the Kotlin app has no progress photos. Supersedes the progress photo parts of ADR 66 named below (the standing figure, "No pose tag", the guide's strengths, the camera's layout and timer, the timelapse's three speeds) and, in ADR 67, the photos tile's figure before the first photo. A photo's category is its gallery folder since ADR 75; `categories.json` keeps the order.

## Context

After trying the Wave 8 build, Eric wrote on the progress photo guide and timelapse: "Should be able to choose your own category and name it, like progress photo for biceps, back, chest, selfie, then there is no outline, just the next photo just uses the outline of the previous photo, and can you make the outlines thinner and more opaque, actually so you can see the actual photo better, and when taking the photo make the window showing the image fill up more of the screen, and make the camera button have a cycling symbol on it if can flip the camera, the timer should be a dropdown", and "speed of timelapse should be a slider which is centered".

## Decision

- **Categories live in `progress/categories.json`**, beside the photos in the folder the backup rules already leave out: the categories in the user's order, each an id and a name, and each photo's category keyed by its file name. The photos stay flat, named for their time, so `FoodLog`, the Account tile's count and `Timelapse.kt` read them as before. Nothing reaches the log, Supabase or Social, so no log line changes.
- **Migration:** a photo the file does not name goes into the first category. With no file at all (every phone before this) that is the one category made then, "Body", so every existing photo lands there and is written down at once; reordering later never moves it. The file is written to a temporary name and renamed over the old one. One that cannot be read leaves every photo in "Body", none lost.
- **Editing:** Progress photos has Edit at the top right, as a custom routine does. In edit mode `EditRows` lists the categories with each one's photo count: a tap on a name renames it, the grip reorders, and remove asks once more before it deletes the category with its photos. The last category cannot be removed. "Add category" opens a sheet with a name field (24 characters, a name no other category has, case ignored), and the new category becomes the chosen one. Outside edit mode the categories are a row of filter chips over the grid; the grid, the viewer, Compare, Play timelapse and the camera's guide all read the chosen category.
- **The guide is the category's last photo.** The standing figure (`bodyOutline`) is gone. A category's first photo shows no guide; each next one shows the newest photo of the same category at 15% with its outline at 50% (`ghostOpacity`, `outlineOpacity`), down from 30% and 80%. The outline is taken at 360 pixels across, not 180, keeping the strongest sixteenth of the edges, not the eighth, so its lines are about half as thick on screen. It is computed in a background isolate.
- **The camera's view** is 3 wide by 4 high across the screen's whole width, edge to edge with no corners, centered on the page; the preview, the ghost and the outline stay in that one box, so the 3 by 4 frame shared with the timelapse and the video (ADR 66) holds. Back and the self-timer lie over the top and the shutter row over the bottom, each on a fade of the page color, so they read where a short screen or large text brings them over the picture.
- **Flip** is an icon button at the end of the shutter row with Lucide's switch-camera glyph (`Glyph.switchCamera`). It shows only when `Lens.canFlip` finds both a front and a back camera: a count of cameras would not do, as a phone can list several back lenses. Where "Take photo" and the flip would not fit on one line, the flip sits above the shutter at the end.
- **Timer** is a dropdown, the new house `Dropdown` (DESIGN rule 12): a filter chip with a chevron ("Timer off", "5 s timer") whose menu, Off, 3 s, 5 s and 10 s with the current one checked, drops from the chip itself, below it or above where there is no room. A pick or a tap outside closes it. The menu is solid like the Track menu (the elevated surface, `Radii.lg`, a callout shadow), and a screen reader hears it as a menu of menu items (`PressRole.menuItem`). A bottom sheet, as the exercise library's filters use, was tried first and is not a dropdown.
- **Timelapse speed** is a `StepSlider` of 9 stops centered under the timelapse, its fill drawn from the middle stop, where it starts at 0.4 s a photo. Each stop right halves the hold every two stops, to 0.1 s; each stop left doubles it the same way, to 1.6 s (`timelapseSlot`); the old Slow and Fast, 0.8 and 0.2 s, are two stops either side. The hold shows over the slider ("0.4 s each"), with "Slower" and "Faster" under its ends. The video takes the hold in whole milliseconds as before.
- The Account tile before any photo shows a camera's outline, as the pass tile shows a barcode's.

## Consequences

- A category's photos are deleted with it, after the second tap; there is no undo for that.
- Two categories cannot share a name, so a chip always names one category.
- The camera and the encoder are still phone checks (ADR 66). The categories, the migration, the guide's choice of photo, the flip's presence, the timer list and the slider are widget tests with a fake camera.

## Code paths

- `flutter/lib/account/progress_photos.dart` (`PhotoAlbum`, `categoriesFile`), `progress_camera.dart` (`Lens.canFlip`, `ghostOpacity`, `outlineOpacity`, `outlineShare`, `selfTimers`), `timelapse.dart` (`timelapseSlot`, `timelapseStops`), `account_tab.dart` (`AccountTiles`)
- `flutter/lib/ui/components.dart` (`EditRows.onTap`, `Dropdown`, `PressRole.menuItem`), `DESIGN.md` rule 12, `flutter/lib/ui/icons.dart` (`Glyph.switchCamera`)
- `flutter/test/account/progress_photos_test.dart`, `progress_camera_test.dart`, `timelapse_test.dart`, `keep_fixtures.dart`, `keep_shots_test.dart`; `flutter/test/ui/dropdown_test.dart`
