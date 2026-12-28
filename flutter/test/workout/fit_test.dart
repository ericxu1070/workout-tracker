import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart' show FilterChip;

import '../stretch_ui/sweep.dart' show eachFit;
import 'flow_test.dart' show mixed;
import 'harness.dart';

const scales = [1.0, 1.15, 1.3, 1.5, 1.8, 2.0];

final check = RegExp(r'^(Log|Clear) .* (set \d+|top set)$');

/// Lays the flow over [host] out at every width from 320 to 440 dp at each
/// text scale and density, and fails on any overflow, any text cut short by
/// its line limit, any word broken inside itself, any text past the screen's
/// edges, or any set's check under 44 dp or past the edge.
/// Text in a row that scrolls sideways may run past the edges.
Future<void> sweep(WidgetTester tester, Host host, {int checks = 0}) async {
  await eachFit(
    tester,
    (scale) => flow(host, width: double.infinity, scale: scale),
    (at, width) {
      for (final e in find.byType(RichText).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        final text = p.text.toPlainText();
        final why = '"$text" at $at';
        expect(p.didExceedMaxLines, isFalse, reason: 'cut: $why');
        expect(
          p.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(p.size.width + 0.01),
          reason: 'word broken: $why',
        );
        final row = Scrollable.maybeOf(e, axis: Axis.horizontal);
        if (row != null) continue;
        final box = MatrixUtils.transformRect(
          p.getTransformTo(null),
          Offset.zero & p.size,
        );
        expect(box.left, greaterThanOrEqualTo(-0.5), reason: 'left: $why');
        expect(
          box.right,
          lessThanOrEqualTo(width + 0.5),
          reason: 'right: $why',
        );
      }
      var seen = 0;
      for (final e
          in find.bySemanticsLabel(check, skipOffstage: false).evaluate()) {
        final box = e.renderObject! as RenderBox;
        final r = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        final why = '${box.size} at $at';
        expect(r.width, greaterThanOrEqualTo(44 - 0.01), reason: why);
        expect(r.height, greaterThanOrEqualTo(44 - 0.01), reason: why);
        expect(r.right, lessThanOrEqualTo(width + 0.5), reason: why);
        seen++;
      }
      expect(seen, checks, reason: 'checks at $at');
    },
    sizes: scales,
    resized: EnginePhase.sendSemanticsUpdate,
  );
  await close(tester);
}

void main() {
  testWidgets('the lifting screen fits every width and text size', (
    tester,
  ) async {
    await sweep(tester, gzclp());
  });

  testWidgets('a GZCLP workout in progress fits, every check whole', (
    tester,
  ) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final squat = h.state.sessionExercises().first;
    h.seed(Commands.logSet(h.state, squat, 1, 3, 190, h.clock, h.restTargets));
    h.prefs
      ..restEndMillis = (h.clock.epochSecond + 100) * 1000
      ..restTotalSec = 180
      ..restLabel = 'Rest after Squat set 1';
    await sweep(tester, h, checks: 11);
  });

  testWidgets('a workout with its warm-ups folded fits', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    await tapLabel(tester, 'Done Squat warm-ups');
    expect(find.bySemanticsLabel('Undo Squat warm-ups'), findsOneWidget);
    await sweep(tester, h, checks: 11);
  });

  testWidgets('a missed set with its lower weight offered fits', (
    tester,
  ) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final squat = h.state.sessionExercises().first;
    h.seed(Commands.logSet(h.state, squat, 1, 1, 190, h.clock, h.restTargets));
    await open(tester, h);
    expect(find.text('Go lighter from here?'), findsOneWidget);
    await sweep(tester, h, checks: 11);
  });

  testWidgets('the Swap sheet fits', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    await tapText(tester, 'Swap');
    await tester.pumpAndSettle();
    expect(find.byType(FilterChip), findsWidgets);
    await sweep(tester, h, checks: 11);
  });

  testWidgets('a T1 of 10 sets fits, its 10+ whole', (tester) async {
    final h = gzclp();
    h.seed([
      ProgressionEvent(
        exercise: 'squat',
        tier: 't1',
        kindId: ChangeKind.stageChange.id,
        fromWeight: 190,
        toWeight: 190,
        fromStage: Schemes.t1[1].label,
        toStage: Schemes.t1[2].label,
      ),
    ]);
    h.seed(Commands.start(h.state, h.clock));
    final sets = h.state.sessionExercises().map((ex) => ex.scheme.sets);
    expect(sets.first, 10);
    await sweep(tester, h, checks: sets.reduce((a, b) => a + b));
  });

  for (final shown in [false, true]) {
    testWidgets('a split of a one-sided set, a hold and a one-sided hold fits, '
        'every check whole, RPE ${shown ? 'shown' : 'hidden'}', (tester) async {
      final h = mixed();
      h.seed(Commands.start(h.state, h.clock));
      final count = h.state.sessionExercises().fold(
        0,
        (n, ex) => n + ex.scheme.sets,
      );
      if (shown) {
        await open(tester, h, width: 320, height: 2400);
        for (final ex in h.state.sessionExercises()) {
          await tapLabel(tester, 'Add RPE for ${ex.name}');
        }
        expect(find.bySemanticsLabel(RegExp('^Hide RPE')), findsNWidgets(4));
      }
      await sweep(tester, h, checks: count);
    });
  }

  for (final done in [1, 2]) {
    testWidgets('a split under way fits at its '
        '${done == 1 ? 'one-sided set' : 'hold'}', (tester) async {
      final h = mixed();
      h.seed(Commands.start(h.state, h.clock));
      final exercises = h.state.sessionExercises();
      for (final ex in exercises.take(done)) {
        for (var i = 1; i <= ex.scheme.sets; i++) {
          h.seed(
            Commands.logSet(
              h.state,
              ex,
              i,
              ex.scheme.reps,
              ex.weight ?? 0,
              h.clock,
              h.restTargets,
            ),
          );
        }
      }
      await open(tester, h);
      await sweep(
        tester,
        h,
        checks: exercises.fold(0, (n, ex) => n + ex.scheme.sets),
      );
    });
  }

  testWidgets('top sets with one-sided and held lines fit', (tester) async {
    final h = gzclp();
    h.seed(Commands.startTop(h.state, h.clock));
    for (final id in ['plank', 'side_plank', 'pistol_squat']) {
      final ex = Commands.lastTop(h.state, id);
      expect(ex, isNull);
    }
    final day = h.state.sessionExercises();
    h.seed(
      Commands.logSet(
        h.state,
        day.first,
        1,
        3,
        190,
        h.clock,
        h.restTargets,
        sets: 5,
      ),
    );
    await sweep(tester, h, checks: day.length);
  });
}
