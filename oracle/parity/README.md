# Parity inventory of the Kotlin app

Everything a user can see, touch or get from the Kotlin app (`app/`), so the Flutter port (`flutter/`) can be checked against it item by item (ADR 37). Each row is one item:

- **ID**: a short, stable `screen.item` name. Rows keep their ID when their wording changes.
- **Item**: one sentence in the term-table words of `DESIGN.md` and `README.md`. Quoted strings are the app's exact words; NAME, N, TIME, UNIT and the like stand for values. "..." marks words left out of a quote; "…" is the app's own ellipsis.
- **Kind**: screen, control, sheet, empty state, error, notification, setting, gesture, animation, haptic, accessibility or background.
- **Where in Kotlin**: the file under `app/src/main/java/dev/gzclp/tracker/` and the composable or function.
- **Check**: how the Flutter side proves it. **widget**: a Flutter widget test. **golden**: a golden compared with the Roborazzi still of the same screen. **phone**: only a run on a real phone shows it (system UI, alarms, sensors, the camera). **oracle**: the Kotlin code's output is the expected value (the log digest, or the same pure function on the same inputs).
- **Status**: what proves it in Flutter today: the test, golden or oracle case (its path, with the test or golden name where the path alone does not show it), or **changed (Eric DATE)**: what Flutter does instead, by Eric's decision, and the test that proves it; or **phone**, or **not ported**.

Groups follow the order a user meets them. Group 2b holds what every screen shares. A screen's sheets are listed with the screen; group 10 holds the rest.

## Summary

| Group | Rows | widget | golden | phone | oracle |
|---|---|---|---|---|---|
| [1. Onboarding (first-run setup)](01-onboarding.md) | 27 | 16 | 10 | 1 | 0 |
| [2. The tab bar](02-the-tab-bar.md) | 16 | 9 | 7 | 0 | 0 |
| [2b. Shared controls and screen shell (every screen)](02b-shared-controls-and-screen-shell.md) | 45 | 29 | 8 | 7 | 1 |
| [3. Workout tab and its three parts](03-workout-tab-and-its-three-parts.md) | 55 | 36 | 15 | 4 | 0 |
| [4. Workout in progress](04-workout-in-progress.md) | 23 | 17 | 5 | 0 | 1 |
| [5. History](05-history.md) | 26 | 15 | 11 | 0 | 0 |
| [6. Exercises, a lift's page, body weight and Strength](06-exercises-and-strength.md) | 35 | 23 | 12 | 0 | 0 |
| [7. Food and water](07-food-and-water.md) | 30 | 20 | 5 | 4 | 1 |
| [8. Social](08-social.md) | 31 | 24 | 3 | 1 | 3 |
| [9. Settings and every sub-page](09-settings-and-every-sub-page.md) | 53 | 43 | 6 | 4 | 0 |
| [10. Sheets](10-sheets.md) | 33 | 30 | 1 | 2 | 0 |
| [11. Menus](11-menus.md) | 2 | 1 | 0 | 0 | 1 |
| [12. Notifications](12-notifications.md) | 15 | 1 | 0 | 12 | 2 |
| [13. Launch animation](13-launch-animation.md) | 3 | 0 | 1 | 2 | 0 |
| [14. Widgets](14-widgets.md) | 4 | 3 | 0 | 0 | 1 |
| [15. Background behavior](15-background-behavior.md) | 16 | 1 | 0 | 4 | 11 |
| **All** | **414** | **268** | **84** | **41** | **21** |

| Group | Rows | tested | changed | phone | not ported |
|---|---|---|---|---|---|
| 1. Onboarding (first-run setup) | 27 | 6 | 21 | 0 | 0 |
| 2. The tab bar | 16 | 7 | 9 | 0 | 0 |
| 2b. Shared controls and screen shell (every screen) | 45 | 32 | 6 | 6 | 1 |
| 3. Workout tab and its three parts | 55 | 25 | 27 | 3 | 0 |
| 4. Workout in progress | 23 | 14 | 9 | 0 | 0 |
| 5. History | 26 | 12 | 14 | 0 | 0 |
| 6. Exercises, a lift's page, body weight and Strength | 35 | 7 | 28 | 0 | 0 |
| 7. Food and water | 30 | 6 | 23 | 1 | 0 |
| 8. Social | 31 | 22 | 9 | 0 | 0 |
| 9. Settings and every sub-page | 53 | 28 | 22 | 3 | 0 |
| 10. Sheets | 33 | 22 | 9 | 2 | 0 |
| 11. Menus | 2 | 1 | 1 | 0 | 0 |
| 12. Notifications | 15 | 6 | 8 | 1 | 0 |
| 13. Launch animation | 3 | 1 | 0 | 2 | 0 |
| 14. Widgets | 4 | 1 | 3 | 0 | 0 |
| 15. Background behavior | 16 | 13 | 1 | 2 | 0 |
| **All** | **414** | **203** | **190** | **20** | **1** |

| Kind | screen | control | sheet | empty state | error | notification | setting | gesture | animation | haptic | accessibility | background |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Rows | 52 | 148 | 44 | 11 | 10 | 15 | 29 | 20 | 20 | 7 | 21 | 37 |

### Dead weight, for Eric to decide

Nothing here was removed. Each item is code a user never reaches, a second path to the same thing, or a leftover of a removed feature.

1. **Liquid Glass palette and every `p.glass` branch.** Since Loaded motion was cut (#227), `Palettes.resolve` never applies `Palette.glassed`, so the glass sheets, glass bottom bars and scroll edges, the glass Start or log pane, glass segmented tracks, `glassEdge` on pills, `Palette.withGlass` and `Palettes.glass` run only in screenshot tests. `rememberBackdrop` returns null for every theme a user can pick, so `MainActivity.kt`, `Pages.kt` and `ScreenFrame` record nothing. The tab bar is the one glass surface left: `TabFrame` records its own backdrop and the bar draws `glassPane`, `glassLens` and `halo` on it. (`ui/Theme.kt`, `ui/Glass.kt`, `ui/Components.kt`, `ui/StartMenu.kt`)
2. **README screenshots "in Liquid Glass with Loaded motion".** They describe the mode #227 cut. (`README.md`)
3. **`Figure.on` false paths.** `Figure.on` is always true in the app; only the debug `FormBench` and tests set it false. The `if (Figure.on)` guards around Build (`ui/Onboarding.kt`, `ui/Settings.kt`), the "pieces" figure renderer (`ui/FormView.kt` `!Figure.on` branches) and the `Figure.on` branches in `form/` never run for a user.
4. **Save meal photos' second path.** `SettingsScreen` reads and writes `Prefs.saveToGallery` itself when `saveToGallery` or `onSaveToGallery` is null; `MainActivity.kt` always passes both, so the fallback runs only in previews and tests. (`ui/Settings.kt`)
5. **`remind/WeighIn.kt`.** `WeighIn.schedule` and `WeighIn.dismiss` are one-line wrappers over `HabitAlarm`, "kept for backward compatibility", and `WeighInReceiver` now receives every reminder kind and the boot broadcasts, not just the weigh-in. The manifest comment names only the weigh-in reminder.

### Conflicts and drift

1. **DESIGN rule 6 against ADR 22.** DESIGN.md says "nothing zooms from the tap", but the exercise list's rows still zoom into a lift's page (`ui/Library.kt` `FigureRow` calls `zoomSource` and `zoom?.arm`; `ui/BackStack.kt`), as ADR 22 decided. The port follows Kotlin for `exercises.row-zoom` (ADR 102).
2. **DESIGN rule 8 against the Exercises filters.** "A filter chip is ... never a pill", but the Exercises tab's "All muscles" / "All equipment" filters are `CircleShape` pills (`ui/Library.kt` `FilterPills`). They open a sheet rather than toggle, which may be why. Row `exercises.filters`.
3. **README volume groups.** The README lists Chest, Back, Quads, Hamstrings, Shoulders, Arms, Core; the code groups Chest, Pull, Shoulders, Legs, Arms, Core.

### Believed Kotlin bugs

1. **"Allow notifications" can do nothing.** The row only launches the `POST_NOTIFICATIONS` request. On Android 12 (the app's minSdk is 31), or once the user refused it for good on 13 and later, nothing happens and the row stays; there is no fallback to the app's notification settings. (`MainActivity.kt` `allowNotifications`) Row `settings.allow-notifications`.
2. **A rest running across a reboot is lost.** The rest alarm is an elapsed-time alarm and the boot receiver re-arms only reminders, so a phone restarted mid-rest never gets "Rest over" or its vibration; the bottom bar's rest still ends on time, since it reads the saved end. Minor. (`rest/RestAlarm.kt`, `remind/HabitAlarm.kt` `onReceive`) Row `bg.reboot`. Flutter fixes it: the boot receiver arms a rest that still runs again (ADR 83).

### Coverage

- **Composables.** Every one of the 226 `@Composable` functions in `ui/*.kt` and `MainActivity.kt` is named, with its own file, in at least one row's "Where in Kotlin" cell. None is left out. The only ones a user cannot reach are the glass and `Figure.on` false branches inside them (dead weight 1 and 3), not whole composables.
- **Screenshot tests.** The 31 `*Shots.kt` files under `app/src/test` and `app/src/testDebug` render 66 of those composables and 118 named stills. Every still and every test maps to rows ("Screenshot stills", near the end), and every row marked golden has a still behind it.
- **Settings.** Every settings row has its values and its default (group 9), with the keys and defaults from `Prefs.kt`.
- **Rules.** The 320 dp / 200% text rule (`design.label-fit`), the motion rules in DESIGN.md (`design.*`, `shell.push`, `shell.sheet`, `shell.reduce-motion`), every "No X yet" empty state, every confirmation sheet and undo bar, every notification with its action, every permission prompt, every gesture, and the TalkBack labels of icon buttons have rows.

Other sections: [Screenshot stills](screenshot-stills.md), [G5 platform list](g5-platform-list.md).
