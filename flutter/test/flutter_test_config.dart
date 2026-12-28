import 'dart:async';
import 'dart:io';

import 'package:repsilon/platform/app_name.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  nameTheApp();
  await testMain();
}

/// Gives the app its name, as `main` does.
void nameTheApp() =>
    appName = appNameIn(File('app.properties').readAsStringSync());
