import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../form_ui/figure_ready.dart';

/// Loads the bundled Roboto, the font every golden renders in, and accepts a
/// golden within [_tolerance] of its pixels: the blur under the tab bar's
/// labels differs by a few dozen pixels between Linux distributions. A tap
/// that misses the widget it names fails the test. Figures draw in their
/// first frame ([figuresHere]).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  figuresHere();
  final roboto = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto.ttf'));
  await roboto.load();
  if (goldenFileComparator case final LocalFileComparator local) {
    goldenFileComparator = _Tolerant(local.basedir.resolve('golden.dart'));
  }
  await testMain();
}

const _tolerance = 0.001;

class _Tolerant extends LocalFileComparator {
  _Tolerant(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= _tolerance) {
      if (!result.passed) {
        debugPrint(
          '$golden differs by ${result.diffPercent}, within tolerance',
        );
      }
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
