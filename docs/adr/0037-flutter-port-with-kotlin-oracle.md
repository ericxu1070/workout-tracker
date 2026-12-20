# 37. The Flutter port is checked against the Kotlin app as its oracle

Status: Superseded by ADR 108 (the cutover): the Kotlin oracle and oracle/parity ledgers were deleted

## Context

Repsilon is being rewritten in Flutter for Android, the Linux desktop (replacing the Qt app) and iOS. The log must not break, and a port that compiles and passes its own tests can still fold a log differently from the Kotlin app.

## Decision

- The port lives in `flutter/` in this repository, on the long-lived branch `kotlintodart`. The Kotlin app in `app/` stays on `main`, gets bug fixes only, and is the oracle: where the two disagree, Kotlin is right unless the owner rules otherwise.
- `flutter/lib/log/` and `flutter/lib/engine/` are pure Dart with no Flutter import, so `dart test` runs them in seconds.
- Both apps print one digest of a folded log, byte for byte the same text (`oracle/README.md`). The Dart reader must give the Kotlin reader's digest for the golden log, a seeded corpus of generated logs, and the owner's real log, which only the lead runs locally. There is no allowed-difference list for the log.
- Engine functions are checked on seeded inputs: Kotlin writes input and output pairs to `oracle/cases/`, and Dart replays them, doubles within a tolerance written per function.
- Screens and platform behavior are checked against a parity list (`oracle/parity/`), widget tests, golden images and the phone.
- CI skips the Kotlin build for a pull request that changes only `flutter/`, `docs/` or Markdown, and runs the `flutter` job on every pull request.
- Merging `kotlintodart` into `main` is the cutover, and only the owner approves it.

## Consequences

Kotlin test code on `kotlintodart` (the digest printer, the corpus generator, the case dumpers) runs against the same Kotlin app as `main`, because `main` merges into `kotlintodart` with merge commits. A Kotlin bug the oracle finds is fixed on `main` first.

## Code paths

- `.github/workflows/ci.yml`
- `flutter/pubspec.yaml`
- `oracle/README.md`
