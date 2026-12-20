## 11. Menus

The app has one menu. Chart point pickers are listed with their charts (`charts.*`).

| ID | Item | Kind | Where in Kotlin | Check | Status |
|---|---|---|---|---|---|
| menus.none-else | No other menu, dropdown or popup exists: every other choice is a sheet, a segmented control or a page. The Flutter shell adds one, the Track bubbles (`tabs.track`), drawn by the app, not a platform menu. | control | `ui/StartMenu.kt` (the only menu); `ui/Components.kt` `Segmented` | oracle | `flutter/test/app/static_parity_test.dart`; changed (Eric 2026-12-15, ADR 71): the progress photo camera's self-timer is a dropdown, the app's own `Dropdown` (a chip whose menu drops from it), still no platform menu; `flutter/test/ui/dropdown_test.dart`, `flutter/test/account/progress_camera_test.dart` |
| menus.start-or-log | The Start or log menu on the Workout tab is the only menu; its rows are `workout.start-menu`, `workout.start-menu.options` and `workout.start-menu.dismiss`. In Flutter the Track bubbles are a second menu (`tabs.track`). | control | `ui/StartMenu.kt` `StartMenuButton`, `StartMenuOptions`, `Pane` | widget | `flutter/test/workout/golden_test.dart` (golden start menu) |
