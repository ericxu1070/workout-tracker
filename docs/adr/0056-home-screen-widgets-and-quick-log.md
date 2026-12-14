# 56. Home-screen widgets and the Quick log notification only open the app

Status: Accepted. New in the Flutter port (Eric, 2026-12-14); the Kotlin app has neither.

## Context

Eric asked for Android home-screen widgets, above all for his gym pass, and for logging weight and food from a widget or from a notification that stays, as the iOS app he compared with does. The log is written only by the Dart app, through `AppModel.apply`, and the gym pass lives in its own SharedPreferences file (ADR 55).

## Decision

- **Nothing native writes the log.** Every widget button and notification action is a `PendingIntent` that opens `MainActivity` with an action, the path the reminders already use: `Alarms.take` hands the action to Dart once (`takeAction`), and `_act` in `flutter/lib/main.dart` opens the page. The actions are `LOG_WEIGHT` (the weigh-in sheet over Home), `LOG_FOOD` (the food page over Home, as Track's Log food) and `OPEN_PASS` (Account, then the pass full screen at full brightness, or Add gym pass when there is none). Dart picks between the pass and Add gym pass from the store when the tap arrives, so a widget drawn before a change still lands right.
- **Three widgets,** each an `AppWidgetProvider` with a RemoteViews layout, no Glance (it needs the Compose compiler in the Flutter module):
  - *Gym pass* (2 by 1, `PassWidget`): a barcode mark by the gym's name, or by "Add your gym pass".
  - *Gym pass barcode* (4 by 2, `PassBarcodeWidget`): the gym's name over the barcode on a white plate in every palette. Where the bars cannot be drawn (no pass, no module grid yet, or too narrow) it shows what the small widget shows.
  - *Quick log* (4 by 1, `QuickLogWidget`): Log weight and Log food.
  Labels are 15 sp and shrink to fit their box, down to 10 dp, rather than cut, so large text and small widgets keep whole words. Colors are the phone's own (`system_neutral1`, `system_accent1`, `system_accent2`), corners the launcher's (`system_app_widget_background_radius`, `system_app_widget_inner_radius`), so the widgets sit with the others on the home screen.
- **The barcode is encoded in Dart and painted natively.** Dart turns the number into a module grid (`PassFormat.modules`, the same `barcode` encoder `BarcodeView` draws and `gym_pass_test.dart` checks against patterns ZXing C++ decoded) and hands it over the `dev.gzclp.tracker/widgets` channel with the number and format it was made for. `PassWidgets.kt` keeps it in `files/pass_modules.json`, ignores it when the pass file's number or format differs, and paints it at the largest whole number of pixels per module that fits the widget at its smallest size (`OPTION_APPWIDGET_MIN_WIDTH` and `_MIN_HEIGHT`), at least 2, with the quiet zone (10 modules each side of a row of bars, 4 round a block), black on white, so no bar is resampled. Drawing natively from the number would need QR and PDF417 encoders in Kotlin, or ZXing as a new dependency, and a second encoder that could disagree with the one the app shows. This replaces ADR 55's expectation that the widget draws the barcode natively from the number.
- **Refresh.** Only Dart changes the pass, so `main.dart` sends the grid whenever `PassStore` changes and once at every start, which also gives a pass saved before this update its grid. `onUpdate` covers a new widget and a reboot, and `onAppWidgetOptionsChanged` redraws a resized barcode widget.
- **The Quick log notification** is off by default and turned on in Settings, Reminders, "Quick log in notifications". It is ongoing, has Log weight and Log food actions, and posts on the `quick_log` channel at `IMPORTANCE_MIN` ("only shows in the shade, below the fold"), the lowest importance that still shows (`IMPORTANCE_NONE` does not show). It has no sound, no vibration and no badge. The on state is kept in `AlarmStore`, so `WeighInReceiver` puts it back after a reboot or an update. Turning the switch off cancels it. Turning it on asks for notifications, then posts once they are allowed, and every return to the app posts it again (`AppModel.resumed`). A channel's importance cannot be changed by the app once the channel exists, so a later change of importance needs a new channel id.
- **What Android 14 to 16 allow.** From Android 14 a user can swipe away an ongoing notification posted with `setOngoing(true)`. It still stays when the phone is locked and when the user taps Clear all. The exceptions (CallStyle, media, enterprise device policy apps, the default Search Selector) do not apply here, and holding the notification with a foreground service would keep a service running all day for two buttons. The Android 15 and 16 behavior-change pages (all apps, and apps that target them) list no change to ongoing notifications. So a swiped Quick log stays away until the app next comes to the front, which posts it again; there is no delete intent that reposts it at once.

## Consequences

- At `IMPORTANCE_MIN` the notification sits collapsed at the bottom of the shade, with no status bar icon; its two actions show once it is expanded. If that proves too hidden, `IMPORTANCE_LOW` on a new channel id shows it expanded among the silent notifications.
- The barcode widget shows bars only after the app has run once with the pass; until then it shows the gym's name and opens the pass.
- On a widget too small for 2-pixel modules, the barcode widget shows the small widget's content instead of a barcode a scanner might not read.
- iOS has no widget and no Quick log here; its alarms channel answers `syncQuickLog` with nothing, and Settings hides the switch (`hasQuickLog`).
- Robolectric loads the app's resources in unit tests (`testOptions.unitTests.isIncludeAndroidResources`).

## Code paths

- `flutter/lib/account/gym_pass.dart` (`PassFormat.modules`), `flutter/lib/platform/home_widgets.dart`, `flutter/lib/platform/alarms.dart` (`NoticeAction`, `syncQuickLog`), `flutter/lib/main.dart` (`_act`, `main`)
- `flutter/lib/settings/prefs.dart` (`quickLog`), `flutter/lib/settings_ui/settings_nav.dart`, `flutter/lib/settings_ui/settings_screen.dart`, `flutter/lib/app/app_model.dart` (`syncQuickLog`), `flutter/lib/platform/features.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/pass/PassWidgets.kt`, `quicklog/QuickLog.kt`, `Alarms.kt`, `MainActivity.kt`, `remind/Reminders.kt`
- `flutter/android/app/src/main/res/layout/widget_*.xml`, `res/xml/widget_*.xml`, `res/values/widgets.xml`, `res/values-night/widgets.xml`, `AndroidManifest.xml`
- `flutter/test/account/gym_pass_test.dart`, `flutter/test/platform/home_widgets_test.dart`, `flutter/test/onboarding/notice_action_test.dart`, `flutter/test/settings_ui/settings_test.dart`; `flutter/android/app/src/test/kotlin/dev/gzclp/tracker/WidgetsTest.kt`
