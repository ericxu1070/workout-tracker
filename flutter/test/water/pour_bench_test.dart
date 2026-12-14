import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'water_test.dart' show open, wait410;

const _frame = Duration(microseconds: 16667);
const _frames = 66;
const _runs = 10;

void main() {
  testWidgets('each frame of a pour into the day ring after the one the log '
      'lands in builds and paints in under 8 ms, at its best of ten runs', (
    tester,
  ) async {
    await open(tester);
    final best = List.filled(_frames, double.infinity);
    for (var run = 0; run <= _runs; run++) {
      await tester.tap(find.text('Log 250 ml'));
      for (var i = 0; i < _frames; i++) {
        final sw = Stopwatch()..start();
        await tester.pump(_frame);
        if (run > 0) {
          best[i] = math.min(best[i], sw.elapsedMicroseconds / 1000);
        }
      }
      await tester.pumpAndSettle();
      await wait410(tester);
    }
    final worst = best.skip(1).reduce(math.max);
    debugPrint(
      'pour: the log lands in ${best.first} ms, then worst frame $worst ms',
    );
    expect(worst, lessThan(8));
  }, skip: Platform.environment['CI'] == null);
}
