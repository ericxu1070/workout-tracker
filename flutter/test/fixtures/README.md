# Test fixtures

The Kotlin app was the oracle for the Flutter port (ADR 37) until the cutover (ADR 108) deleted it. These files are its output, frozen at the rollback sha that ADR names, and the Dart tests in `flutter/test/` read them with paths relative to `flutter/`. Nothing writes the Kotlin side any more: a fixture changes only where the Dart code changes it on purpose, in a `_changed` or `changed/` file the Dart tests write.

## Log digest

`flutter/test/log/digest.dart`, `digest(lines, today)`, turns a log into the text the Kotlin app's `Digest.kt` printed, byte for byte. The rules below say how every value prints.

### Reading a file

1. Drop every byte after the last `\n` (a line still being appended). A file with no `\n` has no lines.
2. Decode the rest as UTF-8. Each maximal ill-formed subpart becomes one U+FFFD, except that Java turns an encoded surrogate (`ED A0..BF` and a continuation byte) into one U+FFFD, and `ED A0..BF` before any other byte into one U+FFFD for the two. Dart's `utf8.decode(allowMalformed: true)` gives one per byte, so `readLogText` rewrites those sequences first.
3. Split at `\r\n`, `\n` or a lone `\r`.
4. `digest` drops blank lines: lines made only of U+0009 to U+000D, U+001C to U+001F, U+0020, U+00A0, U+1680, U+2000 to U+200A, U+2028, U+2029, U+202F, U+205F and U+3000 (Kotlin `isBlank`). U+0085, U+FEFF and U+200B are not blank, though Dart's `trim()` removes the first two.
5. Each line left decodes with `LogCodec.decode` or counts as undecodable.

### Values

| Value | Prints as |
|---|---|
| null | `null` |
| Int, Long | decimal, `-` when negative |
| Boolean | `true` or `false` |
| String | `q`: in `"`, with `"` and `\` escaped by `\`, and every UTF-16 code unit outside 0x20 to 0x7E as `\u` and 4 lowercase hex digits (a surrogate pair is two escapes) |
| Double | `num`, below |
| Float (`Segment.share`, `Segment.intensity`) | widened exactly to a double, then `num`. Both come from float32 arithmetic in Kotlin: `share` is `sec` as a float32 divided by `total`, the sum of the day's `sec` as a float32 (or float32 `1 / kinds` when `total` is 0); `intensity` is the double `load / full` clamped to 0..1, then rounded to float32. |
| Timestamp | `yyyy-MM-ddTHH:mm:ss` and the offset, `Z` for zero, else `+HH:MM` or `-HH:MM`: the log's own form |
| Date | `yyyy-MM-dd` |
| Enum (`Muscle`, `DayMix` kind) | its Kotlin name, unquoted; an equipment enum prints quoted |
| List of strings | `[`, each item through `q`, joined by `,`, `]` |
| Wave | `SETSx[r1,r2,r3]` |

Integer arithmetic follows the JVM: an `Int` sum wraps at 32 bits and a `Long` sum at 64. The corpus makes the `Int` sums wrap: two 2,000,000,000 m rides in one week give a negative `distanceM` on an ` activity` line, and top sets of 2147483647 give a negative `sets` on a muscle line. Dart's `int` has 64 bits, so the port wraps those sums to 32 bits itself, unless the Kotlin changes first.

`num(d)` takes the exact binary value of the double, rounds it half-even to 6 decimal places, drops trailing zeros and a trailing point, and never uses an exponent. Negative zero, and anything that rounds to zero, prints `0`. NaN prints `NaN`; infinities print `Infinity` and `-Infinity`. Examples: `0.1` prints `0.1`, `100.0` prints `100`, `1/3` prints `0.333333`, `0.0078125` (a tie) prints `0.007812`, `0.0234375` prints `0.023438`, `2.5e-7` prints `0`, `1e21` prints `1000000000000000000000`, and `1e300` prints all 301 digits of its exact integer value. Dart's `toStringAsFixed(6)` differs: it rounds ties away from zero and switches to an exponent from 1e21.

### Order

Strings sort by UTF-16 code units, the order both Kotlin and Dart `compareTo` use. Pairs sort by their first part, then their second. Dates sort by date.

1. `lines=N decoded=D undecodable=U`: N counts the lines left after step 4.
2. `event "TYPE"=COUNT` for each decoded type, sorted by type. The type is the log's `type` value.
3. The folded state, below.

If folding or printing throws any exception, the digest is line 1 and then the single line `threw`: no event lines, and no exception class or message.

The state prints in this order. "Insertion" means the fold's map order, which is the order keys were first added.

| Line | One per | Order |
|---|---|---|
| `started=` | | |
| `nextDay` | | |
| `fiveRm` | exercise | key |
| `increments` | | |
| `move` | exercise whose move differs from the built-in catalog's | id |
| `gz` | exercise and tier | exercise, then tier id |
| `cycle` | exercise | key |
| `custom` | exercise and scheme | exercise, then scheme |
| `program`, ` day`, `  slot` | custom program, its days, their slots | insertion, list order, list order |
| `dayList` | program and day | program, then day |
| `next` | program | key |
| `active=null`, or `active` with ` swap` and ` set` lines | | swaps by exercise then tier id; sets in insertion order |
| `session` with ` set` lines | finished session | list order; sets in list order |
| `oneOff` with ` set` lines | one-off set | insertion |
| `record` | history record | list order |
| `bodyWeight` | weigh-in | id |
| `cardio` | cardio session | id |
| `cardioActive` | | |
| `meta` | exercise | exercise |
| `stretch` | stretch | id |
| `stretchRoutine` with ` move` lines | custom routine | insertion; moves in list order |
| `water` | water entry | id |
| `food` | meal | meal |
| `estimate` | exercise | key |
| `margin` | exercise and tier | exercise, then tier |
| `remappedFrom` | | items sorted |
| `muscles1` | muscle worked on `today` | muscle name |
| `muscles7` | muscle worked from `today - 6` to `today` | muscle name |
| `musclesAll` | muscle worked up to `today` | muscle name |
| `dayMix` | day and segment | date; segments in list order |
| `streak` | | |
| `week` with ` activity`, ` day`, ` lift` (`  now`, `  prev`) | week from the Monday of the first logged day (or of `today`) through `today` | date; activities and lifts in list order; days by date |

A ` set` line on a session also prints `at=` (the set's time, or `null`) and `gap=` (its gap in seconds from `setGaps`, or `null`). Optional set fields print only when set: ` rest=` when either rest value is set, ` rpe=`, ` added=`, ` bw=`, ` sets=`, ` sides=` when either side is set, and ` seconds=` when either value is set.

## Inputs

1. `logs/golden-log.jsonl`, with its digest in `golden-log.digest.txt`. The Dart tests read the same two files, except that where the port changes the digest on purpose, `golden-log.changed-digest.txt` holds the digest the Dart code prints, written by it and never by hand, and the Dart tests read it instead (`flutter/test/log/golden_test.dart` `goldenDigest`), as a trap log's `.changed-digest` replaces its `.kotlin-digest`. A test fails when the changed digest differs from Kotlin's on any line outside the inverted row and the Bulgarian split squat, whose load factors are the port's own (ADR 70, Eric 2026-12-16).
2. `logs/play-log.jsonl`, a made-up year of use written by Dart's `playLog` (ADR 84), with Kotlin's digest at 2026-12-16 in `play-log.digest.txt`, written by the Kotlin app and never by hand. `flutter/test/demo/play_data_test.dart` reads both.
3. `logs/first-workout-log.jsonl`, a first workout as ADR 88 writes it (a light start in the start's batch, a swap after a logged set, swapped again and back, a kept set cleared), with Kotlin's digest at 2030-03-15 in `first-workout-log.digest.txt`, written by the Kotlin app and never by hand. `flutter/test/log/first_workout_log_test.dart` writes the log (`FIRST_WORKOUT_LOG_UPDATE=1`) and reads both.
## Engine cases

`cases/<name>.json` holds seeded input and output pairs the Kotlin app wrote for each engine function. Dart tests in `flutter/test/engine/` replay them. Doubles compare within the tolerance in this table. Where the port changes a case on purpose, `<name>_changed.json` holds that case's Kotlin input with the Dart output, and replaces the Kotlin case with the same input (ADR 59; the figure cases follow ADR 41).

| Cases | Function | Tolerance |
|---|---|---|
| `plates.json` | `Plates.round`, `Plates.perSide`, `Plates.label` | exact: whole lb and plate sizes in steps of 2.5 |
| `warmup.json` | `Warmup.sets` | exact: integers |
| `norms.json` | `Norm.percentile`, `Norm.liftAt`, `Norm.density` | 1e-12 relative: `ln` and `exp` come from different math libraries; the largest difference seen is 1 ulp (2.3e-16) |
| `norms_meta.json` | `Norms.fromYear`, `Norms.toYear`, `Norms.lifters` | exact: integers |
| `standing.json` | `standing` | percentile 1e-12 relative, as `norms.json`; rank exact |
| `overall.json` | `overall` | percentile 1e-12 relative, as `norms.json`; rank and lb exact |
| `mets.json` | `Mets.of` | exact: the speed is `+ - * /` in Kotlin's order, so IEEE gives the same bits |
| `mets_kcal.json` | `Mets.kcal` | exact: `*` and `/` in Kotlin's order |
| `cardio_kcal.json` | `Cardio.kcal` | exact: as `mets_kcal.json` |
| `kcal_text.json` | `kcalText` | exact: a string |
| `activities_all.json` | `Activities.all` | exact: strings |
| `activities_of.json` | `Activities.of` | exact: strings |
| `activities_search.json` | `Activities.search` | exact: ids in order |
| `activities_typed.json` | `Activities.typed` | exact: strings |
| `nutrition_range.json` | `Nutrition.range` over `assets/food/calories.json` | exact: integers and a string |
| `kcal_range.json` | `Nutrition.KcalRange`, `formatted` | exact: a string, or `throws` |
| `minutes_from_4am.json` | `timeToMinutesFrom4am` | exact: integers |
| `minutes_to_time.json` | `minutesFrom4amToTime` | exact: `HH:mm`, or `throws` for NaN; ties round up and the sum wraps at 32 bits, as Kotlin's `roundToInt` and `Int` do |
| `logical_date.json` | `logicalDateOf` | exact: a date |
| `weekday_ema.json` | `WeekdayEma.update`, `predictMinutes`, `predictTime` | exact: `+ - * /` in Kotlin's order |
| `meal_tracker.json` | `MealTracker.addMeal`, `MealTracker.predict` | exact: as `weekday_ema.json`; an instant carries the offset its zone had then |
| `habit_model.json` | `rebuildHabits` from weigh-in, stretch and meal times, `HabitModel.predict`, `HabitModel.count` | exact: as `meal_tracker.json` |
| `palettes.json` | every `Palette` token of the fourteen palettes (`Palettes.all`), `thumbRing`, `thumbRinged`, `kinds`, `surfaces` (`EngineCasesUi`) | exact: ARGB |
| `prefs.json` | `Prefs` getters and setters on raw `gzclp` files (`Palettes.migrate` included), the `account` and `celebrations` keys, and the settings rows' ranges. Key names come from the Kotlin constants; the ranges and the account keys' types and defaults are copied from the literals in `ui/Settings.kt`, `ui/Water.kt` and `AccountModel.kt` | exact: strings, booleans and integers. The laptop theme's tint is exact too, though its Oklch math (`pow`, a cube root) may differ from Kotlin's in the last bits: an accent that close to a tint boundary would flip, and none of the 300 seeded accents does |
| `progression.json` | `Progression.progress`, `manualEdit`, `t1FromFiveRm`, `t2FromFiveRm`, `t1Reset`, `Cycle.baseFromFiveRm` | exact: integers, or `throws` |
| `cycle.json` | `step` and `bump` from an `AppState`'s increments and exercise meta, `Cycle.weight`, `Cycle.advance`, `Cycle.manualEdit` | exact: integers |
| `schemes.json` | `Schemes.of`, `Schemes.stageIndex`, `Wave.of`, `Wave.restSec`, `targetRir` | exact: integers and strings |
| `round5.json` | `round5` | exact: an integer, or `throws` for NaN, as Kotlin's `roundToInt` |
| `strength.json` | `e1rm`, `epley`, `epleyInt`, `epleyLoad`, `suggestLoad`, `updateEma`, `rirForSet`, `parsePrescribedReps` | exact: `+ - * /` in Kotlin's order, or `throws` |
| `load.json` | `Ladders`, `Muscles.of`, `equipmentOf`, `effectiveLoad`, `weightFieldFor`, `bodyweightFactor`, `signedAdded`, `isAssisted`, `calisthenicsProgression` | exact: as `strength.json` |
| `water.json` | `WaterLog.recommendedMl`, `expectedIntakeMl`, `intakeDeficitMl`, `shouldRemind` | exact: integers and booleans |
| `state.json` | a seeded synthetic log folded in Kotlin: `rebuildHabits`, `hasStretch`, `predictedWakeTime`, the `WaterLog` day functions, `logWater`, `shouldRemind`, `peer`, `Cardio.kcal`, `kcalText` | exact: as `habit_model.json` and `cardio_kcal.json` |
| `classifier.json` | `Classifier.square` on 50 synthetic JPEGs in `classifier/` (sizes, shapes and EXIF turns), `FoodLog.downscale` | exact: the FNV-1a 64 digest of the model's float input and the upright size. Robolectric runs no LiteRT, so comparing the model's output is a phone check (`docs/carryover.md`); `flutter/test/food/fixtures/classifier_host.json` pins the Dart host run's embeddings at a cosine of 0.95 or more. That only shows the model ran on the right photo: a BGR or transposed input keeps 0.995, and the tensor digest is what catches those. Scores are not pinned, because the first CI run moved every photo's top three by more than 1e-4 from the pin made on a Ryzen 5 1600 |
| `classifier_scores.json` | `Classifier.scored` over the bundled label table for 34 embeddings (seeded, label rows, near ties, zero, one-hot) | exact: labels in order, float32 scores and kcal |
| `food_memory.json` | `FoodMemory` writes (file bytes), reads of crafted files (entries, set aside), `suggest` and `merge` | exact: bytes, floats by their bits, or `throws` |
| `stretch_pacing.json` | `Motions.pacing` for every catalog move (`StretchCases`); Dart keeps the motions' tempos as a table in `stretch/stretch_schedule.dart` until `form/` is ported | exact: the seconds Kotlin writes |
| `stretch_schedule.json` | `MoveSchedule` spans, cues, `reps`, `spanAt` and `repAt` for seeded moves, holds and pacings | exact: `roundToInt` and `+ - * /` in Kotlin's order; `phaseFraction` and `repFraction` are Kotlin `Float`s, rounded to float32 in Dart |
| `stretch_player.json` | `StretchPlayerState` stepped through seeded advance, tick, pause, resume, toggle and skip sequences on built-in and custom routines, its state after each step, then the encoded `stretch` line from `createLoggedEvent` | exact: integers and strings; `progressFraction` is a Kotlin `Float`, each operation rounded to float32 in Dart |
| `stretch_routines.json` | `StretchRoutines.all` and `of` over seeded logs (a program begun, a workout under way, custom routines built and edited) and dates, After workout and the Flexibility day included | exact: strings, integers and booleans |
| `stretch_edits.json` | `newStretchRoutine`, `renameStretchRoutine`, `addStretchMove`, `removeStretchMove`, `moveStretchMove`, `setStretchHold` and `deleteStretchRoutine` in seeded sequences on seeded logs (names that clean, clip or collide with built-in, custom and logged ids; out-of-range indexes and holds), each command's encoded lines; Dart runs `log/commands.dart` through `stretch/stretch_writes.dart`, the routine page's edits | exact: the lines Kotlin writes |
| `mirror.json` | `Mirror.sync` on a folder log against a phone log (every line-end prefix, foreign and seeded appends, a torn or missing folder log), and `AppModel.restore` then the sync after it (CR, CRLF and BOM line ends, blank and torn lines, bad UTF-8, no program, two restores in one second); `MirrorCases`, replayed by `flutter/test/app/mirror_cases_test.dart` | exact: the bytes of the phone log, the replaced logs and the folder |

## Write proof

The Kotlin app's `log/Commands.kt` is ported to `flutter/lib/log/commands.dart`, and the append rules of `log/Store.kt` (seq numbering, one `ts` for a batch, the reload after a remap or a clear in an ended session, the torn tail and the `.old` rule) to `flutter/lib/log/store.dart`. The proof is that Dart writes the bytes Kotlin writes.

- **Sample.** `scripts/NNNN.json` holds scripts 1 to 200, written by the Kotlin app's seeded generator, and `NNNN.jsonl` holds the log Kotlin wrote for each. A script is a list of taps: each step names a `Commands` function, its arguments and the clock (`at`), with the number of lines it wrote (`n`) or a query's result (`expect`). Water, stretch-session, food and exercise-meta lines are raw `event` steps.
  - A restart a third of the way in, which reads the log back as after the app is killed, usually writes the same log. When it does not, Kotlin's restarted log is kept as `restart/NNNN.jsonl`.
- **Dart.** `flutter/test/log/commands_scripts_test.dart` plays the same scripts. It requires:
  - each step's `n` and `expect`, then the whole log, byte for byte;
  - every Kotlin line to encode back to itself;
  - a restart a third of the way in, and a switch there to Kotlin's log (Dart appends to a Kotlin log), to write what Kotlin writes restarted.
  - except in a script the port changes on purpose (ADR 60): `scripts/changed/NNNN.json` keeps Dart's `lines` by Kotlin line number, the Kotlin line numbers Dart does not write under `dropped`, Dart's `steps` results, and the `rules` that explain each difference; `CHANGED_SCRIPTS=write` rewrites them.
- **What the encoder has to match.**
  - Fields come in declaration order, nulls are left out, and defaults such as `"mode":"program"` are written.
  - Doubles print as Java's `Double.toString` does (`8.0`, `1.0E7`). `ts` prints `Z` for UTC.
  - Control characters print as lowercase `\u00xx`, and other non-ASCII characters print raw.
  - Java's `String.toByteArray` writes a lone surrogate as `?`. `store.dart` writes the same bytes.
- **A Kotlin bug the port keeps.** `Commands.label` keeps 40 UTF-16 units, so it can cut an emoji in half. The state in memory then holds a lone surrogate, but the log holds `?`, so a restart changes what the next tap writes.
  - Example: `copySplit(name = 39 × "x" + "💪 curls")`, then `renameSplit` with the same name. Straight through it writes nothing. After a restart it writes a `program_define`, because the name read back ends in `?`.
  - Dart does the same, so both write the same bytes, and the restart checks compare against Kotlin's restarted log.

## Stretch player on the device

The cues' timing is exact (`stretch_player.json`); how they sound and feel is not. Speech is `flutter_tts` with navigation audio attributes, ducking music and flushing the last word as Kotlin's `TextToSpeech` does. A tone cue is the system click (`SystemSound.click`), which Android plays only with touch sounds on, in place of Kotlin's 90 ms `ToneGenerator` beep. Haptics are `HapticFeedback.selectionClick` for a tone and `lightImpact` for words, in place of 30 ms and 50 ms one-shot vibrations. The screen is not kept on while the player runs. Each of these is checked on a phone, not here.
