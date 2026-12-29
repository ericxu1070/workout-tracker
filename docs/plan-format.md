# Plan file format

A plan file is a training program that Repsilon can import: Settings, then the program page, then
New program, then Import a plan. The app shows the plan for review, and nothing is saved before
the user taps Save program.

Write one JSON object in UTF-8, up to 64 KB, in a file that ends in `.json` or `.txt`. No comments,
no text around the JSON.

The program must also fit in 16,384 bytes as the app saves it, without spaces or ignored fields:
about 150 exercises in all days together. The app refuses a longer plan and says how many exercises
to take out.

## Example

```json
{
  "version": 1,
  "name": "Two-day full body",
  "weekdays": [1, 4],
  "days": [
    {
      "title": "Full body A",
      "exercises": [
        {
          "exercise": "squat",
          "sets": 3,
          "reps": [5, 5, 5],
          "progression": { "kind": "weight", "weeks": 0, "lb": 5 }
        },
        {
          "exercise": "dumbbell_bench_press",
          "sets": 3,
          "reps": [8, 8, 8],
          "progression": { "kind": "reps", "top": 12, "lb": 5 }
        },
        {
          "exercise": "plank",
          "sets": 3,
          "reps": [30, 30, 30],
          "progression": { "kind": "reps", "top": 45, "lb": 0 }
        }
      ]
    },
    {
      "title": "Full body B",
      "exercises": [
        {
          "exercise": "deadlift",
          "sets": 2,
          "reps": [5, 5, 5],
          "progression": { "kind": "weight", "weeks": 1, "lb": 10 }
        },
        {
          "exercise": "lat_pulldown",
          "sets": 3,
          "reps": [12, 10, 8]
        },
        {
          "exercise": "face_pull",
          "sets": 2,
          "reps": [15, 15, 15],
          "progression": { "kind": "none" }
        }
      ]
    }
  ]
}
```

## Fields

| Field | Value |
| --- | --- |
| `version` | `1` |
| `name` | The program's name, 1 to 40 characters |
| `weekdays` | Optional. The days to train, different numbers from 1 (Monday) to 7 (Sunday), as many as there are `days` |
| `days` | 1 to 7 workouts, in the order they are done |
| `days[].title` | The workout's name, 1 to 40 characters |
| `days[].exercises` | At least one, in order, none twice in the same workout |
| `exercise` | An ID from the list below |
| `sets` | 1 to 10 |
| `reps` | Three numbers from 1 to 50: the reps per set in weeks 1, 2 and 3 |
| `progression` | Optional. How the exercise gets harder, see below |

All numbers are whole numbers. For an exercise held for time, `reps` and `top` are seconds. Leave
out rest times, notes and starting weights: the app ignores fields that are not in this table.

## Progression

With a `progression`, the three `reps` must be the same number.

| `progression` | Meaning |
| --- | --- |
| `{ "kind": "weight", "weeks": 1, "lb": 5 }` | Add `lb` every `weeks` weeks (0 to 4). `0` means after every workout |
| `{ "kind": "reps", "top": 12, "lb": 5 }` | Add reps up to `top` (from `reps` to 50), then add `lb` and start again at `reps` |
| `{ "kind": "none" }` | Keep the same weight |
| left out | A 3-week wave that uses the three `reps` in turn, then starts again |

`weeks`, `top` and `lb` are whole numbers. `lb` is in pounds, 0 to 50. The app has no kilograms, so convert first: 2.5 kg is about 5 lb.

## Exercise IDs

Use only these IDs. Pick the closest one when an exercise is not here.

### Barbell

`squat`, `bench`, `deadlift`, `ohp`, `barbell_row`, `barbell_curl`, `romanian_deadlift`,
`incline_bench_press`, `close_grip_bench_press`, `preacher_curl`, `skullcrusher`,
`front_squat`, `hip_thrust`, `decline_bench_press`, `upright_row`, `push_press`,
`pendlay_row`, `sumo_deadlift`, `trap_bar_deadlift`, `rack_pull`, `good_morning`,
`barbell_shrug`, `reverse_curl`, `stiff_leg_deadlift`

### Dumbbell

`dumbbell_row`, `incline_db_press`, `lateral_raise`, `rear_delt_fly`, `hammer_curl`,
`overhead_tricep_extension`, `calf_raise`, `dumbbell_bench_press`,
`dumbbell_shoulder_press`, `shrug`, `chest_supported_row`, `dumbbell_curl`,
`incline_dumbbell_curl`, `lunge`, `goblet_squat`, `dumbbell_fly`, `single_leg_deadlift`,
`single_leg_calf_raise`, `single_arm_rear_delt_fly`, `single_arm_lateral_raise`,
`single_arm_dumbbell_curl`, `incline_dumbbell_fly`, `dumbbell_pullover`, `front_raise`,
`arnold_press`, `concentration_curl`, `tricep_kickback`, `dumbbell_wrist_curl`,
`reverse_wrist_curl`, `step_up`, `reverse_lunge`, `dumbbell_side_bend`

### Kettlebell

`kettlebell_swing`

### Cable

`lat_pulldown`, `seated_cable_row`, `chest_fly`, `face_pull`, `tricep_pushdown`,
`cable_rear_delt_fly`, `cable_lateral_raise`, `straight_arm_pulldown`, `cable_curl`,
`cable_crunch`, `single_arm_cable_rear_delt_fly`, `single_arm_cable_lateral_raise`,
`single_arm_cable_curl`, `cable_overhead_tricep_extension`, `rope_pushdown`,
`cable_pull_through`, `cable_glute_kickback`, `pallof_press`, `cable_woodchop`

### Machine

`leg_press`, `leg_curl`, `leg_extension`, `machine_chest_press`, `pec_deck`,
`reverse_pec_deck`, `machine_shoulder_press`, `t_bar_row`, `hack_squat`,
`seated_calf_raise`, `hip_abduction`, `hip_adduction`, `back_extension`,
`seated_leg_curl`, `machine_row`, `smith_machine_squat`, `leg_press_calf_raise`

### Bodyweight

`push_up`, `weighted_push_up`, `assisted_push_up`, `pull_up`, `weighted_pull_up`,
`assisted_pull_up`, `chin_up`, `weighted_chin_up`, `assisted_chin_up`, `dip`,
`weighted_dip`, `assisted_dip`, `muscle_up`, `weighted_muscle_up`, `assisted_muscle_up`,
`inverted_row`, `weighted_inverted_row`, `assisted_inverted_row`, `pistol_squat`,
`weighted_pistol_squat`, `assisted_pistol_squat`, `handstand_press`, `incline_push_up`,
`knee_push_up`, `diamond_push_up`, `archer_push_up`, `pike_push_up`,
`elevated_pike_push_up`, `wall_handstand_push_up`, `scapular_pull_up`,
`negative_pull_up`, `l_sit_pull_up`, `archer_pull_up`, `bench_dip`, `ring_dip`,
`bodyweight_squat`, `bulgarian_split_squat`, `shrimp_squat`, `glute_bridge`,
`nordic_curl`, `hanging_knee_raise`, `hanging_leg_raise`, `toes_to_bar`,
`ab_wheel_rollout`, `one_arm_push_up`, `one_arm_pull_up`, `decline_push_up`,
`jump_squat`, `cossack_squat`, `single_leg_glute_bridge`, `crunch`, `sit_up`,
`lying_leg_raise`, `reverse_crunch`, `russian_twist`, `bicycle_crunch`, `dead_bug`,
`mountain_climber`, `bird_dog`

### Held for time

`side_plank`, `wall_sit`, `dead_hang`, `flexed_arm_hang`, `l_sit`, `hollow_hold`,
`superman_hold`, `wall_handstand_hold`, `glute_bridge_hold`, `plank`, `farmers_carry`,
`copenhagen_side_plank`, `high_plank`, `reverse_plank`

### The user's own exercises

An exercise the user added in the app works too. Its ID is its name in lower case, with `_` for
every run of other characters: "Zercher squat" is `zercher_squat`. The plan is refused if the user
does not have it.
