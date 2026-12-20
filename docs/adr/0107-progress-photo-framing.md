# 107. A progress photo shows whole in its tiles until the user frames it

Status: Accepted (Eric, 2026-12-20). Flutter port; the Kotlin app has no progress photos. Supersedes ADR 80's top crop of a group's thumbnail and ADR 67's crop of the newest photo on Account.

## Context

Eric reported that the Progress photos tiles cut photos off halfway. Every tile cropped its photo to fill: the grid's 3:4 tiles from the center (`MealPhoto`), and the group and Account tiles from the top (`LatestPhoto`, ADR 80). A phone photo is taller than 3:4, and a group or Account tile is wider than tall, so most of a body photo was lost.

## Decision

- **Whole by default.** Every tile that shows a progress photo (the grid, a group's tile, the Account tile) fits the whole photo inside it, centered, over the fill color where it does not reach (`FramedPhoto`, `whole` in `flutter/lib/account/framing.dart`).
- **Framing per photo.** The viewer has "Frame" beside "Delete". It opens the photo inside a 3:4 outline, the grid tile's shape: a pinch zooms (1x to 4x of the whole photo), a drag moves it no further than its edges. "Reset" returns to the whole photo; "Done" keeps the framing; Back drops the change.
- **One framing for every tile.** A framing is a zoom over the whole-photo size and a pan from -1 to 1 across the room that zoom leaves past each edge (`Framing`, `framedRect`), so it holds in a tile of any shape: the grid tile, the group tile and the Account tile all show the same framing (lead's call, 2026-12-20). A chosen group thumbnail (`thumbnail.jpg`) is not a progress photo and always shows whole.
- **Non-destructive.** The photo file is never cropped or rewritten. The framing is kept in `categories.json` beside the groups, as `frames: {file name: [x, y, zoom]}`; a photo framed whole has no entry. Like the loose photos' groups, `PhotoAlbum._save` drops the entries of photos no longer listed. A photo keeps its framing when its group is renamed, as the file keeps its name.
- **Account follows.** `PhotoAlbum` notifies when a framing changes, and the Account tab listens to it, so its tile shows the new framing on return.

## Consequences

- An old `categories.json` has no `frames` and reads as every photo whole; a newer one read by an older build keeps working, as that build ignores the key (and drops it on its next save).
- The framing lives in the app's files, not in the gallery (ADR 75): a reinstall finds every photo, shown whole.
- Proofs: `flutter/test/account/progress_photos_test.dart` (the whole-photo rect, the pan clamp, the round trip through `categories.json` and its pruning, Frame, Back and Done driven by a pinch), goldens `photos-tall-*` and `photos-frame-*` in `flutter/test/account/progress_groups_golden_test.dart`.
