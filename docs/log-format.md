# GZCLP log format, version 2

This document is the contract between the Android app and the desktop analysis app.
The phone writes the log. The desktop app only reads it.

Version 2 adds programs (GZCLP and the 3-week cycle splits), a weight per set, cycle weeks and cycle events. It renames `lift` to `exercise`. Version 1 lines are not read.

The `body_weight` and `body_weight_clear` types were added within version 2. A reader that predates them skips them as unknown types.

The `exercise_swap` type was added within version 2 the same way. A reader that skips it still attributes every set to the exercise actually done, because `set` lines always name that exercise.

The optional `rpe` field on `set` was added within version 2. A reader that predates it ignores it as an unknown field.

The `cardio_start`, `cardio`, and `cardio_clear` types were added within version 2. A reader that predates them skips them as unknown types and sees only lifting.

Custom splits were added within version 2: the `program_define` and `program_remove` types, the `custom` tier, and the optional `scheme` field on `progression`. A reader that predates them skips the new types, and still reads `custom` sets and sessions as sets and sessions of an unknown tier and program.

Built programs were added within version 2: the optional `weekdays` field on `program_define`, and the optional `progression` field on each of its exercises. A reader that predates them ignores both as unknown fields and runs every exercise of the program on the 3-week cycle with its `reps`, which a rule writes as the same number three times.

A planned week was added within version 2: the optional `per_week` field on `program`. A reader that predates it ignores it as an unknown field and plans the program's own workouts a week.

The Basic beginner routine and 5/3/1 presets were added within version 2 (ADR 97): the program ids `bbr`, `wendler` and `wendler_bbb`, and the `custom` scheme `tm`. They add no type and no field. A reader that predates them reads their `progression` lines as `custom` state, as the Kotlin app does, and their sessions as sessions of an unknown program (see "Preset rules").

Open sessions and session counting were added within version 2: the optional `mode` and `counts` fields on `session_start`, and the optional `counts` field on `session_end`. A reader that predates them ignores them as unknown fields.

Top-sets sessions were added within version 2: the `"top"` value of `session_start.mode`, the optional `sets` field on `set`, and the optional `started_at` field on `session_edit`. A reader that predates them reads a top-sets session as a workout with one set per exercise, and keeps a session's first start.

Quick logs were added within version 2: the `"quick"` value of `session_start.mode`, and the built-in `handstand_press`. A reader that predates them reads a quick log as a workout that does not count toward the program, since both its lines carry `counts` false.

Exercise metadata was added within version 2: the `exercise_meta` type. A reader that predates it skips it as an unknown type.

Calisthenics fields on `set` were added within version 2: the optional `added_lb` and `bodyweight_lb` fields. A reader that predates them ignores them as unknown fields.

The `stretch` and `stretch_clear` types were added within version 2. A reader that predates them skips them as unknown types.

Custom stretch routines were added within version 2: the `stretch_routine_define` and `stretch_routine_remove` types. A `stretch` line from one names the custom routine's id in `routine`. A reader that predates them skips the new types, and still reads such a `stretch` line as a session of an unknown routine. The built-in routines from `desk-reset` on were added within version 2 too; a reader that predates them reads their `stretch` lines the same way.

The `water` and `water_clear` types were added within version 2. A reader that predates them skips them as unknown types.

The `exercise_remap` type was added within version 2. A reader that predates it skips it as an unknown type and still shows the remapped exercise under its old id.

The `food_estimate` type was added within version 2. Meal photos never enter the log; only this text does. A reader that predates it skips it as an unknown type.

Deleting from History was added within version 2: a `set_clear` can come after its session's `session_end`, and then a `progression` line can stop counting (see "Deleted exercises"). A reader that predates it and drops every cleared set already hides the deleted sets and workouts, but still counts the deleted exercise's `progression` lines.

One-off sets were added within version 2: the `one_off`, `one_off_clear` and `session_discard` types. Since then the app writes no `"open"` or `"quick"` session, and it ends a session that has no set with `session_discard` in place of `session_end`. A reader that predates them skips the new types: it misses one-off sets, and it reads a discarded session as one never ended, whose sets (there are none) it already drops.

## File

- Name: `gzclp-log.jsonl`, in the folder picked in the app's Settings (shared with Syncthing).
- Encoding: UTF-8 JSON Lines. One JSON object per line, each line ends with `\n`.
- Append-only. Lines are never edited or removed. A later line can supersede an earlier one (see "Set identity").
- The phone keeps its own copy in app-private storage and mirrors it to the folder. The mirror can lag behind the phone, but it is always a prefix of the phone's log, or equal to it.
- The app rebuilds all of its state from this file alone. "Restore from folder" reads it back after a reinstall.

## Reading rules

- Skip blank lines.
- Skip a final line that does not end with `\n`. It is an append in progress.
- Skip a line whose `v` is not `2`.
- Skip a line whose `type` you do not know. Ignore fields you do not know. New fields and new types may be added without a version bump. A version bump means an existing field changed meaning.
- Order lines by `seq`. File order equals `seq` order.
- A line whose time the fold needs and cannot read changes nothing: a `body_weight` `at`, a `cardio` `started_at`, a `session_edit` `started_at`, or the `started_at` of a `session_end` that closes a top-sets or quick session. Such a `session_end` still marks its session's end for the `set_clear` lines after it. A clock-timed session's `session_end` never reads its `started_at`. Neither app writes such a line; the Kotlin app throws on one, so it opens no log that holds one.
- The next line's `seq` is one more than the highest `seq` of any line whose `seq` reads, including lines skipped or dropped by a later delete. The Kotlin app counts only the lines that remain after late deletes, so on a log where a dropped line holds the highest `seq` (a session id used again after one of its sets was deleted from History) its next `seq` can repeat one; the folded history is the same in both apps.

## Common fields

Every line has these fields.

| Field | Type | Meaning |
|---|---|---|
| `v` | int | Schema version, `2`. |
| `seq` | int | Starts at 1 and goes up by 1 per line. |
| `ts` | string | When the line was written, ISO-8601 with offset, second precision: `2026-11-10T18:42:05-08:00`. Lines written together in one action share a `ts`. One exception: a `set` line that undoes a `set_clear` carries the `ts` of the set it puts back, so a set keeps its time, and that `ts` can be earlier than the line before it. |
| `type` | string | One of the types below. |

Names used in several types:

- `exercise`: a stable id. The app's built-in ids include `squat`, `bench`, `deadlift`, `ohp`, `barbell_row`, `lat_pulldown`, `dumbbell_row`, `seated_cable_row`, `incline_db_press`, `chest_fly`, `lateral_raise`, `rear_delt_fly`, `face_pull`, `barbell_curl`, `hammer_curl`, `tricep_pushdown`, `overhead_tricep_extension`, `romanian_deadlift`, `leg_press`, `leg_curl`, `leg_extension`, `calf_raise`, and the calisthenics moves such as `push_up`, `pull_up` and `handstand_press`. Exercises the user adds get an id made from their name, such as `cable_kickback`. Every id is named by an `exercise_define` line.
- `program`: a built-in program, `gzclp`, `bro`, `ppl`, `upper_lower`, `full_body`, `chest_back_legs`, or `chest_back_arms_legs`, or a custom split named by a `program_define` line. Only `gzclp` uses the GZCLP tiers. The other built-ins use the 3-week cycle, and custom splits use it per exercise (see "Custom splits").
- `tier`: `t1`, `t2`, or `t3` for GZCLP; `cycle` for an exercise in a built-in cycle program; `custom` for an exercise in a custom split. The same exercise can have GZCLP state, cycle state, and custom state at once; they are separate.
- `stage`: the scheme, `<sets>x<reps>`, with `+` when the last set is AMRAP. T1 is `5x3+`, `6x2+`, or `10x1+`. T2 is `3x10`, `3x8`, or `3x6`. T3 is `3x15+`. Cycle stages map one to one to cycle weeks: `3x12` is week 1, `3x10` week 2, `3x8` week 3. A `custom` stage is that week's sets and reps, such as `5x6`.
- `day`: a day id within its program. GZCLP: `A1`, `B1`, `A2`, `B2`. Bro split: `chest`, `back`, `shoulders`, `legs`, `arms`. Push, pull, legs: `push_a`, `pull_a`, `legs_a`, `push_b`, `pull_b`, `legs_b`. Upper, lower: `upper_a`, `lower_a`, `upper_b`, `lower_b`. Full body: `a`, `b`, `c`. Chest, back, legs: `chest`, `back`, `legs`. Chest and back, arms, legs: `chest_back`, `arms`, `legs`. A custom split's days are in its newest `program_define` line. Each program rotates through its days in that order.
- `activity`: a cardio activity id. The built-in ids are `running`, `treadmill`, `walking`, `hiking`, `cycling`, `stationary_bike`, `swimming`, `open_water_swim`, `rowing_machine`, `rowing`, `paddling`, `elliptical`, `inline_skating`, `cross_country_skiing`, `snowshoeing`, `wheelchair`, `stair_climber`, `stairs`, `jump_rope`, `hiit`, `boot_camp`, `fitness_class`, `calisthenics`, `yoga`, `pilates`, `stretching`, `dancing`, `boxing`, `kickboxing`, `martial_arts`, `climbing`, `gymnastics`, `basketball`, `soccer`, `american_football`, `volleyball`, `baseball`, `softball`, `ice_hockey`, `roller_hockey`, `rugby`, `lacrosse`, `ultimate`, `cricket`, `handball`, `water_polo`, `tennis`, `pickleball`, `badminton`, `squash`, `racquetball`, `table_tennis`, `golf`, `fencing`, `skiing`, `snowboarding`, `ice_skating`, `surfing`, `other`. An activity the user types gets an id made from its name, such as `spikeball`. Every cardio line also carries `name`, the display name (at most 40 characters), so readers never need this list.
- Weights are integers in pounds (lb), except body weight, which can have one decimal. Prescribed weights are multiples of 5. A logged set weight is what the user entered and can be any integer. For dumbbell lifts it is usually per dumbbell.
- Durations are integer seconds.
- Distances are integer meters.

## The 3-week cycle

Each exercise in a cycle program has a base weight and a week (1 to 3).

| Week | Stage | Weight |
|---|---|---|
| 1 | `3x12` | base |
| 2 | `3x10` | base + step |
| 3 | `3x8` | base + 2 × step |

The step is `upper_step` for most exercises and `lower_step` for lower-body compounds (`lower: true` in `exercise_define`). The week advances each time the exercise is done in a session, so an exercise that appears twice in a rotation advances twice. After week 3: if every week-3 set reached 8 reps, week 1 starts again at base + `cycle_bump`. Otherwise week 1 starts again at the same base. The current increments are the latest `increments` line.

## Custom splits

A custom split is a copy of a built-in cycle program that the user edits: its days, their exercises, and each exercise's sets and reps per week. Each exercise in it runs the 3-week cycle above with its own scheme, written `<sets>x<week 1 reps>,<week 2 reps>,<week 3 reps>`, such as `5x8,6,5`: five sets of 8 at base, 6 at base + step, and 5 at base + 2 × step. After week 3, every week-3 set at its target reps (5 here) earns base + `cycle_bump`.

Custom state is per (exercise, scheme). Bench press at `5x8,6,5` and bench press at `3x12,10,8` run separate cycles, and neither shares state with bench press in a built-in cycle program. An exercise appears at most once per day.

An edit applies from the next workout. A workout in progress keeps the days and schemes it started with, and its progression lines use its own scheme.

### Progression rules

An exercise of a custom split with a `progression` field runs that rule in place of the 3-week cycle. Its state is still per (exercise, scheme), and its scheme is `<sets>x<reps>`, such as `3x8`, with no commas, so it never names a cycle's state. Changing an exercise's rule keeps its weight; changing its sets or reps starts the new scheme at the weight the old version of the program had for that exercise.

| `kind` | Fields | Rule |
|---|---|---|
| `weight` | `weeks` 0 to 4, `lb` 0 to 50 | After a workout where every set reaches its reps, add `lb`. With `weeks` 1 to 4, only once that many calendar weeks (Monday to Sunday) have started since the last change; 0 means every such workout. |
| `reps` | `top` from `reps[0]` to 50, `lb` 0 to 50 | Double progression. The reps start at `reps[0]`. After a workout where every set reaches the current reps, the next workout asks one more (5 more seconds for a hold), up to `top`. After a workout where every set reaches `top`, add `lb` and go back to `reps[0]`. |
| `none` | | The weight never moves by itself. |

A short workout keeps the weight and reps; no rule lowers the weight. `lb` is 0 to 50. For an assisted exercise, where the weight is the help, the rule takes `lb` off the weight instead, since less help is harder, and the weight stops at 0. A rule that is not one of these, or whose numbers are out of range, is read as no rule: the exercise runs the 3-week cycle.

Its progression lines have tier `custom`, `cycle_week` 1, `cycle_base` equal to `to_weight`, and `scheme` the `<sets>x<reps>` key. `to_stage` is `<sets>x<the reps asked next>`: a `stage_change` line raises the reps at the same weight, and a `weight_increase` line adds weight.

### Preset rules

Two presets run rules of their own on `custom` slots (ADR 97). Their lines have the shape of the rules above.

- **Basic beginner routine** (`bbr`): every lift is 3 sets of 5, the last as many as possible (`to_stage` `3x5`, `from_stage` `3x5+`), its state per (exercise, `3x5`), shared with a built program's `3x5`. After a workout whose sets reach 15 reps in total, add 5 lb, or 10 lb on the squat and deadlift when the last set passed 10 reps (`weight_increase`). Once all three sets are logged short of 15, the weight drops 10%, rounded to 5 lb (`reset`). A short workout keeps the weight.
- **5/3/1** (`wendler`, `wendler_bbb`): each main lift has one training max, kept under the scheme `tm` (no wave or rule can be named `tm`): `cycle_base` is the training max and `cycle_week` its week, 1 to 3. `to_weight` is the week's top set, 85, 90 or 95% of the training max rounded to 5 lb, and `to_stage` its scheme, `1x5+`, `1x3+` or `1x1+`, which reads as no reps for a built program's mark. A workout of the top set writes `week_advance`; after week 3, `cycle_up` adds 5 lb to the bench and press, 10 lb to the squat and deadlift, or `cycle_repeat` keeps it when the top set had no rep. A weight changed by hand writes `manual_edit` with the training max it is that week's share of. The First Set Last (5×5 at 65, 70, 75%) and Boring But Big (5×10 at 50%) sets are logged as `cycle` sets of the same lift and write no `progression` line.

## Types

### `program_start`

Written once, at first launch.

| Field | Type | Meaning |
|---|---|---|
| `five_rm` | object | 5-rep max per main lift, in lb: `{"squat":245,"bench":175,"deadlift":295,"ohp":115}`. |
| `program` | string | The program chosen at setup. |

An `increments` line, one `exercise_define` per built-in exercise, and `progression` lines of kind `initial` follow with the same `ts`. The main lifts get GZCLP T1 (85% of 5RM), T2 (65%), and a cycle base (65%), rounded to 5 lb. Other exercises get their `initial` line when the user first enters a starting weight for them.

### `program`

The user switched programs. History and every exercise's state carry over. Each program keeps its own place in its rotation.

| Field | Type | Meaning |
|---|---|---|
| `program` | string | The program now in use. |
| `per_week` | integer, optional | The workouts a week the user plans for it, 1 to 7, written by the setup's plan (ADR 78). Absent, or out of range: the program's own count (its `weekdays`, its workouts with exercises for a program of the user's own, a preset's workouts a week). A later `program` line for the same program without it goes back to that count, and so does a `program_define` that changes how many workouts a program of the user's own has, and a `program_remove` of it. Shown only: the rotation still runs in `days` order. |

### `increments`

The cycle increments, in lb. The newest line wins.

| Field | Type | Meaning |
|---|---|---|
| `upper_step` | int | Weekly step for upper-body and isolation exercises. Default 5. |
| `lower_step` | int | Weekly step for lower-body compounds. Default 10. |
| `cycle_bump` | int | Added to the base when a cycle earns it. Default 5. |

### `program_define`

Creates a custom split, or redefines one after an edit. The newest line per `program` wins. One line holds the whole split.

| Field | Type | Meaning |
|---|---|---|
| `program` | string | The split's id, made from its first name, such as `my_ppl`. Never a built-in id, another split's id, or the id of a deleted split that has sessions. |
| `name` | string | Display name, at most 40 characters. |
| `from` | string | The built-in program it was copied from. When the split in use is deleted, this program takes over. |
| `days` | array | The days in rotation order. Each is `{"day": id, "title": name, "exercises": [...]}`. A day can be empty while the user edits it; the rotation skips empty days. |
| `weekdays` | array, optional | The days of the week the user plans to train, 1 (Monday) to 7 (Sunday), ascending. Shown only: the rotation still runs in `days` order, whatever the weekday. Written only by the first builder (#338); a program built since has none, and its workouts a week are its days. Still read: a program that has it keeps it when edited, and Upcoming spaces its workouts by its count. |

Each exercise is `{"exercise": id, "sets": 1 to 10, "reps": [week 1, week 2, week 3]}`, each 1 to 50 reps, with an optional `"progression"` rule (see "Progression rules"), such as `{"kind": "weight", "weeks": 2, "lb": 5}`, `{"kind": "reps", "top": 10, "lb": 5}`, or `{"kind": "none"}`. An exercise with a rule writes the same reps in all three weeks.

The rotation is kept by day id. Renaming or moving a day keeps its place; when the day due next is deleted, the day after it is due.

### `program_remove`

Deletes a custom split. Its past sessions keep their program id, and their lines are unchanged. If it was the program in use, its `from` program is in use from here, as if a `program` line named it.

| Field | Type | Meaning |
|---|---|---|
| `program` | string | The split. |

### `exercise_define`

Names an exercise. Written for every built-in exercise at program start and whenever the user adds a new one.

| Field | Type | Meaning |
|---|---|---|
| `exercise` | string | The id. |
| `name` | string | Display name, such as `Face pull`. |
| `lower` | bool | True for lower-body compounds, which use `lower_step`. |

### `day_exercises`

The user changed the exercises of one day. The newest line for a (`program`, `day`) wins. Without one, the day uses the program's built-in list.

| Field | Type | Meaning |
|---|---|---|
| `program` | string | Program id. |
| `day` | string | Day id. |
| `exercises` | array of string | For `gzclp`, the T3 exercises (T1 and T2 are fixed). For other programs, every exercise of the day, in order. |

### `progression`

Every change to an exercise's prescription. Apply them in order to get each exercise's state per tier.

| Field | Type | Meaning |
|---|---|---|
| `exercise` | string | Exercise id. |
| `tier` | string | `t1`, `t2`, `t3`, `cycle`, or `custom`. |
| `kind` | string | See the table below. |
| `from_weight` | int, optional | Prescribed weight before. Absent for `initial`. |
| `to_weight` | int | Prescribed weight after. For `cycle`, the weight of the new week. |
| `from_stage` | string, optional | Stage before. Absent for `initial`. |
| `to_stage` | string | Stage after. |
| `session_id` | string, optional | The session that caused it. Absent for `initial` and `manual_edit`. |
| `five_rm` | int, optional | The 5RM used. Present on a T1 `initial` and a T1 `reset`. |
| `cycle_week` | int, optional | `cycle` and `custom` only: the week after this change, 1 to 3. |
| `cycle_base` | int, optional | `cycle` and `custom` only: the base after this change. |
| `scheme` | string, optional | `custom` only: the exercise's scheme, such as `5x8,6,5`. The state belongs to this (exercise, scheme). |

| `kind` | Tier | When |
|---|---|---|
| `initial` | all | Program start, or the first starting weight for an exercise. |
| `weight_increase` | GZCLP | Success: T1 and T2 add 5 lb (bench, ohp) or 10 lb (squat, deadlift) at the same stage. T3 adds 5 lb when the last set reaches 25 reps. |
| `stage_change` | GZCLP | Failure before the last stage: the next stage, same weight. A stall. |
| `reset` | GZCLP | Failure at the last stage. T1: a new 5RM was entered (in `five_rm`) and `to_weight` is 85% of it at `5x3+`. T2: back to `3x10` at the weight the last `3x10` run started at, plus 15 lb (upper) or 20 lb (lower). |
| `weight_increase` | custom, with a rule | The rule added weight (see "Progression rules"). |
| `stage_change` | custom, with a rule | A `reps` rule asked more reps at the same weight. |
| `week_advance` | cycle, custom | Week 1 or 2 was done: the next week. |
| `cycle_up` | cycle, custom | Week 3 was done with every set at its target reps (8 for `cycle`) or more: week 1 at base + `cycle_bump`. |
| `cycle_repeat` | cycle, custom | Week 3 was done with a set short of its target or not logged: week 1 again at the same base. |
| `manual_edit` | all | The user changed the prescribed weight by hand. The stage does not change. For `cycle` and `custom`, the base moves so this week's weight is `to_weight`. |

Progression lines for a session are written right before its `session_end`, with the same `ts`.
An exercise whose sets were all left unlogged in a session gets no progression line.
A line whose exercise was later deleted from its session no longer counts (see "Deleted exercises" under `set_clear`).

### `session_start`

| Field | Type | Meaning |
|---|---|---|
| `session_id` | string | Unique id, such as `s1794306085`. |
| `program` | string | The program. |
| `day` | string | The day being done. |
| `mode` | string, optional | `"program"` (default) or `"top"` (a top-sets session: see `set`). Logs written before one-off sets also hold `"open"` and `"quick"` (a quick log: see below). |
| `counts` | bool, optional | True (default) if the session counts toward program progress. |

The line's `ts` is the start time, except in a top-sets session or a quick log, which run no clock: the start is `session_end.started_at`.

**Quick logs.** Logs written before one-off sets (see `one_off`, which the app writes in their place) hold quick logs. A session with `mode` `"quick"` is exercise done off the program, such as push-ups at home. Its `session_start`, `set` lines and `session_end` are written together, with one `ts`. It holds one exercise: one `set` line per set, `set_index` 1 to 10, each with the same `weight` and `actual_reps`, tier `custom`, `target_weight` `0`, and `stage` and `target_reps` repeating what was logged. Its sets have no `rest_sec`, and `amrap` is false. A bodyweight move carries `added_lb` and `bodyweight_lb` as in any session. Its `program` and `day` are only those due when it was logged, and `counts` is false on both lines. It counts toward stats (exercise history, estimated 1RM, the muscle map, weekly volume) and never toward the program: it gets no `progression` line, does not move the rotation, and is not read as a workout's length or as a workout day. Its `duration_sec` is an estimate from its sets, and `session_edit` can correct it like any workout's.

### `set`

One logged set. Written when the user taps the set done, and again when they correct it.

| Field | Type | Meaning |
|---|---|---|
| `session_id` | string | The session. |
| `exercise` | string | Exercise id: the exercise actually done. In a swapped slot (see `exercise_swap`) this is the substitute. |
| `tier` | string | Tier. In a swapped slot, the slot's tier. |
| `stage` | string | The stage in effect for this set. |
| `set_index` | int | 1-based position in the stage (1 to 10). |
| `target_reps` | int | Reps the stage asks for. On an AMRAP set this is the minimum. On a hold, 0. |
| `actual_reps` | int | Reps done. On a one-sided set, the lower of `left` and `right`. On a hold, 0. |
| `target_weight` | int | The prescribed weight for this exercise in this session. In a swapped slot, the substitute's last logged weight, or `0` if it was never logged. |
| `weight` | int | The weight used for this set, lb. Each set has its own. |
| `amrap` | bool | True on the last set of a `+` stage. |
| `rest_sec` | int, optional | Seconds since the previous set logged in this session. Absent on the first set. |
| `rest_target_sec` | int, optional | The rest the timer gave after the previous set (by that set's tier; defaults 180 T1, 120 T2, 60 T3, 90 cycle, user-editable, and 120 custom). Absent on the first set. |
| `rpe` | number, optional | Rate of perceived exertion the user gave the set, 1 to 10 in half steps, always written with one decimal: `8.0`, `8.5`. Absent when not given. It never affects progression. |
| `added_lb` | number, optional | Weight added (or negative for assistance), lb. |
| `bodyweight_lb` | number, optional | Body weight snapshot at logging time, lb. |
| `sets` | int, optional | Only on a top-sets line: how many sets the exercise got in all, 1 to 20. |
| `left`, `right` | int, optional | Only on a one-sided set: the reps on the left and on the right, both at the one `weight`. On a one-sided hold, seconds. |
| `seconds`, `target_seconds` | int, optional | Only on a hold: the seconds held (on a one-sided hold, the lower side) and the seconds it was set to hold. |

The line's `ts` is when the set was logged.

Only working sets are logged. The warm-up sets the app shows before GZCLP T1 lifts are never written to the log, so every `set` line counts toward progression and the metrics below.

**Top-sets lines.** A session with `mode` `"top"` logs one `set` line per exercise, with `set_index` 1: the exercise's best set, which the user picks (the heaviest, or the most reps). Its `weight` and `actual_reps` are that set's alone, and `sets` counts every set done of the exercise, lighter ones included, so never read the line as `sets` sets at `weight`. It has no `rest_sec`, and `amrap` is false. An exercise added to the session that the program does on another day keeps that day's `tier` and prescription. Any other added exercise has no prescription: its `tier` is `custom`, its `target_weight` is `0`, and its `stage` and `target_reps` repeat what was logged.

**One-sided sets.** A move done one side at a time (pistol squat and its weighted and assisted variants, shrimp squat, Bulgarian split squat, single-leg deadlift, single-leg calf raise, side plank (a hold, so its sides are seconds), one-arm push-up, one-arm pull-up, and the single-arm rear delt fly, cable rear delt fly, lateral raise, cable lateral raise, cable curl and dumbbell curl) logs one line per set with one `weight` and the reps of each side in `left` and `right`. `actual_reps` is the lower side, so a reader that knows neither field reads a true set, and every metric below scores the set on its lower side and counts it as one set. A line written before the move was one-sided has no `left` or `right` and reads as an ordinary set; so does every custom exercise.

**Holds.** A move held still (the plank, side plank, wall sit, dead hang, flexed-arm hang, L-sit, hollow hold, superman hold, wall handstand hold and glute bridge hold) logs one line per set with its `weight` and the seconds held in `seconds`, and the target in `target_seconds`; its `actual_reps` and `target_reps` are 0. A bodyweight hold's `weight` is what was added, 0 by default, and `added_lb` and `bodyweight_lb` are written as for any bodyweight move. No metric below scores a hold, since each needs reps above 0: it has no estimated 1RM, and it counts as one set wherever sets are counted. Its record is a hold no earlier one matched: none held at least as much weight for at least as long. A split's wave for a hold is seconds, held at one weight; the heavy week's targets all held add the cycle bump. A line written on a hold's id before the move was a hold (a custom "plank") has no `seconds`: a hold has no reps, so its `actual_reps` and `target_reps` read as the seconds held and the target, and it is a hold like any other. The line stays as written.

**Set identity.** A set is identified by (`session_id`, `exercise`, `tier`, `set_index`). If the user corrects a set, a new `set` line with the same identity is written. The newest one wins. A correction keeps the original `rest_sec` and `rest_target_sec`. A correction can add, change, or remove `rpe`; the newest line's value (or its absence) is the set's RPE.

### `exercise_swap`

The user swapped an exercise for another one, for this session only. Written before any set of the slot is logged.

| Field | Type | Meaning |
|---|---|---|
| `session_id` | string | The session. |
| `exercise` | string | The slot's own exercise, as the day lists it. |
| `tier` | string | The slot's tier. |
| `substitute` | string, optional | The exercise done in its place. Absent when the user swapped back to the slot's own exercise. |

The newest line for a (`session_id`, `exercise`, `tier`) wins, and it lasts until that session's `session_end`. The next session goes back to the day's own exercise.

- Sets in the slot are logged with `exercise` set to the substitute, at the slot's tier and stage.
- The slot's own exercise gets no `set` and no `progression` line for the session, so its weight, stage and failures stay as they were.
- The substitute gets no `progression` line either: a swap never changes any prescription.
- The substitute is never an exercise the session already has at that tier, so a set's identity stays unique.

### `exercise_remap`

Merges an exercise into another one, such as a custom `pull_ups` typed in place of the built-in `pull_up`. The app writes it once, at launch, for a custom id it knows duplicates a built-in exercise. Earlier lines stay as written; a reader rewrites them while reading.

| Field | Type | Meaning |
|---|---|---|
| `from` | string | The exercise id merged away. |
| `to` | string | The exercise id it becomes. |
| `bodyweight` | bool | True when `from`'s logged `weight` was the user's body weight and `to` is a bodyweight move. |

Apply each `exercise_remap` to every line with a lower `seq`, in `seq` order, before resolving anything:

- Drop the `exercise_define` and `exercise_meta` lines for `from`.
- Read `from` as `to` in every other field that names an exercise: `exercise`, `substitute`, `parent`, `day_exercises.exercises`, and the exercises of `program_define` days. A list that then names `to` twice keeps the first. A swap whose `substitute` becomes the slot's own `exercise` is a swap back.
- With `bodyweight`, a `from` set that has neither `added_lb` nor `bodyweight_lb` reads as `weight` `0`, `added_lb` `0.0`, and `bodyweight_lb` equal to its `weight` (absent when that was `0`).

Lines after the remap are not changed, so an exercise later defined again with the `from` id is a new exercise.

### `set_clear`

The user removed a logged set. It no longer counts.

| Field | Type | Meaning |
|---|---|---|
| `session_id`, `exercise`, `tier`, `set_index` | | The set identity. |

A `set_clear` is written during the workout, or after its `session_end` when the user deletes an exercise or a whole workout from History. Deleting an exercise clears every set of that `exercise` and `tier` in the session; deleting a workout clears every set of the session. Both are written together, with one `ts`. A set cleared after `session_end` is never logged again.

**Deleted exercises.** When every set of an (`exercise`, `tier`) in a session is cleared, the `progression` lines with that `session_id`, `exercise`, and `tier` no longer count. Replay the other `progression` lines: the prescription goes back to what it was before that session, unless a later session moved it since. A session with every set cleared reads as an accidental start (see `session_end`): it is not a workout, and the rotation is worked out as if it had no sets.

### `session_end`

| Field | Type | Meaning |
|---|---|---|
| `session_id` | string | The session. |
| `program` | string | The program. |
| `day` | string | The day. |
| `started_at` | string | Copy of the `session_start` time. For a top-sets session, this line's `ts` less `duration_sec`. |
| `duration_sec` | int | Seconds from start to end. For a top-sets session, the user's estimate. |
| `counts` | bool, optional | In logs written before one-off sets: the end-of-session answer for whether an open session counts toward program progress. |

A session that ends with no set gets a `session_discard` instead. Logs written before it end such a session (an accidental start) with a `session_end`; it does not advance the rotation and is not a workout.
At most one session is open at a time. A `session_start` without a `session_end` or `session_discard` is the workout in progress.

A top-sets session counts toward the program. Each exercise's top set stands in for every set of its stage when the `progression` lines are worked out, unless it was lighter than prescribed, and then that exercise gets no line.

### `session_discard`

Ends the session in progress with no set logged: the user finished or left it before logging a set, or cleared every set logged. It is not a workout. It gets no `progression` line, does not move the rotation, and counts nowhere.

| Field | Type | Meaning |
|---|---|---|
| `session_id` | string | The session. |

A `session_discard` for a session that is not in progress changes nothing.

### `one_off`

One set done outside any workout, such as push-ups at home. No session starts or ends. One entry's lines are written together, with one `ts`: one line per set, all with the same `id`, `exercise`, `weight` and counts.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | The entry, such as `o1796484600`. Unique among one-offs; it never names a session. |
| `exercise` | string | Exercise id. |
| `set_index` | int | 1-based position in the entry (1 to 10). A later line with the same `id` and `set_index` replaces the earlier one. |
| `actual_reps` | int | Reps done. On a one-sided set, the lower of `left` and `right`. On a hold, 0. |
| `weight` | int | The weight used, lb. For a bodyweight move, what was added, as in `set`. |
| `added_lb`, `bodyweight_lb` | number, optional | As in `set`. |
| `left`, `right` | int, optional | As in `set`: only on a one-sided set. |
| `seconds` | int, optional | As in `set`: only on a hold. |

Read each line as a `set` of tier `custom` with `target_reps` equal to `actual_reps` (on a hold, `target_seconds` equal to `seconds`), `target_weight` `0`, `amrap` false, no rest and no RPE, in a session of its own that starts at the line's `ts` and lasts 0 seconds. Its stage is the entry's set count and reps (on a one-sided set `left`, on a hold `seconds`), such as `2x8`. It counts toward stats (exercise history, estimated 1RM, the muscle map, weekly volume) and as a day of training, and never toward the program or as a workout: it gets no `progression` line, does not move the rotation, and adds to no workout count or length. An `exercise_remap` reads its `exercise` as a `set`'s.

### `one_off_clear`

The user deleted a one-off entry. None of its sets count.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | The `one_off` entry. |

### `exercise_meta`

Metadata for an exercise, such as calisthenics factor or progression parent.

| Field | Type | Meaning |
|---|---|---|
| `exercise` | string | Exercise id. |
| `bodyweight_factor` | number, optional | Bodyweight multiplier for effective load (e.g. 1.0 for pull-ups, 0.64 for push-ups). |
| `parent` | string, optional | Exercise id of the parent exercise for weight prefill. |
| `parent_ratio` | number, optional | Ratio applied to parent's weight for prefill. |

### `stretch`

A finished stretching session.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Unique stretch session id, such as `st1795834800`. |
| `at` | string | When completed, ISO-8601 string. |
| `routine` | string | Routine id: a built-in one, `after_workout`, `flexibility`, `dance`, `athletics`, `athletics_dynamic`, `desk-reset`, `runners-cooldown`, `morning-flow`, `bedtime-wind-down`, `low-back-relief`, `hip-flexor-reset`, `front-splits`, `overhead-mobility`, `deep-squat-prep`, `calves-and-ankles`, `cyclists-cooldown`, `throwers-shoulder`, `golf-warm-up`, `starting-to-stretch`, `sun-salutation-a`, `simple-6`, or `limber-11`, or a custom routine named by a `stretch_routine_define` line. A built-in id added later has a hyphen, which a custom id never has, so it never takes over a custom routine. |
| `duration_sec` | int | Duration in seconds. |
| `moves` | array of string | List of move ids performed. |

### `stretch_clear`

Deletes a stretching session.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Stretch session id. |

### `stretch_routine_define`

Creates a custom stretch routine, or redefines one after an edit. The newest line per `routine` wins. One line holds the whole routine.

| Field | Type | Meaning |
|---|---|---|
| `routine` | string | The routine's id, made from its first name, such as `evening`. Never a built-in routine id, another custom routine's id, or an id a `stretch` line already names. |
| `name` | string | Display name, at most 40 characters. |
| `moves` | array | The moves in play order, each `{"move": id, "hold_sec": 5 to 300}`. A move can appear more than once. The array can be empty while the user builds the routine. |

A move id is a stretch move from the app's built-in catalog, such as `hips_pigeon`. A one-sided move splits its `hold_sec` between the two sides. A reader skips a move it does not know and keeps the rest.

### `stretch_routine_remove`

Deletes a custom stretch routine. Its `stretch` lines are unchanged and keep its id.

| Field | Type | Meaning |
|---|---|---|
| `routine` | string | The routine. |

### `water`

Logs water intake.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Unique water entry id, such as `wt1795836600`. |
| `at` | string | When consumed, ISO-8601 string. |
| `ml` | int | Volume in milliliters. |

### `water_clear`

Deletes a water intake entry.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Water entry id. |

### `food_estimate`

On-device food classifier estimate for a saved meal photo, or a packaged food scanned by its barcode.

| Field | Type | Meaning |
|---|---|---|
| `meal` | string | Photo file name (e.g. `20261201T123000-0800.jpg`). A meal of several photos names its second and later photos `_2`, `_3` and so on (`20261201T123000-0800_2.jpg`), each with its own estimate; the meal's calories are the sum of its photos' confirmed estimates. |
| `label` | string | Food label. |
| `kcal_low` | int | Lower bound of estimated kcal. |
| `kcal_high` | int | Upper bound of estimated kcal. |
| `confirmed` | bool | Whether confirmed by user. A scanned food the user removed is logged again with `false`. |
| `barcode` | string, optional | Set only for a scanned food: the barcode looked up on Open Food Facts. `meal` is then the scan's time with `.scan` in place of `.jpg` (`20261201T153000-0800.scan`), which names no file, and `kcal_low` equals `kcal_high`: the product's calories per serving times `servings`, rounded. |
| `brand` | string, optional | The scanned product's brand, when Open Food Facts has one. |
| `servings` | number, optional | How many servings of the scanned product were eaten, in steps of 0.5. |

A reader that predates `barcode`, `brand` and `servings` ignores them and reads a scanned food as an estimate for a photo it cannot find.

### `session_edit`

The user corrected when a finished workout started or ended, such as one left running after the last set.

| Field | Type | Meaning |
|---|---|---|
| `session_id` | string | A session that has a `session_end`. |
| `duration_sec` | int | The corrected duration, 60 to 86400. It replaces `session_end.duration_sec`; the newest `session_edit` per `session_id` wins. |
| `started_at` | string, optional | The corrected start. It replaces `session_end.started_at`; the newest `session_edit` that has one wins. Absent when the start did not move. |

The sets and progression do not change.

### `body_weight`

A weigh-in, or an edit of one. Written when the user logs or corrects their body weight.

| Field | Type | Meaning |
|---|---|---|
| `entry_id` | string | Unique id of the weigh-in, such as `w1794326520`. |
| `at` | string | When the user weighed in, same format as `ts`. Usually equal to `ts`; differs when the entry is for an earlier day or was edited later. |
| `weight` | number | Body weight in lb, at most one decimal: `182.4`, `181.0`. |

**Weigh-in identity.** A weigh-in is identified by `entry_id`. An edit writes a new `body_weight` line with the same `entry_id`. The newest one wins.

**Day value.** A day can have several weigh-ins. The day's body weight is the one with the earliest `at` that day (the morning weigh-in), in the offset `at` was written with.

### `body_weight_clear`

The user deleted a weigh-in. It no longer counts.

| Field | Type | Meaning |
|---|---|---|
| `entry_id` | string | The weigh-in. |

### `cardio_start`

The user started a cardio session. The line's `ts` is the start time.

| Field | Type | Meaning |
|---|---|---|
| `entry_id` | string | Unique id of the session, such as `c1795363200`: `c` and the epoch second of its start, with `_1`, `_2` added on a collision. |
| `activity` | string | Activity id. |
| `name` | string | Activity display name. |

A `cardio_start` with no later `cardio` or `cardio_clear` for its `entry_id` is the cardio session in progress. At most one is open, and never while a lifting session is open.

### `cardio`

A finished cardio session, or an edit of one. Written when the user stops a session, enters a past one by hand, or edits one.

| Field | Type | Meaning |
|---|---|---|
| `entry_id` | string | The session. A new `entry_id` with no `cardio_start` is a session entered by hand. |
| `activity` | string | Activity id. An edit can change it. |
| `name` | string | Activity display name. |
| `started_at` | string | When the session started, same format as `ts`. |
| `duration_sec` | int | Active time, 1 to 86400. Set by the user, so it need not equal the time to this line's `ts`. |
| `distance_m` | int, optional | Distance in meters, 1 to 1000000. Absent when not given. |
| `rpe` | number, optional | Rate of perceived exertion for the session, same format as on `set`. Absent when not given. |
| `notes` | string, optional | The user's note, at most 200 characters. Absent when not given. |

**Cardio identity.** A cardio session is identified by `entry_id`. An edit writes a new `cardio` line with the same `entry_id`. The newest `cardio` or `cardio_clear` line for an `entry_id` decides it.

### `cardio_clear`

The user deleted a finished cardio session, or discarded the one in progress. It no longer counts.

| Field | Type | Meaning |
|---|---|---|
| `entry_id` | string | The session. |

## Computing the desktop metrics

First resolve sets: newest `set` per identity wins, drop cleared sets (a clear can come after `session_end`), drop sets from sessions with no `session_end`. Then add each `one_off` entry not cleared by `one_off_clear` as its sets (see `one_off`). Then drop the `progression` lines of deleted exercises: those whose (`session_id`, `exercise`, `tier`) had `set` lines and has no resolved set left.

| Metric | How |
|---|---|
| Estimated 1RM | The best estimate of any `set` with `actual_reps > 0` in each session, at every tier, plotted by the session's start. A set's estimate is Epley on its load: a single is its load, otherwise `load * (1 + min(actual_reps, 12) / 30)`, since Epley is not trusted past 12 reps; 0 for a load of 0 or less. The phone rounds it to whole lb. A set's load is its `weight`, or for a bodyweight move (one with a bodyweight factor, see `exercise_meta`) `factor * body weight + added`: body weight is the set's `bodyweight_lb`, else the body weight in effect on the session's day; added is `added_lb`, else `weight`; for an assisted move (an `assisted_` id, or one whose `exercise_meta` parent is one) it is help and always counts against body weight, whatever sign was stored. A bodyweight set with no body weight on record has no load and no estimate. |
| Weekly volume and tonnage per exercise | Volume = sum of `actual_reps`. Tonnage = sum of `weight * actual_reps`, using each set's own `weight`. Group by `exercise`, `tier`, and the ISO week of `ts`. A top-sets line adds its one set only: the reps and weights of the exercise's other sets are not known. |
| Sets per muscle | Count `set` lines with `actual_reps > 0`; a top-sets line counts `sets`. |
| GZCLP stalls and resets | `progression` lines with `kind` `stage_change` (stall) and `reset`, by `ts`, with `from_stage`, `to_stage`, and weights. |
| Cycle timeline | `progression` lines with `tier` `cycle` or `custom`: `cycle_up` and `cycle_repeat` mark the end of each cycle (repeats are the cycle's stalls); `cycle_week` and `cycle_base` give the position after each, and `scheme` tells a `custom` exercise's cycles apart. |
| Session duration | The newest `session_edit.duration_sec` for the session, else `session_end.duration_sec`, by `started_at` (the newest `session_edit.started_at`, else `session_end.started_at`). |
| Workouts per week | Count of `session_end` lines whose session has at least one set, by ISO week of `started_at`. Group by `program` to compare programs. |
| Actual rest vs target | `rest_sec` against `rest_target_sec` on each `set`. Group by the previous set's tier, which is the tier the target came from. |
| Prescribed vs used weight | `weight` against `target_weight` on each `set`. |
| Working weight over time | Replay `progression` lines, or take `weight` from `set` lines. |
| Body weight | Resolve weigh-ins (newest `body_weight` per `entry_id`, drop cleared ones), take each day's value, and plot it with the mean of the day values in the 7 days ending on each day. |
| Cardio time per week | Resolve cardio (newest `cardio` per `entry_id`, drop cleared ones, ignore `cardio_start`), sum `duration_sec` by the Monday week of the local date of `started_at`, grouped by `activity`. |
| Relative strength | Each session's best estimated 1RM divided by the body weight in effect that day: the latest day value on or before the session's day. Sessions before the first weigh-in have no ratio. |

## Example

```jsonl
{"v":2,"seq":1,"ts":"2026-11-01T09:00:00-08:00","type":"program_start","five_rm":{"squat":245,"bench":175,"deadlift":295,"ohp":115},"program":"gzclp"}
{"v":2,"seq":2,"ts":"2026-11-01T09:00:00-08:00","type":"increments","upper_step":5,"lower_step":10,"cycle_bump":5}
{"v":2,"seq":3,"ts":"2026-11-01T09:00:00-08:00","type":"exercise_define","exercise":"squat","name":"Squat","lower":true}
{"v":2,"seq":25,"ts":"2026-11-01T09:00:00-08:00","type":"progression","exercise":"squat","tier":"t1","kind":"initial","to_weight":210,"to_stage":"5x3+","five_rm":245}
{"v":2,"seq":26,"ts":"2026-11-01T09:00:00-08:00","type":"progression","exercise":"squat","tier":"t2","kind":"initial","to_weight":160,"to_stage":"3x10"}
{"v":2,"seq":27,"ts":"2026-11-01T09:00:00-08:00","type":"progression","exercise":"squat","tier":"cycle","kind":"initial","to_weight":160,"to_stage":"3x12","cycle_week":1,"cycle_base":160}
{"v":2,"seq":37,"ts":"2026-11-02T18:40:00-08:00","type":"progression","exercise":"lat_pulldown","tier":"t3","kind":"initial","to_weight":100,"to_stage":"3x15+"}
{"v":2,"seq":38,"ts":"2026-11-02T18:42:05-08:00","type":"session_start","session_id":"s1794191725","program":"gzclp","day":"A1","mode":"program","counts":true}
{"v":2,"seq":39,"ts":"2026-11-02T18:45:10-08:00","type":"set","session_id":"s1794191725","exercise":"squat","tier":"t1","stage":"5x3+","set_index":1,"target_reps":3,"actual_reps":3,"target_weight":210,"weight":210,"amrap":false}
{"v":2,"seq":40,"ts":"2026-11-02T18:48:20-08:00","type":"set","session_id":"s1794191725","exercise":"squat","tier":"t1","stage":"5x3+","set_index":2,"target_reps":3,"actual_reps":3,"target_weight":210,"weight":215,"amrap":false,"rest_sec":190,"rest_target_sec":180,"rpe":8.5}
{"v":2,"seq":41,"ts":"2026-11-02T19:00:00-08:00","type":"exercise_swap","session_id":"s1794191725","exercise":"lat_pulldown","tier":"t3","substitute":"seated_cable_row"}
{"v":2,"seq":42,"ts":"2026-11-02T19:03:10-08:00","type":"set","session_id":"s1794191725","exercise":"seated_cable_row","tier":"t3","stage":"3x15+","set_index":1,"target_reps":15,"actual_reps":15,"target_weight":0,"weight":100,"amrap":false,"rest_sec":190,"rest_target_sec":180}
{"v":2,"seq":57,"ts":"2026-11-02T19:31:40-08:00","type":"progression","exercise":"squat","tier":"t1","kind":"weight_increase","from_weight":210,"to_weight":220,"from_stage":"5x3+","to_stage":"5x3+","session_id":"s1794191725"}
{"v":2,"seq":60,"ts":"2026-11-02T19:31:40-08:00","type":"session_end","session_id":"s1794191725","program":"gzclp","day":"A1","started_at":"2026-11-02T18:42:05-08:00","duration_sec":2975}
{"v":2,"seq":61,"ts":"2026-11-02T21:05:00-08:00","type":"session_edit","session_id":"s1794191725","duration_sec":3120}
{"v":2,"seq":62,"ts":"2026-11-03T07:00:00-08:00","type":"program","program":"ppl"}
{"v":2,"seq":63,"ts":"2026-11-03T20:00:00-08:00","type":"stretch_routine_define","routine":"evening","name":"Evening","moves":[{"move":"lats_childs_pose","hold_sec":30},{"move":"hips_pigeon","hold_sec":60}]}
{"v":2,"seq":64,"ts":"2026-11-03T21:00:00-08:00","type":"stretch","id":"st1793768400","at":"2026-11-03T21:00:00-08:00","routine":"evening","duration_sec":115,"moves":["lats_childs_pose","hips_pigeon"]}
{"v":2,"seq":65,"ts":"2026-11-04T08:00:00-08:00","type":"stretch_routine_remove","routine":"evening"}
{"v":2,"seq":90,"ts":"2026-11-20T19:10:00-08:00","type":"progression","exercise":"squat","tier":"cycle","kind":"cycle_up","from_weight":180,"to_weight":165,"from_stage":"3x8","to_stage":"3x12","session_id":"s1795656000","cycle_week":1,"cycle_base":165}
{"v":2,"seq":91,"ts":"2026-11-20T19:10:00-08:00","type":"progression","exercise":"leg_curl","tier":"cycle","kind":"cycle_repeat","from_weight":80,"to_weight":70,"from_stage":"3x8","to_stage":"3x12","session_id":"s1795656000","cycle_week":1,"cycle_base":70}
{"v":2,"seq":92,"ts":"2026-11-21T07:02:00-08:00","type":"body_weight","entry_id":"w1795791720","at":"2026-11-21T07:02:00-08:00","weight":182.4}
{"v":2,"seq":93,"ts":"2026-11-21T07:05:00-08:00","type":"body_weight","entry_id":"w1795791720","at":"2026-11-21T07:02:00-08:00","weight":181.4}
{"v":2,"seq":94,"ts":"2026-11-21T20:30:00-08:00","type":"body_weight","entry_id":"w1795710600","at":"2026-11-20T07:10:00-08:00","weight":182.0}
{"v":2,"seq":95,"ts":"2026-11-21T20:31:00-08:00","type":"body_weight_clear","entry_id":"w1795710600"}
{"v":2,"seq":96,"ts":"2026-11-22T08:00:00-08:00","type":"cardio_start","entry_id":"c1795363200","activity":"running","name":"Running"}
{"v":2,"seq":97,"ts":"2026-11-22T08:41:30-08:00","type":"cardio","entry_id":"c1795363200","activity":"running","name":"Running","started_at":"2026-11-22T08:00:00-08:00","duration_sec":2490,"distance_m":8047,"rpe":7.0}
{"v":2,"seq":98,"ts":"2026-11-22T20:15:00-08:00","type":"cardio","entry_id":"c1795312800","activity":"basketball","name":"Basketball","started_at":"2026-11-21T18:00:00-08:00","duration_sec":4500,"notes":"Pickup at the Y"}
{"v":2,"seq":99,"ts":"2026-11-22T20:16:00-08:00","type":"cardio","entry_id":"c1795312800","activity":"basketball","name":"Basketball","started_at":"2026-11-21T18:00:00-08:00","duration_sec":3900,"notes":"Pickup at the Y"}
{"v":2,"seq":100,"ts":"2026-11-23T07:00:00-08:00","type":"cardio_start","entry_id":"c1795446000","activity":"cycling","name":"Cycling"}
{"v":2,"seq":101,"ts":"2026-11-23T07:00:20-08:00","type":"cardio_clear","entry_id":"c1795446000"}
{"v":2,"seq":102,"ts":"2026-11-24T08:00:00-08:00","type":"program_define","program":"my_ppl","name":"My PPL","from":"ppl","days":[{"day":"push_a","title":"Push A","exercises":[{"exercise":"bench","sets":5,"reps":[8,6,5]},{"exercise":"lateral_raise","sets":3,"reps":[12,10,8]}]},{"day":"pull_a","title":"Pull A","exercises":[{"exercise":"deadlift","sets":3,"reps":[5,5,3]}]}]}
{"v":2,"seq":103,"ts":"2026-11-24T08:00:30-08:00","type":"program","program":"my_ppl"}
{"v":2,"seq":104,"ts":"2026-11-24T18:00:00-08:00","type":"progression","exercise":"bench","tier":"custom","kind":"initial","to_weight":155,"to_stage":"5x8","cycle_week":1,"cycle_base":155,"scheme":"5x8,6,5"}
{"v":2,"seq":105,"ts":"2026-11-24T19:10:00-08:00","type":"progression","exercise":"bench","tier":"custom","kind":"week_advance","from_weight":155,"to_weight":160,"from_stage":"5x8","to_stage":"5x6","session_id":"s1795831200","cycle_week":2,"cycle_base":155,"scheme":"5x8,6,5"}
{"v":2,"seq":106,"ts":"2026-12-01T07:00:00-08:00","type":"program_remove","program":"my_ppl"}
{"v":2,"seq":107,"ts":"2026-12-01T08:00:00-08:00","type":"exercise_meta","exercise":"pull_up","bodyweight_factor":1.0}
{"v":2,"seq":108,"ts":"2026-12-01T08:05:00-08:00","type":"set","session_id":"s1795831200","exercise":"pull_up","tier":"t3","stage":"3x15+","set_index":1,"target_reps":15,"actual_reps":12,"target_weight":0,"weight":0,"amrap":false,"added_lb":10.0,"bodyweight_lb":180.0}
{"v":2,"seq":109,"ts":"2026-12-01T09:00:00-08:00","type":"stretch","id":"st1795834800","at":"2026-12-01T09:00:00-08:00","routine":"flexibility","duration_sec":600,"moves":["hip_flexor","hamstring"]}
{"v":2,"seq":110,"ts":"2026-12-01T09:15:00-08:00","type":"stretch_clear","id":"st1795834800"}
{"v":2,"seq":111,"ts":"2026-12-01T09:30:00-08:00","type":"water","id":"wt1795836600","at":"2026-12-01T09:30:00-08:00","ml":350}
{"v":2,"seq":112,"ts":"2026-12-01T09:35:00-08:00","type":"water_clear","id":"wt1795836600"}
{"v":2,"seq":113,"ts":"2026-12-01T12:30:00-08:00","type":"food_estimate","meal":"20261201T123000-0800.jpg","label":"Chicken rice bowl","kcal_low":600,"kcal_high":800,"confirmed":true}
{"v":2,"seq":114,"ts":"2026-12-02T08:00:00-08:00","type":"exercise_remap","from":"pull_ups","to":"pull_up","bodyweight":true}
{"v":2,"seq":115,"ts":"2026-12-03T18:00:00-08:00","type":"session_start","session_id":"s1796349600","program":"gzclp","day":"B1","mode":"program","counts":true}
{"v":2,"seq":116,"ts":"2026-12-03T18:04:00-08:00","type":"set","session_id":"s1796349600","exercise":"ohp","tier":"t1","stage":"5x3+","set_index":1,"target_reps":3,"actual_reps":2,"target_weight":100,"weight":100,"amrap":false}
{"v":2,"seq":117,"ts":"2026-12-03T18:40:00-08:00","type":"progression","exercise":"ohp","tier":"t1","kind":"stage_change","from_weight":100,"to_weight":100,"from_stage":"5x3+","to_stage":"6x2+","session_id":"s1796349600"}
{"v":2,"seq":118,"ts":"2026-12-03T18:40:00-08:00","type":"session_end","session_id":"s1796349600","program":"gzclp","day":"B1","started_at":"2026-12-03T18:00:00-08:00","duration_sec":2400}
{"v":2,"seq":119,"ts":"2026-12-03T20:00:00-08:00","type":"set_clear","session_id":"s1796349600","exercise":"ohp","tier":"t1","set_index":1}
{"v":2,"seq":120,"ts":"2026-12-04T18:48:00-08:00","type":"session_start","session_id":"s1796438880","program":"gzclp","day":"B1","mode":"top","counts":true}
{"v":2,"seq":121,"ts":"2026-12-04T18:48:20-08:00","type":"set","session_id":"s1796438880","exercise":"ohp","tier":"t1","stage":"5x3+","set_index":1,"target_reps":3,"actual_reps":4,"target_weight":95,"weight":95,"amrap":false,"sets":5}
{"v":2,"seq":122,"ts":"2026-12-04T18:50:00-08:00","type":"session_end","session_id":"s1796438880","program":"gzclp","day":"B1","started_at":"2026-12-04T18:10:00-08:00","duration_sec":2400}
{"v":2,"seq":123,"ts":"2026-12-04T19:02:00-08:00","type":"session_edit","session_id":"s1796438880","duration_sec":3000,"started_at":"2026-12-04T18:00:00-08:00"}
{"v":2,"seq":124,"ts":"2026-12-05T07:30:00-08:00","type":"session_start","session_id":"s1796484600","program":"gzclp","day":"A2","mode":"quick","counts":false}
{"v":2,"seq":125,"ts":"2026-12-05T07:30:00-08:00","type":"set","session_id":"s1796484600","exercise":"handstand_press","tier":"custom","stage":"2x5","set_index":1,"target_reps":5,"actual_reps":5,"target_weight":0,"weight":0,"amrap":false,"added_lb":0.0,"bodyweight_lb":181.4}
{"v":2,"seq":126,"ts":"2026-12-05T07:30:00-08:00","type":"set","session_id":"s1796484600","exercise":"handstand_press","tier":"custom","stage":"2x5","set_index":2,"target_reps":5,"actual_reps":5,"target_weight":0,"weight":0,"amrap":false,"added_lb":0.0,"bodyweight_lb":181.4}
{"v":2,"seq":127,"ts":"2026-12-05T07:30:00-08:00","type":"session_end","session_id":"s1796484600","program":"gzclp","day":"A2","started_at":"2026-12-05T07:25:00-08:00","duration_sec":300,"counts":false}
{"v":2,"seq":128,"ts":"2026-12-05T15:30:00-08:00","type":"food_estimate","meal":"20261205T153000-0800.scan","label":"Greek yogurt","kcal_low":225,"kcal_high":225,"confirmed":true,"barcode":"0012345678905","brand":"Plain Dairy","servings":1.5}
{"v":2,"seq":129,"ts":"2026-12-06T09:30:00-08:00","type":"set","session_id":"s1796578200","exercise":"bulgarian_split_squat","tier":"custom","stage":"1x10","set_index":1,"target_reps":8,"actual_reps":8,"target_weight":0,"weight":25,"amrap":false,"added_lb":25.0,"bodyweight_lb":180.0,"left":10,"right":8}
{"v":2,"seq":130,"ts":"2026-12-06T09:45:00-08:00","type":"set","session_id":"s1796579100","exercise":"plank","tier":"custom","stage":"1x40","set_index":1,"target_reps":0,"actual_reps":0,"target_weight":0,"weight":25,"amrap":false,"added_lb":25.0,"bodyweight_lb":180.0,"seconds":45,"target_seconds":40}
{"v":2,"seq":131,"ts":"2026-12-07T07:30:00-08:00","type":"one_off","id":"o1796657400","exercise":"push_up","set_index":1,"actual_reps":20,"weight":0,"added_lb":0.0,"bodyweight_lb":181.4}
{"v":2,"seq":132,"ts":"2026-12-07T07:32:00-08:00","type":"one_off","id":"o1796657520","exercise":"pull_up","set_index":1,"actual_reps":8,"weight":0,"added_lb":0.0,"bodyweight_lb":181.4}
{"v":2,"seq":133,"ts":"2026-12-07T07:40:00-08:00","type":"one_off_clear","id":"o1796657520"}
{"v":2,"seq":134,"ts":"2026-12-07T18:00:00-08:00","type":"session_start","session_id":"s1796695200","program":"gzclp","day":"A2","mode":"program","counts":true}
{"v":2,"seq":135,"ts":"2026-12-07T18:03:00-08:00","type":"session_discard","session_id":"s1796695200"}
```

## Golden log

`flutter/test/fixtures/logs/golden-log.jsonl` is a synthetic log with every type above and every session mode, one-off sets, sessions that end with no set (an old `session_end` and a `session_discard`), plus one unknown type and one version 1 line that readers skip. `flutter/test/log/golden_test.dart` folds it and compares the result with `golden-log.digest.txt` next to it, the Kotlin app's frozen digest, so a change that alters how any old line reads fails. A new type fails the test until the fixture has a line of it. An intended change goes in `golden-log.changed-digest.txt`, as `flutter/test/fixtures/README.md` describes.
