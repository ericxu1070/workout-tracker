## 13. Launch animation

| ID | Item | Kind | Where in Kotlin | Check | Status |
|---|---|---|---|---|---|
| launch.splash | Launch: the app mark draws in as a stroke over 700 ms (fast out, slow in) on #1A1B26, through the system splash screen. | animation | `Splash.kt`; `res/drawable/splash_draw.xml`; `res/values/values.xml` | phone | phone |
| launch.exit | On a cold start the mark scales to 1.08 while the splash fades over 250 ms (ease 0.32, 0.72, 0, 1); with animations off the splash is removed at once. | animation | `Splash.kt` | phone | phone |
| launch.icon | The launcher icon is adaptive (background and foreground layers, shown in the middle 72 of 108 dp under the launcher's mask) with a monochrome layer for Android 13 themed icons. | screen | `res/mipmap-anydpi/ic_launcher.xml`; `AndroidManifest.xml` | golden | `flutter/test/app/static_parity_test.dart` |
