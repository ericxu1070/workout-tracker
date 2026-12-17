# 81. Flutter is final: kotlintodart replaces the Kotlin app

Status: Accepted (Eric, 2026-12-16). Closes the exploration in #224. Amends ADR 37.

## Context

Issue #224 explored leaving Kotlin and Compose for something faster to iterate on, and borrowing from GymMane. ADR 37 set up the Flutter port on `kotlintodart`, checked against the Kotlin app as its oracle, but left open whether the port would replace the Kotlin app. After Waves 1 to 9 of the port, Eric chose Flutter on 2026-12-16.

## Decision

- The Flutter app in `flutter/` replaces the Kotlin app in `app/` on Android, the Qt app in `desktop/` on Linux, and is the iOS app. `kotlintodart` becomes `main` at the cutover, and only Eric approves the cutover (ADR 37).
- Until the cutover, the Kotlin app on `main` stays the oracle for the log, and gets no new features. A bug found in Kotlin is fixed only in the Dart app (Eric, 2026-12-16). This replaces ADR 37's "fixed on `main` first".
- GymMane (code GPL-3.0, art CC BY-SA 4.0) stays a source of ideas and layouts only. No code, art, body-map paths or strings are copied from it without Eric's say.

## Consequences

Kotlin-only tech debt (build pins, dead code, Compose state) is closed rather than fixed, unless it also exists in the Dart app, where it is retitled for Flutter. Issues for the Qt desktop app are judged against the Flutter Linux app.

## Code paths

- `flutter/`
- `oracle/README.md`
