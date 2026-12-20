# 62. Every notification id comes from one table

Status: Accepted. Changed in the Flutter port (Eric, 2026-12-14, #292); the Kotlin app keeps its collision. Quick log's channel changed (Eric, 2026-12-15).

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

- **Quick log is quiet and alerting** (Eric, 2026-12-15). This replaces the channel paragraph of ADR 66. At `IMPORTANCE_LOW` (channel `quick_log_low`) Android counts Quick log as a silent notification, and Eric's phone hides silent notifications on the lock screen, so Quick log and its Gym pass action never showed there. Quick log now posts on `quick_log_quiet` at `IMPORTANCE_DEFAULT`, with no sound (`setSound(null, null)`), no vibration, no badge and `VISIBILITY_PUBLIC`, and keeps `setOnlyAlertOnce(true)`. A channel's importance cannot be raised once it exists, so `QuickLog.show` deletes both old channels, `quick_log` and `quick_log_low`, before it creates the new one.
- **No `setSilent`.** In AOSP `android15-release` (the phone runs Android 15, API 35), `Notification.Builder.setSilent` is `@hide`, so the platform builder Quick log uses cannot call it, and `NotificationCompat` is not a dependency of the app. What it does: it sets `GROUP_ALERT_SUMMARY`, clears sound and vibration, and puts an ungrouped notification in the group `"silent"` (`Notification.GROUP_KEY_SILENT`), which mutes it through `Notification.suppressAlertingDueToGrouping` in `NotificationAttentionHelper`. It does not move the notification between sections: SystemUI's `HighPriorityProvider.isHighPriority` puts a notification among the alerting ones when its ranking importance is at least `IMPORTANCE_DEFAULT`, whatever its group. The channel already makes no sound or vibration, and importance `DEFAULT` never peeks (that needs `HIGH`), so Quick log stays ungrouped and gets the same quiet without the hidden call. On the lock screen, `KeyguardNotificationVisibilityProvider.shouldHideIfEntrySilent` shows a notification that `isExplicitlyHighPriority` (importance at least `DEFAULT`) whatever the hide-silent setting, which is the rule that hid Quick log at `LOW`. The system stores a channel's `VISIBILITY_PUBLIC` from the app as no override (`PreferencesHelper.createNotificationChannel`), so the notification's own `VISIBILITY_PUBLIC` is what puts its content on the lock screen.

## Consequences

- `NoticeIdsTest` posts every notification at once and checks that each keeps its own id, and that no two entries of the table share one.
- `WidgetsTest` checks the channel's importance (`DEFAULT`), sound (none), vibration (off), badge (off) and lock screen visibility (public), that the notification is ungrouped and alerts once, and that both old channels are gone after a show.
- Quick log now shows a status bar icon, as every alerting notification does, and sits among the alerting notifications in the shade, above the silent ones.
- A user who changed the old channel's settings in Android loses them: the new channel starts at the app's defaults.
- A cardio notification the Kotlin app posted under id 3, if it is still showing after the update, stays until a meal reminder replaces it or the phone restarts; the Dart app posts its own under 8.

## Code paths

- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Alarms.kt` (`Notice`), `cardio/CardioNotice.kt`, `quicklog/QuickLog.kt` (`CHANNEL`, `OLD_CHANNELS`), `remind/Reminders.kt`, `rest/RestAlarm.kt`
- `flutter/android/app/src/test/kotlin/dev/gzclp/tracker/NoticeIdsTest.kt`, `WidgetsTest.kt`
- AOSP `android15-release`: `core/java/android/app/Notification.java` (`Builder.setSilent`, `suppressAlertingDueToGrouping`), `services/core/java/com/android/server/notification/NotificationAttentionHelper.java`, `packages/SystemUI/src/com/android/systemui/statusbar/notification/collection/provider/HighPriorityProvider.java`, `.../notification/interruption/KeyguardNotificationVisibilityProvider.kt`, `services/core/java/com/android/server/notification/PreferencesHelper.java`
