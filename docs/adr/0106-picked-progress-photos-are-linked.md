# 106. A progress photo picked from the phone is linked, and the app keeps its own copy

Status: Accepted (2026-12-20; the kept copy added the same day). Changes ADR 75 for picked photos only; camera shots still go into the gallery as ADR 75 says.

## Context

Eric reported that "Choose photo" on Progress photos opened Google Photos and left a second copy of each photo on the phone. Two causes:

- `image_picker`'s `pickMultiImage` sends `ACTION_GET_CONTENT` unless the app opts into the Android Photo Picker, and on his phone Google Photos answers that intent.
- `PhotoAlbum.add` saved every picked photo through `GalleryShelf.put`, which inserts a shrunk copy under `Pictures/Repsilon/Body/<group>`: a new MediaStore row beside the original.

## Decision

- Progress photos' "Choose photo" and a group's chosen thumbnail open the system Photo Picker (`MediaStore.ACTION_PICK_IMAGES`, `Gallery.kt` `pickIntent`), or `ACTION_OPEN_DOCUMENT` on a phone without it. Meal photos keep `image_picker`; they were out of scope.
- `onPhone` in `flutter/lib/account/linked_shelf.dart` decides link or copy from the URI alone: the picker's local provider (`com.android.providers.media.photopicker` in the path) or the media documents provider means the photo is on this phone. Such a photo is linked when `takePersistableUriPermission` also succeeds (`Gallery.hold`). Anything else, such as a photo only in Google Photos' cloud, is copied.
- A link is a row in `filesDir/progress/links.json` (`uri`, `name`, `folder`). The name is a time-name like every progress photo, so the photo sorts and groups the same way. `links.json` also lists under `gone` the URIs whose original no longer opened at the last check, so the viewer's note is right before this run's checks finish.
- The app keeps its own copy of every linked photo in `filesDir/progress/linked/<folder>/<name>` and always shows that copy (Eric, 2026-12-20). A photo must not vanish from the album when its original goes: Google Photos' "Free up space", a manual delete, or Android dropping the oldest persisted grant past its per-app cap (about 512). An earlier version of this PR kept the copy in the app's cache and deleted it when the link failed, so the frame went empty; the cache was also the system's to clear.
- The copy is made by `Files.shrinkPhoto`, the same as every progress photo: a JPEG at quality 82 whose long edge is at most 1440 px. A 3:4 portrait at 1440 px is 1080 x 1440, which fills the width of a 1080 px phone such as Eric's S21 at one image pixel per screen pixel in the full-screen viewer, so the copy looks the same as the original there and costs a few hundred KB, not the original's several MB. `Gallery.kt` `copy` writes it to `<name>.part` and renames it, so a killed write never leaves a cut-off copy that is then kept for good. Each run of checks first deletes any file in `progress/linked/` that no link names (a `.part`, a `.raw`, or a copy whose link went), never one a link names. When `links.json` did not read (kept aside as `.bad`) or was missing while `progress/linked/` held copies, only `.part` and `.raw` files are deleted, then and after every restart (`keepStrays` in `links.json`), so those copies stay restorable with the `.bad` file; for a gone original they are the only ones.
- Whether a link's original opens (`Gallery.open`) and making its copy (`Gallery.copy`) are separate calls. A copy that fails while the original opens leaves the link as it was, not gone, and the next check tries again.
- `LinkedShelf.refresh` reads the gallery, then starts the links' checks without waiting for them, so start-up does not grow with the number of links. The frames show the copies at once; when a check finds a change (an original gone or back, or a copy made), the shelf saves `links.json` and tells `FoodLog`, which redraws. One run of checks goes at a time. A copy that lands after its link was moved to another group (a rename) is moved with it; one that lands after its link was removed is deleted.
- A link made before the app kept copies gets its copy at its first check while its original opens. Until then, and for good if the original is already gone, its frame is empty.
- A `links.json` that does not parse is renamed to `links.json.bad-<epoch ms>` and kept, so the next save does not overwrite every link and leave their grants held with nothing to release them.
- No kept copy stays out of sight (2026-12-20, the restore path). While `keepStrays` is set, `LinkedShelf` opens by making every copy in `progress/linked/<folder>/<name>` that no link names a link again, before the album reads its photos. Its URI comes from the newest `.bad-<ms>` file whose text still holds an object with that `folder` and `name`, read field by field so a cut-off file still gives the entries before the cut; an entry cut off before its `folder` gives none, since `links.json` always writes one (#382). Failing that, a name that every `.bad` entry gives the same URI, whatever its folder, gives that URI, so a copy whose group was renamed after the `.bad` snapshot still releases its grant on Remove. Its group is the folder the copy is in. A copy no `.bad` file names becomes a link with an empty URI: it is never checked, always shows "The original is no longer on this phone.", and Remove deletes it without releasing a grant. The path deletes no file and keeps every `.bad` file. Every copy then has a link, so `keepStrays` is cleared and the normal sweep runs again. A file nested deeper than one folder under `progress/linked/` is not one the app writes (`folderName` has no `/`): the restore and the sweep both leave it alone, so it neither keeps `keepStrays` set nor is deleted. Tests: the restore tests in `flutter/test/account/linked_shelf_test.dart`.
- A copy goes into `filesDir/progress/copies/<folder>/` (`DirShelf`), never MediaStore or the gallery (Eric, 2026-12-20). It sits in a sub-folder because `moveIntoGallery` moves every time-named file directly in `progress/` into the gallery at each start.
- `LinkedShelf` wraps the gallery shelf, so `PhotoAlbum` and `FoodLog` keep working by folder. Removing a link drops its row, deletes the app's copy and releases the grant, the only way that copy is deleted; the original stays in the camera roll. The viewer's button says "Remove" and the undo bar "Photo removed" for a linked photo. Renaming a group rewrites the links' folder.
- `Gallery.kt` `open` checks a link by querying its URI and opening its file. On Eric's S21 (Android 15) the picker's index still answered the query after the photo was deleted, so the query alone kept a deleted photo on screen.
- A linked photo whose URI no longer opens (deleted, the grant dropped, or a check that fails on the channel) is gone: it stays in `links.json` and keeps showing the app's copy, and the viewer says "The original is no longer on this phone." in the secondary color, with Remove. A link with no copy at all (made before copies, original already gone) is an empty frame that says "This photo is no longer on this phone."; that one is never a group's thumbnail, never in a timelapse and never the camera's guide.

## Backup

- `backup.dart` never touched progress photos. Before this change the gallery was their only backup (ADR 75).
- A linked photo is the user's own camera-roll item, backed up by whatever backs up the camera roll (Google Photos). The app's own copy is not backed up.
- `AndroidManifest.xml` sets `allowBackup="false"`, which turns off Android's cloud backup. On Android 12 and later, device-to-device transfer still runs and follows `data_extraction_rules.xml`. `links.json` and `categories.json` go along in a transfer, but `progress/linked/` does not, so on the new phone each link is an empty frame until it is removed or picked again.
- Uninstalling the app loses `links.json` (no cloud backup), so links vanish while the originals stay in the camera roll.
- Google Photos' "Free up space" removes a backed-up photo's local file, so its link turns gone although the photo is still in the cloud; the app's copy keeps it on screen.
- `progress/copies/` and `progress/linked/` are excluded from both cloud backup and device transfer, as ADR 55 excluded all progress photos while they lived in the app's files. A copied cloud photo still has its original in the cloud, and a linked photo's original is wherever the user keeps it. `flutter/test/settings/backup_rules_test.dart` checks the rule.

## Consequences

- Picking a photo on the phone adds no MediaStore row.
- A copied cloud-only photo is in the app only, and goes when the app is uninstalled.
- Every linked photo takes app storage too, at the size above.
- The caption on Progress photos says where each kind is: "Photos you take are in your gallery under Pictures/Repsilon/Body and back up with it. Photos you choose stay where they are; the app's copy is not backed up and goes when the app is uninstalled." A chosen photo's original stays on the phone or in the cloud; the app's copy, the only one the app holds for a cloud photo, is the part that has no backup.
- Duplicates that the earlier picker flow put into `Pictures/Repsilon/Body` are left alone: deleting the user's media is out of scope.
- Linked photos and copies are not in the `Pictures/Repsilon/Body` folders, so a reinstall does not find them the way ADR 75's gallery photos are found.

## Files

- `flutter/lib/account/linked_shelf.dart`, `flutter/lib/account/progress_photos.dart` (`PhotoAlbum.pick`, `choose`, `thumbnail`, `linked`, `missing`; `ProgressScreen._take`), `flutter/lib/food/gallery.dart` (`pick`, `open`, `hold`, `release`), `flutter/lib/food/food_log.dart` (`free`), `flutter/lib/main.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Gallery.kt`, `Files.kt`, `MainActivity.kt`, `flutter/android/app/src/main/res/xml/data_extraction_rules.xml`
- `flutter/test/account/linked_shelf_test.dart`, `flutter/test/food/fake_media_store.dart`, `flutter/test/settings/backup_rules_test.dart`
