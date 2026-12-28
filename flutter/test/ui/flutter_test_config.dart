import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../flutter_test_config.dart' show nameTheApp;
import '../form_ui/figure_ready.dart';

/// Names the app and loads the bundled Roboto, so text is as wide as on a phone. A tap that
/// misses the widget it names fails the test. Figures draw in their first
/// frame ([figuresHere]).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  nameTheApp();
  figuresHere();
  final roboto = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto.ttf'));
  await roboto.load();
  await testMain();
}
