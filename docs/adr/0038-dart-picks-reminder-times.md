# 38. Dart picks the reminder times, two weeks ahead

Status: Accepted

## Context

The Kotlin app's `remind/HabitAlarm.kt` decides each reminder when its alarm fires: it reads the log, checks whether today's weigh-in, meal, stretch or water is already in, posts or stays quiet, and works out the next time from what it learned. That code reads the folded log, which in the Flutter port lives in Dart. Running Dart from an alarm needs a headless Flutter engine started from a broadcast receiver, which costs seconds of start-up on every alarm and a second way into the app's state.

## Decision

- Dart computes every time each reminder should fire, from the folded log, the meal photos and the settings (`reminderTimes` in `flutter/lib/app/reminders.dart`), and sends the list per kind through `Alarms.scheduleReminder`. The Android handler keeps the lists in `alarms.json` and arms the first time still ahead; a fired reminder posts and arms the next one. It never reads the log.
- The lists cover 14 days (`reminderDays`). Weigh-in, meal and stretch drop a time whose day already has that entry. Water keeps the half-hourly checks at which the day would still be over 500 ml behind if nothing more were logged, and the handler keeps its 90-minute gap.
- The app sends fresh lists on open, on every return to the front, after every line it appends and after every settings change (`AppModel`), so a logged entry removes its reminder at once.

## Consequences

- Reminders stop when the 14 days run out without the app being opened. The Kotlin app recomputed at each fire and never ran out. Two weeks without opening a habit tracker means its reminders have stopped helping, and the next open sets two weeks more.
- Water reminders are worked out as if nothing more is logged: a cup logged on the desktop while the phone app is closed does not quiet the phone until the app next opens, and likewise for a weigh-in, meal or stretch logged on another device.
- A learned time (weigh-in, stretch, meal slot) moves only when the app recomputes, so it lags by at most one open.
- The times are local date-times read in the phone's zone when each alarm is armed, so a trip across zones keeps 7:00 at 7:00.

## Code paths

- `flutter/lib/app/reminders.dart`
- `flutter/lib/app/app_model.dart`
- `flutter/lib/platform/alarms.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/remind/Reminders.kt`
