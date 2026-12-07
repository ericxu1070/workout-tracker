# 14. Reminders learn the user's habits; water follows pace

Status: Accepted

## Context

Weigh-in, meal and stretch reminders should come when the user usually does the thing. Water is drunk all day and has no single usual time.

## Decision

- Habit time is minutes from 4:00 a.m.; events before 04:00 belong to the previous logical day, so a 00:30 meal counts toward yesterday and an alarm for such a slot lands on the next calendar date.
- A weekday's prediction shrinks toward the all-days mean with a prior weight of 2: (n times mu_d plus 2 times mu_all) over (n plus 2), so a weekday with few samples leans on the overall habit. A slot expires after 21 days with no hit, and at most 4 slots are kept per weekday (a fifth drops the oldest).
- A meal reminder only helps before eating: it fires 20 minutes after the usual time, and only if no photo came in.
- Water has no predicted time. A pace check runs every `WATER_CHECK_MIN` through the waking window and `WaterLog.shouldRemind` decides whether to post. The water goal adds 1 L an hour of cardio and 0.5 L an hour of lifting, to replace sweat, so cardio counts twice; and a workout whose sets were all deleted adds nothing. On the water screen pace is a status, not a control: secondary text, red only when more than 500 ml behind.
- Alarms are scheduled with the state passed in, because going through `AppModel.get` there would build a second `AppModel`.

## Consequences

Reminder times drift with the user's real habits; there is no fixed schedule to configure beyond on and off.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/AppModel.kt`
- `app/src/main/java/dev/gzclp/tracker/remind/Habit.kt`
- `app/src/main/java/dev/gzclp/tracker/remind/HabitAlarm.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Water.kt`
- `app/src/test/java/dev/gzclp/tracker/log/WaterTest.kt`
- `app/src/test/java/dev/gzclp/tracker/remind/HabitTest.kt`
