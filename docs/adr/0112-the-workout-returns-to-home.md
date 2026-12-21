# 112. A workout opens from Home or the + menu and closes back to Home

Status: Accepted (Eric, 2026-12-20). Flutter port. Amends ADR 83 (the workout page), ADR 88 (Train again) and ADR 98 (where Upcoming opens from).

## Context

Eric: "starting a workout and then ending it lands on an old Workout page that no button seems to reach any more." The workout page (`WorkoutFlow`) showed the Lifting page (`LiftingScreen`) whenever no workout ran: the next day's exercises and weights, the streak line, the Upcoming row and its page, and a Start or log menu. Since ADR 83 the + menu's Quick log and Top sets open their sheets over the tab shown and Program starts the workout as the page opens, so the Lifting page was left as a dead end: End workout, Finish on Top sets and Still lifting's Finish all landed on it, and Back returned to whatever tab the page was opened over.

Routes into the page before this change:

- End workout, Top sets' Finish and Still lifting's Finish workout, from the open workout (`flow.dart`).
- Home's Train again (`onStart(false)` with no workout running).
- The + menu's Workout bubble and Program, Home's Start workout and Resume workout, the workout bar, onboarding's first workout, and the rest notification's tap (`dev.gzclp.tracker.OPEN_WORKOUT`, `RestAlarm.kt`, which opens it only while a workout runs). These all start or show a running workout.
- The home screen widgets (`quicklog/QuickLogWidget.kt`, `pass/`) do not open it.

## Decision

- **The workout page shows only a running workout.** With no workout running it closes itself (`WorkoutFlow._leave`), once any start it was opened with has written. It never shows a page of its own.
- **Leaving lands on Home.** However the page closes (its Back, the system Back, End workout, Finish), `Pages.workout`'s `onLeave` selects the Home tab, where today's card shows the finished workout (Done for today). A notification that pops it on its way to another page still lands on that page's tab, since it selects its tab after the pop.
- **Workouts start from the + menu.** Home's Start workout and Resume workout stay. Train again on Done for today opens the + menu instead of a page.
- **Upcoming moves to Home (Eric, 2026-12-20).** Its row sits under today's workout once the program has started, and opens the Upcoming page as before (`Pages.upcoming`).
- **Removed with the Lifting page:** the Start or log menu (`StartMenu`), the streak line (`StreakRow`; Home's header shows the streak), and the flow's own Quick log and Log top sets. Before a workout starts, a weight is no longer set from a list of the day's exercises, and that list's strength suggestion goes with it. A weight is set at the first set (ADR 88), on Upcoming or in Settings, and the suggestion shows in the workout and on Upcoming.

## Consequences

- No button leads to a page with no workout on it. Proofs: `flutter/test/app/back_test.dart` (End workout lands on Home, Back from a workout opened over Progress lands on Home, Train again opens the + menu), `flutter/test/home/home_test.dart` (the Upcoming row), goldens `home-*` and `home-learned-*`.
