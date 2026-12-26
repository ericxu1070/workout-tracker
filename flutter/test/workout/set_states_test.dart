import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/step_pill.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/session.dart';

import 'harness.dart';

/// How the check labeled [label] is drawn, its color left out: its ring's
/// width, whether it has a check, and whether it sits on a disc.
(double ring, bool check, bool disc) shape(WidgetTester t, String label) {
  final f = find.byWidgetPredicate((w) => w is DoneCheck && w.label == label);
  final press = t.widget<Pressable>(
    find.descendant(of: f, matching: find.byType(Pressable)),
  );
  return (
    press.border == null ? 0 : press.borderWidth,
    find
        .descendant(of: f, matching: find.byType(GlyphIcon))
        .evaluate()
        .isNotEmpty,
    press.fill.a > 0,
  );
}

void main() {
  testWidgets('a set done, short, current and not logged each has its own '
      'shape, and only the current one takes the accent', (t) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    for (final (i, reps) in [(1, ex.scheme.reps), (2, 1)]) {
      h.seed(
        Commands.logSet(h.state, ex, i, reps, 190, h.clock, h.restTargets),
      );
    }
    await open(t, h);
    expect(shape(t, 'Clear ${ex.name} set 1'), (0, true, false));
    expect(shape(t, 'Clear ${ex.name} set 2'), (0, true, true));
    expect(shape(t, 'Log ${ex.name} set 3'), (Sizes.focusRing, true, false));
    expect(shape(t, 'Log ${ex.name} set 4'), (Sizes.hairline, false, false));
    final accent = Palettes.of(true, Tint.iris).accent;
    final lit = [
      for (final e in find.byType(DoneCheck).evaluate())
        for (final w in t.widgetList<Pressable>(
          find.descendant(
            of: find.byWidget(e.widget),
            matching: find.byType(Pressable),
          ),
        ))
          if (w.border == accent || w.fill == accent) w.label,
    ];
    expect(lit, ['Log ${ex.name} set 3']);
    await close(t);
  });

  testWidgets('one check folds the warm-ups to a line, one Undo brings them '
      'back, neither writes to the log, and the highlight stays on its row', (
    t,
  ) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(t, h);
    final ex = h.state.sessionExercises().first;
    final set = find.byType(SetRow).first;
    final block = find.byType(Warmups);
    expect(block, findsOneWidget);
    expect(
      find.descendant(of: block, matching: find.byType(DoneCheck)),
      findsOneWidget,
    );
    void highlighted() {
      final host = t.state<StepPillHostState>(find.byType(StepPillHost));
      final row = t.getTopLeft(find.byType(StepPill).first);
      final top = t.getTopLeft(find.byType(StepPillHost));
      expect(host.rect.top, moreOrLessEquals(row.dy - top.dy, epsilon: 0.5));
    }

    await t.pump(const Duration(seconds: 1));
    final open3 = t.getSize(block).height;
    final before = t.getTopLeft(set).dy;
    highlighted();
    await t.tap(find.bySemanticsLabel('Done ${ex.name} warm-ups'));
    await t.pump();
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.getSize(block).height, 44);
    expect(t.getTopLeft(set).dy, before - open3 + 44);
    highlighted();
    expect(find.bySemanticsLabel('Undo ${ex.name} warm-ups'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Undo ${ex.name} warm-ups'));
    await t.pump();
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.getSize(block).height, open3);
    highlighted();
    expect(h.batches, isEmpty);
    await close(t);
  });

  testWidgets('logging a set leaves the warm-ups as they are', (t) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(t, h);
    final ex = h.state.sessionExercises().first;
    final tall = t.getSize(find.byType(Warmups)).height;
    await tapWrite(t, 'Log ${ex.name} set 1');
    expect(h.batches, isNotEmpty);
    expect(t.getSize(find.byType(Warmups)).height, tall);
    await close(t);
  });

  testWidgets('checked warm-ups stay checked when the workout is closed and '
      'opened again, and the next workout starts with none checked', (t) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    final done = find.bySemanticsLabel('Undo ${ex.name} warm-ups');
    await open(t, h);
    await tapLabel(t, 'Done ${ex.name} warm-ups');
    await close(t);
    await open(t, h);
    expect(done, findsOneWidget);
    expect(h.batches, isEmpty);
    await tapLabel(t, 'Undo ${ex.name} warm-ups');
    await close(t);
    await open(t, h);
    expect(done, findsNothing);
    await tapLabel(t, 'Done ${ex.name} warm-ups');
    await close(t);
    for (final discard in [true, false]) {
      if (!discard) {
        h.seed(Commands.logSet(h.state, ex, 1, 3, 190, h.clock, h.restTargets));
      }
      h.seed(Commands.end(h.state, h.clock, null));
      h.wait(60);
      h.seed(Commands.start(h.state, h.clock));
      await open(t, h);
      expect(find.bySemanticsLabel(RegExp('^Undo .* warm-ups')), findsNothing);
      await close(t);
    }
  });
}
