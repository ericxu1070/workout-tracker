import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../form_ui/figure_ready.dart';

/// Loads the bundled Roboto, so text is as wide as on a phone. A tap that
/// misses the widget it names fails the test. Figures draw in their first
/// frame ([figuresHere]).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  figuresHere();
  final roboto = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto.ttf'));
  await roboto.load();
  await testMain();
}
