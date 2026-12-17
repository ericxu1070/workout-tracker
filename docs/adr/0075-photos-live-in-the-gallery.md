# 75. Meal and body photos live in the phone's gallery, and the app reads them from there

Status: Accepted (Eric, 2026-12-15). Android only; iOS keeps app storage for now (issue #318). Supersedes where photos are stored in ADR 55 (progress photos private, out of the gallery and every backup, with a one-photo Save to gallery), in ADR 65 (meal photos in the app's `food` folder, with the optional `Pictures/Food` copy behind the Save to gallery setting), and in ADR 71 (each photo's category kept in `categories.json` by file name). Since ADR 80 an ungrouped progress photo lives right in `Pictures/Repsilon/Body`, and a group's chosen thumbnail is `thumbnail.jpg` in its folder.

## Context

Eric, after trying the Wave 8 build: "save the images for meals and body into phones gallery, just pull from there".

Until now each meal and progress photo was a file in the app's private storage. A meal could also be copied to `Pictures/Food` (the Kotlin app's `GalleryExport`, behind Save to gallery). Progress photos stayed private on purpose, with one photo at a time saved to the gallery on request. Uninstalling the app deleted them all.

## Decision

- **The gallery is the only store.** Every new photo is written once, as a MediaStore image (`Gallery.kt`):
  - meal photos go in `Pictures/Repsilon/Meals`;
  - progress photos go in `Pictures/Repsilon/Body/<Category>`, one folder per category, named for it with the characters a file name cannot hold replaced by `-` (`folderName`).
  `DISPLAY_NAME` is the time-based name the app already used (`20300314T080000-0700.jpg`, `_2` for a meal's second photo), so food estimates, the food memory and everything else keyed by that name keep working. The time is also in `DATE_TAKEN` and in the EXIF `DateTimeOriginal` and `OffsetTimeOriginal`, which `shrinkPhoto` now writes from the photo's time. MediaStore takes `DATE_TAKEN` only from the EXIF: on a Galaxy S21 the publish scan left it empty for a JPEG with no EXIF time, and an app's own `DATE_TAKEN` is dropped ("Ignoring mutation of datetaken"). The photos the app shrank before this change have no EXIF time, so the move inserts a copy with the name's time written into its EXIF when it has none (`timedCopy`); without it every old photo would sit at the day of the move in a gallery's timeline. A `Pictures/Food` copy folded in is moved as it is and keeps its own dates.
- **Each write reads back.** A photo is built in the app's cache, inserted as pending, copied, published, then read back. If the name, folder or byte length does not match, the item is deleted and the write fails. This catches MediaStore's `name (1).jpg` renaming of a clash. Its path (`MediaColumns.DATA`, readable again from Android 11; minSdk is 31) is the `File` the screens, the classifier, the camera ghost and `Timelapse.kt` already read.
- **Each build has its own folder** (W10-G, 2026-12-16). Only `dev.gzclp.tracker` and `dev.gzclp.tracker.flutter` use `Pictures/Repsilon`; every other build, the debug and playtest builds included, reads and writes `Pictures/Repsilon Playtest` in its place (`galleryRootOf`, chosen once in `food/gallery.dart` from the package `Files.kt` reports). A test build on Eric's phone then never lists, moves or deletes the photos of the app he uses, and its made-up photos never show in that app.
- **The app lists from the gallery** (`GalleryShelf`). It queries MediaStore by exact folder: `Meals`, and for body photos each folder one level under `Body`. Nothing in the `Pictures/Repsilon` root is read, so the old per-photo Save to gallery copies there are left alone. The list is read at start, when Food or Progress photos opens, after each write, move or delete, and when the app comes back to the front.
  - A photo deleted or moved out in the gallery app is gone from Repsilon at the next read.
  - An estimate whose photo is gone stays in the log and is simply not shown.
- **A category is its folder.** `categories.json` keeps only the order and the empty categories. A folder no category names becomes a category at the end, so a reinstall finds every one. A photo still in no folder keeps the category the file gives it by name (ADR 71). Renaming a category moves its photos to the new folder; it fails, keeping the old name, if they cannot all move, and the photos that did move show as a category named for their new folder. While the photos move, the new folder is not yet taken for a category of its own. Deleting a category deletes its photos from the gallery.
- **Deleting in the app deletes the gallery item.** Undo on a progress photo now holds the delete back for the 8 s of the bar instead of renaming the file. An item an earlier install wrote is deleted, or moved, only through the system's own consent sheet (`createDeleteRequest`, `createWriteRequest`). A refusal keeps it. An item the gallery no longer has counts as deleted or moved: on a Galaxy S21 (Android 15) deleting one throws the same `SecurityException` as another app's photo, and a consent request naming it throws `Invalid Uri`, so `Gallery.kt` asks consent only for items a query still finds.
- **Permissions.** Photos this install wrote need none. After a reinstall or on a new phone they belong to no app, so they need `READ_MEDIA_IMAGES`, or Android 14's partial access (`READ_MEDIA_VISUAL_USER_SELECTED`; `READ_EXTERNAL_STORAGE` up to Android 12L). The app never asks at start. It asks when it has a reason to think photos are hidden:
  - the Food day's log names a meal photo the gallery does not show;
  - Progress photos has no photo at all.
  In either case the page shows "Photos from before?" with "Allow access". After a refusal it says "No access to your photos" and what that means. With partial access it offers "Choose more photos".
- **The move on first start** (`moveIntoGallery`, before the first frame on Android) copies every photo in the app's `food` folder into `Meals`, and every photo in `progress` into its category's folder (by the old `categories.json`, else the first category).
  - An app file is deleted only after its gallery item is inserted and read back with the same name and the length of that timed copy.
  - A meal the Kotlin app had copied to `Pictures/Food`, matched by name, is moved from there to `Meals` when this install owns it and the length matches. Otherwise the app file is inserted and the old copy deleted. Either way the meal is in the gallery once, and its `.uri` sidecar goes.
  - Any failure keeps the app file for the next start. A gallery item already in place with the same length counts as done; one that differs keeps the app file.
- **Size.** Meal and body photos alike are written at the size ADR 65 chose for in-app shots: upright, 1,440 px on the long edge, JPEG quality 82 (`ShrinkPhotoWriter`). A smaller JPEG is copied as it is; anything else is re-encoded.
- **Removed:**
  - the `save_to_gallery` setting and its Settings row; the carry-over drops the Kotlin key;
  - `GalleryExport` and its `Pictures/Food` copy;
  - the progress viewer's Save to gallery;
  - the `progress/` exclusion in `data_extraction_rules.xml`. The photos are no longer in the app's files. What protects them now is the phone's own gallery and its backup settings (below); Once the move is done, `progress/` holds only `categories.json`, category names, which may be backed up with the rest. A photo whose move failed stays in `progress/` until a later start moves it, and until then Android's auto-backup and device transfer can include it.
  The timelapse's Save video into `Movies/Repsilon` stays.

## Privacy

Body photos in the gallery are no longer private to the app. Any gallery or backup app on the phone can see them:

- **Google Photos** backs up the camera folder, plus each device folder whose backup is turned on. With "Back up all device folders" on, it also backs up every new folder, `Pictures/Repsilon/Body/...` included ([Google Photos Help](https://support.google.com/photos/answer/6193313)). Whether that toggle is on by default is not stated there (unconfirmed).
- **Samsung Gallery** syncs the albums chosen under Settings, Accounts and backup, Samsung Cloud, Gallery, Albums to sync, which can be "All albums" ([Microsoft Support](https://support.microsoft.com/onedrive/using-samsung-gallery-with-onedrive)). Samsung's own pages disagree on whether sync starts on by default (unconfirmed). Microsoft says the direct Samsung Gallery to OneDrive sync ends for new links from September 30, 2026.
- **OneDrive's** camera backup uploads the camera roll, plus any folders chosen under "Back up device folders" ([Microsoft Support](https://support.microsoft.com/en-US/onedrive/automatically-save-photos-and-videos-with-onedrive-for-android)).

In short, by default: none of the three is confirmed by its own help page to back up a new `Pictures/` subfolder without the user turning it on. Google Photos does once "Back up all device folders" is on, Samsung Gallery does once "All albums" is chosen, and OneDrive only for folders picked by hand.

So whether body photos leave the phone depends on the user's own sync choices, and "all folders" or "all albums" settings take them along. The Progress photos page says where they are: "They are in your gallery under Pictures/Repsilon/Body, a folder for each category, and back up wherever your gallery does." There is no `.nomedia` file: it would hide the photos from the gallery, which is what Eric asked for.

## Consequences

- Uninstalling the app no longer deletes the photos. A reinstall shows them after "Allow access".
- The first start after the update moves every photo once, and the splash stays up while it does: a few seconds for hundreds of photos (unmeasured on a phone with a real library).
- A `Pictures/Food` copy that an earlier install made, and that this install cannot change, stays where it is. The moved meal is then in the gallery twice, once in each folder; deleting that copy asks the user.
- Progress photos saved one at a time to the `Pictures/Repsilon` root before this change stay there beside their `Body/<Category>` copies.
- Play Store policy limits `READ_MEDIA_IMAGES` to apps whose core use is photos; Repsilon ships outside the Play Store today.
- Partial access on Android 14 cannot be tested on Eric's phone without granting the playtest app his real photos; it is covered by widget tests with a fake MediaStore channel.

## Code paths

- `flutter/lib/food/food_log.dart` (`PhotoShelf`, `DirShelf`, `FoodLog`), `flutter/lib/food/gallery.dart` (`Gallery`, `galleryRootOf`, `GalleryShelf`, `moveIntoGallery`, `folderName`), `flutter/lib/food_ui/photos.dart` (`ShrinkPhotoWriter`, `exifTime`, `GalleryAccessNote`), `flutter/lib/food_ui/food_screen.dart`, `flutter/lib/account/progress_photos.dart` (`PhotoAlbum`, `ProgressScreen`), `flutter/lib/main.dart`, `flutter/lib/app/pages.dart`, `flutter/lib/app/startup.dart`, `flutter/lib/settings/prefs.dart`, `flutter/lib/settings/carryover.dart`, `flutter/lib/settings_ui/settings_screen.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Gallery.kt`, `Files.kt` (`shrinkPhoto`, `timedCopy`, `saveVideo`), `MainActivity.kt` (consent and access requests), `AndroidManifest.xml`, `res/xml/data_extraction_rules.xml`
- `flutter/test/food/gallery_test.dart`, `fake_media_store.dart`, `flutter/test/food_ui/gallery_ui_test.dart`, `flutter/test/demo/play_data_test.dart` (the gate); `flutter/android/app/src/test/kotlin/dev/gzclp/tracker/GalleryTest.kt`, `ShrinkPhotoTest.kt`
