# 55. Progress photos and the gym pass stay on the phone, outside the log

Status: Accepted. New in the Flutter port (Eric, 2026-12-14); the Kotlin app has neither. Where progress photos are stored is superseded by ADR 75: they live in the gallery.

## Context

Eric asked for a place in Account for progress photos and for his gym pass. Progress photos are private: a body photo must not reach the gallery, a cloud backup, Supabase, Social or the log backup by accident. The gym pass is shown at the desk, and a later task puts it in an Android home-screen widget, which is native code that cannot call into Dart and must read the pass where it lies.

## Decision

- **Progress photos** are JPEGs in `filesDir/progress`, named for their time (`20300314T080000-0700.jpg`), the scheme meal photos use, so the folder is their only record and `FoodLog` (`flutter/lib/food/food_log.dart`) lists, adds and names them. They are not events in the log and have no metadata file. A photo's date is its EXIF capture time when it was picked from the gallery and that time is not in the future, else the time it was added. `image_picker` keeps the EXIF through its resize (`ExifDataCopier`).
- `data_extraction_rules.xml` excludes `progress/` from both `cloud-backup` and `device-transfer`, so the photos stay on this phone; `flutter/test/settings/backup_rules_test.dart` reads the rules against `progressFolder`. The page says in one line that the photos go when the app is uninstalled, and "Save to gallery" on one photo is the way out: `Files.kt` `saveToGallery` inserts a copy into MediaStore under `Pictures/Repsilon`, which needs no permission from Android 10 (minSdk is 31).
- Delete hides a photo at once by renaming it to `NAME.jpg.deleted`; Undo renames it back. The file goes when the undo bar does (8 s, a swipe, a new delete or leaving the page), and any `.deleted` file left by a killed app goes the next time the page opens, so a deleted photo never comes back.
- **The gym pass** is three strings in its own Android SharedPreferences file, `repsilon_pass` (`/data/data/dev.gzclp.tracker/shared_prefs/repsilon_pass.xml`), written through `shared_preferences`' legacy SharedPreferences backend, which stores a String as it is (`flutter/lib/settings/store.dart` `openFile`, `passFile`):
  - `gym`: the gym's name, as typed;
  - `number`: the barcode's text, exactly what is drawn and what the scanner read;
  - `format`: one of `code128`, `code39`, `ean13`, `qr`, `pdf417` (`PassFormat.name` in `flutter/lib/account/gym_pass.dart`, and the names `BarcodeScanner.kt` maps to ML Kit formats).
  No pass means none of the three keys. A widget reads them with `context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).getString(...)` and treats a missing key or an unknown format as no pass. The pass is not a log event and is never synced; the default file stays in the backup like the app's other settings.
- **Scanning** reuses the food scanner, Google's code scanner in Play services' own screen. `scan` takes the format names to read and answers the format it read; with no argument it reads the food formats as before. Neither the scanner nor `image_picker`'s camera intent needs the `CAMERA` permission, and the manifest does not declare it (declaring it would make the camera intent fail until it is granted), so there is no permission prompt.
- **Drawing** uses `barcode` (pub.dev, Apache-2.0, by David PHAM-VAN), pure Dart, which turns a number into bars; it brings `qr` (BSD-3-Clause). It is pinned to commit `fc92e4bc` of github.com/DavBfr/dart_barcode, three commits after the 2.2.9 release: 2.2.9 writes the PDF417 left row indicators wrong whenever the row count is not a multiple of 3 (upstream #78, fixed by #79 on 2026-12-04, not yet released), and ZXing C++ and pdf417decoder both refuse those symbols. Move back to the pub.dev release once one includes the fix. `BarcodeView` paints the bars black on a white plate with a 16 dp quiet zone in every palette, each module the largest whole number of device pixels that fits (at least one) with anti-aliasing off, so every bar keeps its width and no grey edge blurs it. `flutter/test/account/gym_pass_test.dart` renders a long sample of each format on the narrowest card (224 dp of bars) at 2x and 3x, reads every module back from the pixels and compares it with a pattern pinned after ZXing C++ decoded those renders to their numbers; ML Kit itself cannot run in a unit test.
- **Full screen** asks `Screen.kt` for `BRIGHTNESS_OVERRIDE_FULL` and `FLAG_KEEP_SCREEN_ON` on the app's window when it opens and clears both when it closes (`State.dispose`, so every way out gives them back). The screen stays on while the pass or a timer holds it (`keepOn`, ADR 54), so closing the pass never lets the screen sleep under a running timer. The window override needs no `WRITE_SETTINGS` and ends by itself when the app leaves the screen.

## Consequences

- Uninstalling the app, clearing its data or moving to a new phone loses the progress photos unless they were saved to the gallery.
- The widget task reads `repsilon_pass.xml` and draws the barcode natively; it needs its own barcode drawing for the same five formats.
- iOS has no gallery save here (`hasGallerySave`); the pass file and the backup rules are Android's.

## Code paths

- `flutter/lib/account/gym_pass.dart`, `flutter/lib/account/gym_pass_ui.dart`
- `flutter/lib/account/progress_photos.dart`
- `flutter/lib/account/account_tab.dart`, `flutter/lib/app/pages.dart` (`AccountKit`), `flutter/lib/main.dart` (`deviceAccountKit`)
- `flutter/lib/settings/store.dart` (`openFile`, `passFile`), `flutter/lib/food/scanner.dart`, `flutter/lib/platform/screen.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/BarcodeScanner.kt`, `Files.kt`, `Screen.kt`, `MainActivity.kt`
- `flutter/android/app/src/main/res/xml/data_extraction_rules.xml`
- `flutter/test/account/gym_pass_test.dart`, `progress_photos_test.dart`, `keep_wiring_test.dart`, `flutter/test/settings/backup_rules_test.dart`; `flutter/android/app/src/test/kotlin/dev/gzclp/tracker/KeptTest.kt`
