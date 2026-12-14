import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show trackCenter, weighed;

const _frame = Duration(microseconds: 16667);
const _frames = 70;
const _runs = 10;

void main() {
  testWidgets('each frame of either opening of the Track menu builds and '
      'paints in under 8 ms, at its best of ten runs', (tester) async {
    await launch(tester, weighed());
    TestGesture? finger;
    Future<void> tap() async {
      final g = await tester.startGesture(trackCenter(tester));
      for (var i = 0; i < 6; i++) {
        await tester.pump(_frame);
      }
      await g.up();
    }

    Future<void> hold() async {
      finger = await tester.startGesture(trackCenter(tester));
      await tester.pump(Motion.longPress - _frame);
    }

    Future<void> close() async {
      if (finger case final g?) {
        await g.moveTo(const Offset(40, 200));
        await g.up();
        finger = null;
      } else {
        await tester.tapAt(const Offset(180, 200));
      }
      await settle(tester);
    }

    for (final (name, open) in [('tap', tap), ('hold', hold)]) {
      final best = List.filled(_frames, double.infinity);
      for (var run = 0; run <= _runs; run++) {
        await open();
        for (var i = 0; i < _frames; i++) {
          final sw = Stopwatch()..start();
          await tester.pump(_frame);
          if (run > 0) {
            best[i] = math.min(best[i], sw.elapsedMicroseconds / 1000);
          }
        }
        await close();
      }
      final worst = best.reduce(math.max);
      debugPrint('$name opening: worst frame $worst ms');
      expect(worst, lessThan(8), reason: name);
    }
  }, skip: Platform.environment['CI'] == null);
}
