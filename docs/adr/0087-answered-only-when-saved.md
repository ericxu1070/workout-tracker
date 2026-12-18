# 87. The profile card's items leave only when answered; reminders start off; nothing shows through the workout bar

Status: Accepted. Flutter port (W12-E, Eric 2026-12-17). Amends ADR 86's profile card and ADR 83's workout bar.

## Context

A phone audit of build `eb1738c87` found, on Home after the setup: opening Your body and backing out with no change took it off "Finish your profile", and that page had Male and Athletic chosen already and no Save; opening Reminders took it off too; Weigh-in and Meals reminders were on without being asked, and there was no workout reminder; Body weight opened "Log weight" at a made-up 170.0 lb with "Save 170.0 lb"; and, unscrolled at 360 dp with 115% text, the This week numbers showed through the workout bar's glass.

## Decision

- **An item leaves the card when its answer is saved.** Your body starts with nothing chosen: Gender (Male, Female) and Build (Athletic, Bodybuilder, Normal) are check rows, which can show no choice, where the segmented control cannot. The figure wears each choice as it is made, as it did when each tap wrote the setting, and goes back to the saved body when the page closes. Its birth year starts at the one already saved, if any, since Strength can set it first. A Save at the bottom, off until Gender and Build are chosen, writes all three and `profileBody`, then goes back. Back writes nothing. Reminders is answered by turning any reminder on or off (`SettingsNav.reminder`), not by opening the page. Body weight is answered by the first saved weigh-in, as before. Not now still puts the whole card away.
- **Reminders start off on a fresh install.** At open, an install with no log and no Weigh-in or Meals reminder ever set writes `reminders_start_off` once (`Prefs.startRemindersOff`, from `AppModel.open`), and Weigh-in and Meals default to off while it is set. Keying this on the install, not on how the setup ends, covers Later, Leave setup and a kill mid-setup alike, before the first reminder is armed. An install with a log keeps Weigh-in and Meals on, as before, unless changed. A value the user set is kept either way.
- **A workout reminder.** "Workout" heads the Reminders page (off by default), with "Workout time" (5:00 PM) under it while on. It fires at that time on each training day of the next 14: the program's `weekdays` when it has them, else `likelyDays`, the days Upcoming spaces its workouts on. A day with a workout started gets none, and starting a workout clears one showing. It posts "Workout today" / "Start today's workout." on its own channel, "Workout reminder", under notification id 6 and request code 5: the slot the Kotlin app's plus-one rule kept for a fifth reminder (ADR 62). `Daily/Notices.lean` lists it, so its ids stay proved unique.
- **No made-up body weight.** With no weigh-in to start from, Log weight opens with the number empty and focused, no slider (its 80 to 400 lb range has no reference to center on), and Save off. A weight from 50 to 1,000 lb sets as it is typed, so Save reads "Save N lb" without pressing Done; other text, or none, leaves no weight and turns Save off, in every weigh-in sheet, so Save never saves a number the field does not show; Done still turns such text red. Each opening starts a fresh field, so an empty one takes the focus every time. An edit, or a new weigh-in after the first, starts from a real weight as before.
- **Nothing shows through the workout bar.** While the bar shows, the shell draws the page color from the bottom of the screen up to the bar's top, under the bar and the tab bar, and a `Glass.scrollEdge` fade above it, as `BottomBar` does. Each tab's bottom padding grows by the bar's room plus that fade, so a tab's last control ends above the fade at its scroll end. The undo bar and the Track menu keep their places, which only the bar's room sets.

## Consequences

- A first weigh-in can no longer be dragged in from a slider; a weight is typed.
- `Daily/Reminders.lean` models the fixed daily times; the workout reminder's choice of days (weekdays, else likely days) is not modeled. `Daily/Notices.lean` states its ids.
- Content scrolls behind the fade over the workout bar, as it does behind the tab bar's own, so a tab shows one `Glass.scrollEdge` less while a workout is open.

## Code paths

- `flutter/lib/onboarding/profile.dart` (`openProfile`, `ProfileBodyPage`)
- `flutter/lib/settings_ui/settings_nav.dart` (`reminder`), `flutter/lib/settings_ui/settings_screen.dart` (`ReminderRows`)
- `flutter/lib/settings/prefs.dart` (`remindersStartOff`, `startRemindersOff`, `weighInReminder`, `mealReminder`, `workoutReminder`, `workoutReminderMinutes`)
- `flutter/lib/app/reminders.dart` (`reminderTimes`), `flutter/lib/remind/habit.dart` (`HabitKind.workout`), `flutter/lib/platform/alarms.dart`, `flutter/lib/app/app_model.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Alarms.kt` (`Notice.WORKOUT`), `remind/Reminders.kt` (`HabitKind.WORKOUT`)
- `proofs/RepsilonProofs/Daily/Notices.lean`
- `flutter/lib/exercises/weigh_in.dart` (`WeighInDraft.lb`, `WeighInNumber`)
- `flutter/lib/main.dart` (`_fadedRoom`, the workout bar's layer)
