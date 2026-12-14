import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show bubbleRect, trackCenter, weighed;

const _frame = Duration(microseconds: 16667);
const _frames = 40;
const _runs = 10;

const _arc = ['Cardio', 'Stretch', 'Workout', 'Food', 'Weight'];

void main() {
  testWidgets(
    'each frame of the Track menu opening on a tap, blooming on a '
    'hold with a finger dragged across all five, blooming Workout\'s three, '
    'and growing a page from a bubble builds and paints in under 8 ms, at '
    'its best of ten runs; the ripple\'s first two frames, which build and '
    'lay out the page, cost no more than the slide push\'s of the same page',
    (tester) async {
      await launch(tester, weighed());
      final centers = <String, Offset>{};
      await tester.tap(find.bySemanticsLabel('Track').last);
      await settle(tester);
      for (final l in [..._arc, 'Program']) {
        if (l == 'Program') {
          await tester.tapAt(centers['Workout']!);
          await settle(tester);
        }
        centers[l] = bubbleRect(tester, l).center;
      }
      await tester.tapAt(const Offset(180, 60));
      await settle(tester);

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

      Future<void> held() async {
        await hold();
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> resting() async {
        await held();
        await finger!.moveTo(centers['Workout']!);
        await tester.pump(const Duration(milliseconds: 170));
      }

      Future<void> ripple() async {
        await tester.tap(find.bySemanticsLabel('Track').last);
        await settle(tester);
        await tester.tapAt(centers['Food']!);
      }

      Offset along(int i) {
        final t = i / (_frames - 1) * (_arc.length - 1);
        final k = t.floor().clamp(0, _arc.length - 2);
        return Offset.lerp(centers[_arc[k]], centers[_arc[k + 1]], t - k)!;
      }

      Future<void> close() async {
        if (finger case final g?) {
          await g.moveTo(const Offset(180, 60));
          await g.up();
          finger = null;
        } else if (find
            .bySemanticsLabel('Track')
            .hitTestable()
            .evaluate()
            .isEmpty) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tapAt(const Offset(180, 60));
        }
        await settle(tester);
      }

      Future<void> slide() async {
        await tester.ensureVisible(find.text('Meals'));
        await settle(tester);
        await tester.tap(find.text('Meals'));
      }

      final worst = <String, List<double>>{};
      for (final (name, open, move) in [
        ('tap opening', tap, null),
        ('hold bloom', hold, null),
        ('drag across five', held, along),
        ('Workout bloom', resting, null),
        ('ripple', ripple, null),
        ('slide', slide, null),
      ]) {
        final best = List.filled(_frames, double.infinity);
        for (var run = 0; run <= _runs; run++) {
          await open();
          for (var i = 0; i < _frames; i++) {
            final sw = Stopwatch()..start();
            if (move != null) await finger!.moveTo(move(i));
            await tester.pump(_frame);
            if (run > 0) {
              best[i] = math.min(best[i], sw.elapsedMicroseconds / 1000);
            }
          }
          await close();
        }
        worst[name] = best;
        debugPrint(
          '$name: ${best.map((b) => b.toStringAsFixed(1)).join(' ')} ms',
        );
      }
      for (final (name, best) in worst.entries.map((e) => (e.key, e.value))) {
        if (name == 'slide') continue;
        final paged = name == 'ripple' ? 2 : 0;
        expect(best.skip(paged).reduce(math.max), lessThan(8), reason: name);
        for (var i = 0; i < paged; i++) {
          expect(
            best[i],
            lessThan(worst['slide']![i] + 2),
            reason: '$name frame $i',
          );
        }
      }
    },
    skip: Platform.environment['CI'] == null,
  );
}
