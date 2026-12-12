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
| `plates.json` (3,000) | `Plates.round`, `Plates.perSide`, `Plates.label` | exact: whole lb and plate sizes in steps of 2.5 |
| `warmup.json` (1,000) | `Warmup.sets` | exact: integers |
| `norms.json` (1,200) | `Norm.percentile`, `Norm.liftAt`, `Norm.density` | 1e-12 relative: `ln` and `exp` come from different math libraries; the largest difference seen is 1 ulp (2.3e-16) |
| `norms_meta.json` (1) | `Norms.fromYear`, `Norms.toYear`, `Norms.lifters` | exact: integers |
| `standing.json` (1,000) | `standing` | percentile 1e-12 relative, as `norms.json`; rank exact |
| `overall.json` (1,000) | `overall` | percentile 1e-12 relative, as `norms.json`; rank and lb exact |
| `mets.json` (1,500) | `Mets.of` | exact: the speed is `+ - * /` in Kotlin's order, so IEEE gives the same bits |
| `mets_kcal.json` (1,000) | `Mets.kcal` | exact: `*` and `/` in Kotlin's order |
| `cardio_kcal.json` (1,000) | `Cardio.kcal` | exact: as `mets_kcal.json` |
| `kcal_text.json` (1,000) | `kcalText` | exact: a string |
| `activities_all.json` (1) | `Activities.all` | exact: strings |
| `activities_of.json` (63) | `Activities.of` | exact: strings |
| `activities_search.json` (1,128) | `Activities.search` | exact: ids in order |
| `activities_typed.json` (1,319) | `Activities.typed` | exact: strings |
