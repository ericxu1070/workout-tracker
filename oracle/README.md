# Oracle

The Kotlin app in `app/` is the oracle for the Flutter port in `flutter/` (ADR 37). This folder holds the contract both sides follow and the script that compares them.

## Log digest

One printer per side turns a log into the same text:

- Kotlin: `app/src/test/java/dev/gzclp/tracker/oracle/Digest.kt`, `digest(lines, today)`. `GoldenLogTest` uses it.
- Dart: `flutter/lib/log/digest.dart`, `digest(lines, today)`.

The text never uses a Kotlin `toString()` of a data class, `Pair`, `Map` or `Double`, or `OffsetDateTime.toString()`. Timestamps print as the log writes them (second precision, with offset), and every double prints through one helper on each side. Each side reads `lines` as the log's reading rules say, so the undecodable count matches too.

## Inputs

1. `app/src/test/resources/fixtures/golden-log.jsonl`, with its digest in `golden-log.digest.txt`. The Dart tests read the same two files.
2. A corpus of generated logs, written by the seeded Kotlin generator into a folder, one `NNNNN.jsonl` per log.
3. The owner's real log, run by the lead only, from a folder outside the repository.

## Running

```bash
oracle/run.sh IN_DIR WORK_DIR [TODAY]
```

It runs the Kotlin digest and the Dart digest over every `*.jsonl` in `IN_DIR`, writes them under `WORK_DIR/kotlin` and `WORK_DIR/dart`, and prints how many inputs there were and how many differ. `TODAY` (default `2030-03-15`) is the day the streak and the weeks are counted to.

## Engine cases

Kotlin writes seeded input and output pairs for each engine function to `oracle/cases/<name>.json`, and a Kotlin test fails when the checked-in file differs from what it writes now. Dart tests in `flutter/test/engine/` replay them. Doubles compare within the tolerance in this table.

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
