# 25. Workout and log screens keep rows still under the thumb

Status: Accepted

## Context

The workout screen is used mid-set with one thumb. Rows must not move as sets are logged, numbers must line up on a 360 dp phone, and the other log screens (cardio, food, history, week) follow the same rules.

## Decision

- The rest timer lives in the fixed bottom bar, never in the list, so logging a set moves no row. One step pill hosts the whole session, so it springs from the last set of one exercise to the first of the next; it is critically damped so it lands without passing, and it travels rather than fading. In an open session each card has its own pill because the card's surface would hide one drawn under the list. A workout just started rises into place drawn only, so every row takes taps from the first frame.
- Layout: the weight column (76 dp) fits a 360 dp phone with the RPE column, and top-sets columns leave the name room. Header labels end where the field digits end. The plate line sits inside its own row so it never reads as the next row's. A full-width row uses the pressed fill without shrinking, so the highlight reaches the card's edges. The "est. 1RM" label lines up with the values' right edge.
- Values: a substitute shows last time's weight as a read-only suggestion, since it has no prescription. An unknown weight leaves the field empty so the check asks for one instead of logging 0. Finish stays quiet until a set is logged, and a session with nothing logged ends without asking whether it counts. A lift done before only at another tier or stage shows no delta and no "First time".
- Navigation inside the log: a page closes when its last exercise is deleted. A split made from an exercise's page stays there and offers the new split's days; made from the exercise sheet, the sheet reopens on its days. Tapping a split row chooses it while its chevron opens the editor. Exercise page views are 0 Weight, 1 Per body weight, 2 Percentile (competition lifts only).
- Dates: the food day and history week are stored as null to mean "follow today" so the screens roll over at midnight (Sunday midnight for the week). A past day's drink is stamped at the current time of day on that date. Cardio's clock steps down a size at 10 hours to stay on one line; during a lift only past cardio can be logged. A cardio notification swiped away is posted again on resume, since Android 14 lets users dismiss non-service notifications.
- Fields re-request `bringIntoView` as the keyboard slides up so they end above it. The status bar inset sits outside the scroll; a page with no bottom bar still clears the floating tab bar. Food's steppers are one full-width row each, because two side by side hid their plus buttons.
- Library search keeps a three-letter query's "s" ("abs" is not "ab"). The next likely lift day is the median of past gaps. Chart taps map to bars by the chart's real geometry, and a tap near the right edge picks the last bar.

## Consequences

Anything added to the workout list must not change row positions while a set is logged.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/AppModel.kt`
- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Cardio.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Food.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/OpenSession.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Settings.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/TopSets.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Week.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/CardioUiTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/LibraryTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/LikelyDaysTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/ChartTouchTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StepPillTest.kt`
