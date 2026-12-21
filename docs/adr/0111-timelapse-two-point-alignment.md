# 111. A timelapse lines its photos up on two points the user sets

Status: Accepted (Eric, 2026-12-20). Flutter port. Builds on ADR 107 (framing kept beside the photo) and ADR 66 (the timelapse video).

## Context

A progress photo timelapse jumps around: each photo is taken from a slightly different distance, height and angle, so the body part being tracked moves from frame to frame. Eric asked for alignment by two points per photo, set by hand first. An on-device ML Kit pass that places the points comes later (#399), so the points are stored the same way however they were made.

## Decision

- **Two points per photo, in the photo's own coordinates.** Each point is from 0 to 1 across the photo's width and down its height, upright as it shows (`Anchors` in `flutter/lib/account/align.dart`). They do not depend on the screen, the frame or how the points were placed.
- **Kept beside the frames, never in the photo.** `categories.json` holds `anchors: {file name: [x1, y1, x2, y2]}` and `references: [file name]`, read apart from the groups and from `frames` in one block: a bad value loses only the points and references. Both are forgotten exactly when a framing is (`PhotoAlbum._forget` on a delete, and `PhotoAlbum.load` on a listing known complete, ADR 107). The photo file is never touched.
- **The reference.** The photo the others line up with is the one made the reference ("Align to this photo") if it has points, else the oldest photo with points. `references` holds one chosen photo per set of photos aligned together; making a photo the reference removes the others in that timelapse from it.
- **The editor.** Align on the timelapse opens the editor on the same photos, oldest first. Each photo fills a 3:4 frame as the timelapse shows it, with the reference at 50% over it as a ghost, and two markers, "Point 1" (filled) and "Point 2" (ring), told apart by numeral and fill, each with a 48 dp hit area. A drag moves a marker; screen-reader actions "Move Point 1 up" and so on move it by a twentieth of the frame, each offered only while it can move that way. A marker never leaves the frame. A photo with no points starts with the previous photo's. Next and Back keep the photo's points; Skip leaves it unaligned; Done keeps them and closes; the top Back closes without keeping the photo on screen.
- **The move.** An aligned photo gets the similarity (shift, uniform scale, turn) that puts its two points where the reference's show in the 3:4 frame. It is worked out in frame units (the frame one wide) after each photo is fitted to fill the frame, so photos of other shapes line up without shear (`alignment`, `similarity`). Points that all but meet leave the photo unaligned. Unaligned photos show as before.
- **Gaps show the fill color, not a clamp.** A moved photo can leave part of the frame bare. The app shows its fill color there and the video shows black, the video's own background. Clamping the move to cover the frame was rejected: it would shift the very points the user lined up.
- **Both modes, one move.** The timelapse applies the move to each photo it draws, so a crossfade moves both photos and a hard cut the one shown. Save video sends each photo's move as `[a, b, dx, dy]` in frame widths (null for an unaligned photo), and `Timelapse.draw` applies it inside the photo's box, so the app and the video share one calculation.

## Consequences

- An old `categories.json` has no `anchors` and every photo shows as before; an older build ignores the keys and drops them on its next save, as with `frames`.
- A photo's size is read once (`photoSize`) to work out its move; until it is known the photo shows unaligned.
- Proofs: `flutter/test/account/align_test.dart` (identity, shift, scale, a 90 degree turn, a round trip between photos of different shapes, the round trip through `categories.json`, a bad value, forget on delete, the editor by drag and by screen-reader actions, Save video's moves, goldens `align-*`), `TimelapseTest.anAlignedPhotoMovesAsItsAlignSaysOverBlackAndStaysInItsFrame`.
