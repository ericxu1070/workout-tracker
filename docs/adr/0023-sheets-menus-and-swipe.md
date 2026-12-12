# 23. Sheets, the start menu and swipe rows follow the finger and never lose input

Status: Accepted

## Context

Bottom sheets, the start menu that grows out of its button, and swipe-to-delete rows are the app's main overlays. Each must be catchable mid-motion, keep its contents while it leaves, and keep Back and taps where the user expects.

## Decision

- Sheets: Back closes the sheet only, never the screen or app under it. One value (how far down the sheet sits) is driven by the finger, the entrance and the settle, so each continues from the last position and speed; the entrance uses Apple's sheet curve, keyed on visibility so a sheet reopened while leaving comes back, and leaving takes about two thirds as long. A full-height sheet stops short of the status bar. Above open, its color runs below its bottom edge so no gap opens. Contents keyed on each opening keep their fields while the sheet slides away (a quick log starts blank or from this exercise). A snackbar keeps its last text while it slides away. Account questions live apart from the log's own sheet questions so the two cannot clobber each other. A sheet opened inside a tab's screen draws in a layer `TabFrame` keeps above the floating tab bar, as a sheet over the whole app does: its scrim dims the bar, its pane covers it, and a tap there never reaches a tab. Only the shown tab's sheets are in that layer, because kept tabs stay composed.
- Sheet contents: activity names are lowercased unless they contain a capital after the first letter (HIIT stays HIIT). The duration slider's stop 0 is one step, and its tick stays on the estimate. The first selection after focusing a field widens back to the whole text, because the focusing tap drops a caret. The day's options put the workout itself last, where the button was and the thumb rests.
- Start menu: the closed button hides while the pane is drawn over it with its first option in the same place. The pane starts at the button's pressed scale and eases to full, or cuts with Remove animations on; it is the button's own pill when closed and grows above it, short of the header. Options scroll on a screen too short for them. Taps between options stay on the pane. Only the shown tab owns Back, and leaving the tab closes the menu, because kept tabs stay composed. On close a keyboard gets focus back on the button while a finger lets it go. The menu dims on the same clock as the header, and when an option opens a sheet this scrim fades by as much as the sheet's comes in (240 ms each), because fading independently flashed the page half again as bright.
- Swipe rows: an open row holds the pager still; only an opening drag, or any drag on an open row, is claimed; the projected position (velocity times 0.499, as a scroll decelerates) decides open or closed; the reveal takes the row's own height via `matchParentSize`.

## Consequences

Overlays never swallow a Back or a tap meant for something else, which the start menu and swipe tests check.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Sheets.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/StartMenu.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Swipe.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SheetAndWaterUiTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SheetOverTabBarTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StartMenuTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SwipeDeleteTest.kt`
