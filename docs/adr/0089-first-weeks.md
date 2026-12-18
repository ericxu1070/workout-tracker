# 89. The first weeks: a noob's form opens once per lift; Home counts the first 30 days

Status: Accepted. Flutter port (W12-B, Eric 2026-12-17). Builds on ADR 78's setup and ADR 85's rule against explainer text.

## Context

The setup now ends at the first workout with nothing asked (ADR 78). A lifter who chose Noob · Lv 0 then meets each lift with only its name, and Home said nothing about how the plan's first weeks were going.

## Decision

- **Form once, for a noob.** In a workout, the lift of the next set to log opens its "Show form" figure by itself (`FormToggle.open`), the first time a noob reaches that lift. Opening it adds the exercise id to `form_seen` (device prefs, never the log), so it never opens by itself again for that lift; Hide form closes it, as before. It opens inline, under the lift's name, so it costs no tap before the first set. Only the next set's block opens, never every block at once, and an exercise with no motion of its own opens nothing. Regular, Hacker and an install with no level never get it.
- **First 30 days.** Start first workout or Later stores the day the setup ended (`first_month`). For the 30 days from it, Home shows a "First 30 days" card under today's workout: "Week N: X of Y workouts" (X the finished workouts of that week, Y the program's workouts a week, the number "Days trained" uses) and "Day N of 30". Weeks are 7 days from the setup's day; the fourth holds days 22 to 30. Not now clears `first_month`, so the card is gone for good; after day 30 it is gone by itself. A restored log, a setup left with Leave and an install set up before this never store the day, so they never see the card.

## Consequences

- `form_seen` and `first_month` live on the device only, like the setup's answers; a restore to a new phone shows the form again for a noob and no 30-day card.
- The card counts workouts, not sets or days trained, so a quick log does not count (`AppState.workouts`).

## Code paths

- `flutter/lib/form_ui/form_view.dart` (`FormToggle`)
- `flutter/lib/workout/session.dart` (`SessionScreen.formSeen`, `ExerciseBlock.formOnce`), `flutter/lib/workout/flow.dart`
- `flutter/lib/home/first_month.dart` (`firstMonth`, `FirstMonthCard`), `flutter/lib/home/home_screen.dart`, `flutter/lib/main.dart` (`_firstMonth`)
- `flutter/lib/settings/prefs.dart` (`formSeen`, `firstMonth`)
- `flutter/lib/onboarding/onboarding_screen.dart` (`_finish`)
