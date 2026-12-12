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
