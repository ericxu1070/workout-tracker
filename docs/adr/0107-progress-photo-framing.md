# 107. A progress photo shows whole in its tiles until the user frames it

Status: Accepted (Eric, 2026-12-20). Flutter port; the Kotlin app has no progress photos. Supersedes ADR 80's top crop of a group's thumbnail and ADR 67's crop of the newest photo on Account.

## Context

Eric reported that the Progress photos tiles cut photos off halfway. Every tile cropped its photo to fill: the grid's 3:4 tiles from the center (`MealPhoto`), and the group and Account tiles from the top (`LatestPhoto`, ADR 80). A phone photo is taller than 3:4, and a group or Account tile is wider than tall, so most of a body photo was lost.

## Decision

- **Whole by default.** Every tile that shows a progress photo (the grid, a group's tile, the Account tile) fits the whole photo inside it, centered, over the fill color where it does not reach (`FramedPhoto`, `whole` in `flutter/lib/account/framing.dart`).
- **Framing per photo.** The viewer has "Frame" beside "Delete". It opens the photo inside a 3:4 outline, the grid tile's shape: a pinch zooms (1x to 4x of the whole photo), a drag moves it no further than its edges. "Reset" returns to the whole photo; "Done" keeps the framing; Back drops the change.
- **One framing for every tile, and the editor's part in each.** A framing is a zoom over the whole-photo size and a pan from -1 to 1 across the room that zoom leaves past each edge, both set in the editor's 3:4 outline (`Framing`, `frameShape`). From it comes the part of the photo the editor shows (`framedPart`), and every tile, whatever its shape, fits that part whole and centered, then moves it back toward the middle where the photo's edge would leave a gap the photo could fill (`framedRect`). So the grid tile, which is 3:4, shows exactly what the editor showed, and the wider group and Account tiles show that and more of the photo on either side, never less (lead's call, 2026-12-20). A first build scaled the zoom from each tile's own fit, so a landscape photo framed at 2x lost the top and bottom of its framed part in the wide tiles; `framedRect` sweeps photo shapes, zooms, pans and tile shapes in a test to keep that from coming back. A chosen group thumbnail (`thumbnail.jpg`) is not a progress photo and always shows whole.
- **Without gestures.** The editor's photo has screen-reader actions "Zoom in", "Zoom out" (by 1.25x) and "Move up", "Move down", "Move left", "Move right" (by a quarter of the outline), each offered only when it would change something. A move moves the photo, as a drag does, so "Move up" shows more of its bottom.
- **Non-destructive.** The photo file is never cropped or rewritten. The framing is kept in `categories.json` beside the groups, as `frames: {file name: [x, y, zoom]}`; a photo framed whole has no entry. A photo keeps its framing when its group is renamed, as the file keeps its name.
- **Forgotten only on a delete the app made.** A framing, and a loose photo's group, goes when the app deletes the photo (`PhotoAlbum.remove`, or deleting its group), never because the photo is missing from the gallery's listing: a listing read without gallery access is empty or partial, and would have erased every framing on the next save. A loose photo's group also goes once the photo is listed in a folder, which then is its group (ADR 75). A photo deleted outside the app leaves its few bytes of entry behind; a new photo takes its file name only if taken in the same second.
- **Read apart.** `frames` is read on its own, so a bad value loses only the framings, never the groups or the loose photos' groups.
- **Account follows.** `PhotoAlbum` notifies when a framing changes, and the Account tab listens to it, so its tile shows the new framing on return.

## Consequences

- The stored `[x, y, zoom]` kept its meaning from the first build, so no framing needs a migration.
- An old `categories.json` has no `frames` and reads as every photo whole; a newer one read by an older build keeps working, as that build ignores the key (and drops it on its next save).
- The framing lives in the app's files, not in the gallery (ADR 75): a reinstall finds every photo, shown whole.
- Proofs: `flutter/test/account/progress_photos_test.dart` (the whole-photo rect, the pan clamp, every tile shape showing the editor's part, the round trip through `categories.json`, a bad `frames`, an empty listing, a delete, Frame, Back and Done driven by a pinch, the screen-reader actions), goldens `photos-tall-*` and `photos-frame-*` in `flutter/test/account/progress_groups_golden_test.dart`.
