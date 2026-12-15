# 62. Every notification id comes from one table

Status: Accepted. Changed in the Flutter port (Eric, 2026-12-14, #292); the Kotlin app keeps its collision.

## Context

The port copied the Kotlin app's notification ids. The cardio notification used id 3 (`cardio/CardioNotice.kt`), and each reminder used its alarm's request code plus one (`remind/Habit.kt`), which gives the meal reminder 3 as well. So a meal reminder posted during cardio replaced "Cardio in progress" and its Stop action, and starting cardio replaced a meal reminder still in the shade. The ids were constants spread over four files, so nothing showed that two of them matched. Eric will move to the Dart app, so he chose to fix it there only and leave `app/` as it is.

## Decision

- **One table.** `Notice` in `flutter/android/.../Alarms.kt` lists every notification the app posts with its id, and every `notify` and `cancel` takes its id from there:

  | Notice | Id |
  |---|---|
  | REST (countdown and "Rest over") | 1 |
  | WEIGH_IN | 2 |
  | MEAL | 3 |
  | STRETCH | 4 |
  | WATER | 5 |
  | QUICK_LOG | 7 |
  | CARDIO | 8 |

- **Only cardio moves.** The others keep their ids, so a reminder the Kotlin app left in the shade is still replaced or dismissed by the update. Cardio takes 8 rather than 6, which the old plus-one rule would give a fifth reminder.
- **Request codes stay.** `HabitKind.requestCode` (1 to 4) still names each reminder's alarm, because the update replaces the alarms the Kotlin app armed only while the codes match. A reminder's id is the `Notice` of its name, no longer its code plus one.
- **The ids live only in Android.** Dart names notifications by kind over the alarms channel and holds no ids. iOS has no collision: its requests are named by string (`rest`, `KIND-n`) and it posts no cardio or Quick log notification.

## Consequences

- `NoticeIdsTest` posts every notification at once and checks that each keeps its own id, and that no two entries of the table share one.
- A cardio notification the Kotlin app posted under id 3, if it is still showing after the update, stays until a meal reminder replaces it or the phone restarts; the Dart app posts its own under 8.

## Code paths

- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Alarms.kt` (`Notice`), `cardio/CardioNotice.kt`, `quicklog/QuickLog.kt`, `remind/Reminders.kt`, `rest/RestAlarm.kt`
- `flutter/android/app/src/test/kotlin/dev/gzclp/tracker/NoticeIdsTest.kt`
