# Repsilon in Flutter

The Flutter port of Repsilon (ADR 37). The Kotlin app in `../app` is its oracle; `../oracle/README.md` says how the two are compared.

```bash
mise use -g flutter@3.50.3   # the version pinned in pubspec.yaml
flutter pub get
dart test test/log test/engine   # pure Dart: the log and the engine
flutter test                     # everything, widgets included
flutter analyze
dart format lib test
```
