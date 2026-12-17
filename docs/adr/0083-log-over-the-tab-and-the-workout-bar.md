# 83. Quick log and Top sets open over the tab; a workout bar and one workout notification follow an open workout

Status: Accepted (Eric, 2026-12-16). Flutter port. Supersedes ADR 49's bullet on `WorkoutAction` (the workout page running Quick log, Program or Top sets once it opens). Replaces the "Rest countdown" notification of `notif.rest-countdown`.

## Context

After trying the Wave 9 build, Eric wrote: "quick log and log top sets as well as start workout shouldn't open on the workout page, I was thinking quick log opened the sleector on the home page, same with top sets, and start workout from program should just open the workout page, you can close out easily, but maybe there should be a lingering thing filling up horizontally the page above the menu bar on the bottom maybe same height smae width above the menu bar showing the current rest time if there is resting, then what set is next, and elapsed time, so the person always can easily go back to the workout page, sometimes I scroll twitter while doing the workout so the notifcation once rest is up is good too, also for quick log i usually log 1 set at a time instead of 3 so make the default 1".

Then, on the bar not showing on pushed pages such as Food: "thats fine bcause I wouldnt be logging food while working out, but there stil lshould be a silent persistent notificatoin there to countdown rest time and workout elapsed time and buzz whenever rest is up".

## Decision

- **Quick set** (Track, Workout's three) opens the Quick log sheet over the tab shown. A log there writes the same `Commands.quickLog` lines as Home's Quick log and shows the same undo bar. The workout page is not opened.
- **Top sets** opens a sheet over the tab shown with the day's lines (`TopTable`, the rows of the Top sets page), Add exercise, and Cancel or Finish. Nothing is written until the first line is logged: then the session start and that line go in together, the same events the Top sets page writes. Closing the sheet keeps the session open, and the workout bar shows it. Finish asks How long? in the sheet (`howLong`, shared with the page) and ends it. A session closed with no line logged is discarded. While cardio runs, the sheet says "Stop cardio to log top sets." and writes nothing.
- **Program** opens the workout page and starts the workout there (`Pages.workout(start: true)`), through the page's own start flow, so the starting-weight sheet still asks first and cardio still makes the start refuse.
- **Quick log starts at 1 set** (`quickSetsDefault`), from every place it opens, placeholder "1". Reps, seconds and weight still come from the last logged sets. A one-set line has the same shape as the first line of a three-set log.
- **The workout bar.** While a workout is open, a glass bar of the tab bar's width and height sits `Space.sm` above it on every tab (`WorkoutBar`). It shows the rest left in the accent while resting, the next set's weight × reps over its exercise (or "Every set logged"), and the time so far. For top sets, which have no clock, it shows "Top sets" over the first unlogged line. A tap opens the workout page. It is in the shell only, so a pushed page (Food, a lift's page, the workout page) covers it, as do sheets, and it steps aside while the keyboard is up. The undo bar and the Track menu rise above it. Its text shrinks together, never below its 100% size, until both lines fit, so it holds at 320 dp and 200% text.
- **One workout notification.** While a workout with a clock is open, `RestAlarm` keeps one ongoing notification (id `Notice.REST`) on the new channel "Workout": no sound, no vibration, no badge, shown on the lock screen like Quick log (ADR 62). It shows the day's title and "Elapsed TIME", and while resting the set's label and the rest counting down, on the system's chronometers, so the app never wakes each second. Dart sends the workout with `syncWorkout` when it opens, changes or ends, and on each return to the app. The workout and the armed rest live in `AlarmStore`, so the boot receiver puts the notification back after a reboot and arms a rest that still runs again (`RestAlarm.restore`), which fixes parity's believed Kotlin bug 2; a rest that ran out meanwhile is dropped. The old "Rest countdown" channel is deleted.
- **Rest over** still comes from the exact, idle-allowed alarm and `RestAlarmReceiver`, without the Flutter engine, so it posts over any app in front. It takes the workout notification's place on the high "Rest over" channel and buzzes once through that channel's vibration (450-200-450-200-450 ms). The receiver no longer drives the vibrator itself, so the buzz follows the phone's notification settings. W10-B's Haptics setting governs only in-app haptics. With no workout open, "Rest over" clears on tap.
- **Lean.** No Lean model states where a Track action lands: `Nav/Shell.lean` models only `noticeTab`, and `Menu/Machine.lean` models haptics and picks. So no theorem changes.

## Consequences

- The bar is not on pushed pages. Eric accepted that for Food; the notification covers the time away.
- A user who turned the "Rest over" channel's vibration off in the system settings gets no buzz; before, the receiver buzzed anyway.
- Clearing a logged line in the Top sets sheet has no undo, as on the Top sets page.

## Code paths

- `flutter/lib/main.dart` (`_trackOptions`, `_logLayer`, `_barRoom`), `flutter/lib/app/workout_bar.dart` (`WorkoutBar`, `workoutBarText`, `setDetail`)
- `flutter/lib/workout/top_sets.dart` (`TopSetsSheet`, `TopTable`, `howLong`), `flutter/lib/workout/pickers.dart` (`quickSetsDefault`, `QuickLogSheet`), `flutter/lib/workout/flow.dart` (`WorkoutFlow.start`, `restOf`), `flutter/lib/workout/session.dart` (`nextSet`)
- `flutter/lib/platform/alarms.dart` (`syncWorkout`), `flutter/lib/app/app_model.dart` (`resumed`, `_published`)
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/rest/RestAlarm.kt`, `res/layout/notice_workout.xml`, `Alarms.kt`, `remind/Reminders.kt` (`WeighInReceiver`, which calls `RestAlarm.restore`)
