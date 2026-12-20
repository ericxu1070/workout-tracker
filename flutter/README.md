# Repsilon in Flutter

Repsilon's app (ADR 37, ADR 108). The Kotlin app it replaced left frozen output behind as test fixtures; `test/fixtures/README.md` says what each guards.

```bash
mise use -g flutter@3.50.3   # the version pinned in pubspec.yaml
flutter pub get
dart test test/log test/engine   # pure Dart: the log and the engine
flutter test                     # everything, widgets included
flutter analyze
dart format lib test
```
