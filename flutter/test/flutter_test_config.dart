import 'dart:async';

import 'package:repsilon/platform/app_name.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  nameTheApp();
  await testMain();
}

/// Gives the app a fixed name, so a fork's own `app.properties` breaks no test.
void nameTheApp() => appName = 'Repsilon';
