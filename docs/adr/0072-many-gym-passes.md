# 72. As many gym passes as you want, each widget showing its own

Status: Accepted. New in the Flutter port (Eric, 2026-12-15); the Kotlin app has no gym pass. Extends ADR 55 (where the pass is kept) and ADR 66 (the pass over the lock screen).

## Context

On the Account tiles Eric asked: "should be able to add as many barcodes as you want". ADR 55 kept one pass as three strings, and the widgets, Quick log and the lock screen's `PassActivity` read those strings natively, so a change of shape must reach the native readers too, and the pass saved before it must not be lost.

## Decision

- **Storage.** The passes stay in the SharedPreferences file `repsilon_pass` (ADR 55), outside the log and never synced, so the log format is unchanged. The key `passes` holds one JSON string, a list in the user's order of `{"id", "gym", "number", "format"}`, all strings, `format` a `PassFormat.name`. One string means a reorder or a delete is one write and is never half done. `last` holds the id of the pass shown last.
- **Ids.** A pass's `id` never changes: renaming, changing the barcode or moving it keeps it, so the widgets and `last` point at the same pass. A new pass's id is the time it was added, in microseconds, base 36.
- **Migration.** While `passes` is missing, the strings `gym`, `number` and `format` read as one pass with id `0`, in Dart (`PassStore.passes`) and in Kotlin (`PassWidgets.passes`) alike, so widgets, Quick log and the lock screen keep the pass even before the app first runs after the update. The first write of the list removes the three strings, so a deleted pass never comes back from them. An empty list is no passes. A pass whose format this build does not know is skipped.
- **The module grids** go over the widgets channel as one call, `passes`, a list of `{number, format, cols, rows, cell, bits}` for every pass whose number its format draws; `pass_modules.json` holds that list, and a pass finds its grid by number and format. The single grid the old call wrote still reads until Dart sends the list.
- **Account's tile** shows the first pass's barcode, with the count in a pill at its corner when there are two or more, the way the Progress photos tile shows the newest photo with its count; the label is "Gym passes" then. A tap opens the list, or Add gym pass while there is none. The hold to edit (ADR 67) goes: the list and the full screen hold every edit.
- **The list**, "Gym passes", has a row for each pass, its name and its barcode's kind, which opens it full screen, and Add gym pass. Edit, at the top right, moves and deletes passes with the house's `EditRows`. Renaming and a new barcode are on the pass's own page, from Edit on the full screen.
- **Full screen** is one page per pass, swiped with `SpringPages`, "N of M" beside Edit, opening on the pass tapped in the list, else the pass shown last. The brightness and the screen kept on hold for the whole screen, not per page. Each page turned to becomes `last`.
- **The lock screen's `PassActivity`** shows the same passes and nothing else: a fling turns to the next or previous pass, as do the accessibility actions scroll forward and backward, and "N of M" shows under the name. It opens on the pass its intent names (a widget's), else `last`, and writes `last` as it turns. It still has no clickable view and starts nothing. Because the lock screen can write `last` while the app runs, `PassStore.reload` rereads the file (`SharedPreferencesWithCache.reloadCache`) before the app's full screen opens.
- **Widgets.** Each widget instance shows the pass picked for it in `PassPickActivity`, the widgets' configuration activity (`android:configure`, `widgetFeatures="reconfigurable"`), which the launcher opens when the widget is placed and from the widget's settings. It lists the passes and marks the one the widget shows now. With one pass or none there is nothing to pick, and it returns at once. Picks live in their own file, `repsilon_pass_widgets`, the widget id to the pass id, which only Kotlin reads or writes; a widget's pick goes when the widget is deleted. A widget with no pick, every widget placed before this change among them, shows the first pass, as does a widget whose pass was deleted. A widget's tap opens `PassActivity` on its own pass; each pass's intent carries its own identifier, so widgets never share one `PendingIntent`.
- `PassPickActivity` is not `showWhenLocked`: the manifest test still finds `PassActivity` the only activity shown over the lock screen.
- Quick log is unchanged: its body and Gym pass action open `PassActivity` on the pass shown last.

## Consequences

- An app older than this one, restored over the list, would see no pass: it reads only the three strings.
- The launcher, not the app, decides when to offer the configuration activity; some launchers skip it on placement, and the widget then shows the first pass until it is reconfigured.
- `PassPickActivity` can be tested only in Robolectric here; placing a widget on Eric's phone is ruled out.

## Code paths

- `flutter/lib/account/gym_pass.dart` (`PassStore`), `gym_pass_ui.dart` (`PassScreen`, `PassListScreen`, `PassEditScreen`), `account_tab.dart` (`AccountTiles`), `flutter/lib/app/pages.dart`, `flutter/lib/platform/home_widgets.dart`, `flutter/lib/settings/store.dart` (`reload`)
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/pass/PassWidgets.kt`, `PassActivity.kt`, `PassPickActivity.kt`, `AndroidManifest.xml`, `res/xml/widget_pass.xml`, `res/xml/widget_pass_wide.xml`, `res/layout/activity_pass.xml`, `activity_pass_pick.xml`, `pass_pick_row.xml`
- `flutter/test/account/gym_pass_test.dart`, `tiles_test.dart`, `keep_wiring_test.dart`, `keep_shots_test.dart`, `flutter/test/platform/home_widgets_test.dart`, `flutter/test/onboarding/notice_action_test.dart`; `flutter/android/app/src/test/kotlin/dev/gzclp/tracker/PassActivityTest.kt`, `PassPickActivityTest.kt`, `WidgetsTest.kt`
