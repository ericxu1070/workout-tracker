import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/format.dart';
import 'package:repsilon/ui/muscle_map.dart';
import 'package:repsilon/ui/theme.dart';

import '../history/fixtures.dart';
import 'exercises_test.dart' show exercisesOf, liftOf, show, tapSegment;

Finder mapOf(String label) =>
    find.byWidgetPredicate((w) => w is MuscleMap && w.label.startsWith(label));

Finder on(Finder map, String text) =>
    find.descendant(of: map, matching: find.text(text));

Rect calloutOf(WidgetTester tester, Finder map, String name) => tester.getRect(
  find.ancestor(of: on(map, name), matching: find.byType(PhysicalShape)).first,
);

/// A point on screen inside [m] on the map [map] finds, from the front view
/// unless [rear].
Offset spot(WidgetTester tester, Finder map, Muscle m, {bool rear = false}) {
  final box = tester.renderObject<RenderBox>(
    find.descendant(of: map, matching: find.byType(CustomPaint)).first,
  );
  final i = rear ? 1 : 0;
  final v = bodyViews[rear ? 'mb' : 'mf']!;
  final f = fitView(v, i, box.size);
  for (final (part, path) in v.parts) {
    if (part != m) continue;
    final b = path.getBounds();
    for (var y = b.top; y < b.bottom; y += 4) {
      for (var x = b.left; x < b.right; x += 4) {
        final p = Offset(x, y);
        if (muscleAt(v, p, 0) == m) {
          return box.localToGlobal(f.at + (p - v.box.topLeft) * f.s);
        }
      }
    }
  }
  throw StateError('$m not drawn');
}

String sets(num n) => n == 0 ? 'No sets' : halfSets(n.toDouble());

String worked(Map<Muscle, MuscleWork> work) {
  final order = Muscle.values.toList()
    ..sort((a, b) {
      final d = (work[b]?.load ?? 0).compareTo(work[a]?.load ?? 0);
      return d != 0
          ? d
          : work.keys
                .toList()
                .indexOf(a)
                .compareTo(work.keys.toList().indexOf(b));
    });
  final said = [
    for (final m in order)
      if ((work[m]?.load ?? 0) > 0) '${m.label} ${sets(work[m]!.load)}',
  ].join(', ');
  return 'Muscles worked: ${said.isEmpty ? 'none' : said}';
}

void main() {
  testWidgets('exercises.muscle-map: Day, Week and Month, starting on Week, '
      'each read and keyed from its own sets', (tester) async {
    final r = recorder();
    await show(tester, exercisesOf(r, mapOpen: true));
    for (final (span, label) in [
      (MuscleSpan.week, 'Week'),
      (MuscleSpan.day, 'Day'),
      (MuscleSpan.month, 'Month'),
    ]) {
      if (span != MuscleSpan.week) await tapSegment(tester, label);
      final w = muscleWindow(now.date, span);
      final work = r.state.muscleWork(w.$1, w.$2);
      final days = baselineDays(span, w);
      expect(mapOf('Muscles worked'), findsOneWidget);
      expect(
        tester.widget<MuscleMap>(mapOf('Muscles worked')).label,
        worked(work),
        reason: label,
      );
      final full = Muscles.full(work, days).round();
      expect(
        find.text(work.isEmpty ? 'No sets' : '0 to ${sets(full)}'),
        findsOneWidget,
        reason: label,
      );
    }
    final weeks = {
      for (final s in MuscleSpan.values)
        s: () {
          final w = muscleWindow(now.date, s);
          return worked(r.state.muscleWork(w.$1, w.$2));
        }(),
    };
    expect(weeks.values.toSet(), hasLength(3));
    expect(tester.getSize(mapOf('Muscles worked')).height, Sizes.spanMap);
  });

  testWidgets('exercises.muscle-map: the span holds through a search', (
    tester,
  ) async {
    await show(tester, exercisesOf(recorder(), mapOpen: true));
    final week = tester.widget<MuscleMap>(mapOf('Muscles worked')).label;
    await tapSegment(tester, 'Day');
    final picked = tester.widget<MuscleMap>(mapOf('Muscles worked')).label;
    expect(picked, isNot(week));
    await tester.enterText(find.byType(EditableText), 'press');
    await tester.pumpAndSettle();
    expect(mapOf('Muscles worked'), findsNothing);
    await tester.enterText(find.byType(EditableText), '');
    await tester.pumpAndSettle();
    expect(tester.widget<MuscleMap>(mapOf('Muscles worked')).label, picked);
  });

  testWidgets('exercises.muscle-map: with no sets the key says only that', (
    tester,
  ) async {
    await show(tester, exercisesOf(empty(), mapOpen: true));
    expect(find.text('No sets'), findsOneWidget);
    expect(find.textContaining('0 to'), findsNothing);
    expect(
      tester.widget<MuscleMap>(mapOf('Muscles worked')).label,
      'Muscles worked: none',
    );
    final key = find.ancestor(
      of: find.text('No sets'),
      matching: find.byType(MuscleKey),
    );
    expect(
      find.descendant(of: key, matching: find.byType(ClipRRect)),
      findsNothing,
    );
  });

  testWidgets('exercises.muscle-map: switching the span fades the new map '
      'in over 200 ms and the old one out over 130 ms, both blurred', (
    tester,
  ) async {
    await show(tester, exercisesOf(recorder(), mapOpen: true));
    await tester.tapAt(tester.getCenter(find.text('Day').first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    final swap = find.descendant(
      of: find.byType(BlurSwap),
      matching: find.byType(ImageFiltered),
    );
    expect(swap, findsNWidgets(2));
    final halfway = tester.widgetList<ImageFiltered>(swap).toList();
    expect(halfway.every((f) => f.enabled), isTrue);
    final fades = tester
        .widgetList<Opacity>(
          find.descendant(of: swap, matching: find.byType(Opacity)),
        )
        .map((o) => o.opacity)
        .toList();
    expect(fades.first, closeTo(1 - Motion.standard.transform(0.5), 0.02));
    expect(fades.last, closeTo(Motion.standard.transform(65 / 200), 0.02));
    await tester.pump(const Duration(milliseconds: 70));
    expect(swap, findsOneWidget);
    expect(tester.widget<ImageFiltered>(swap).enabled, isTrue);
    await tester.pump(const Duration(milliseconds: 70));
    expect(tester.widget<ImageFiltered>(swap).enabled, isFalse);
  });

  testWidgets('exercises.muscle-tap: a tapped muscle outlines and its name '
      'and sets show beside it; a tap elsewhere hides them', (tester) async {
    final r = recorder();
    await show(tester, exercisesOf(r, mapOpen: true));
    final map = mapOf('Muscles worked');
    final w = muscleWindow(now.date, MuscleSpan.week);
    final quads = r.state.muscleWork(w.$1, w.$2)[Muscle.quads]!.load;
    final at = spot(tester, map, Muscle.quads);
    await tester.tapAt(at);
    await tester.pump();
    expect(on(map, 'Quads'), findsOneWidget);
    expect(on(map, sets(quads)), findsOneWidget);
    final callout = calloutOf(tester, map, 'Quads');
    expect(callout.left, greaterThan(at.dx));
    expect(callout.center.dy, closeTo(at.dy, 1));
    await tester.tapAt(tester.getTopLeft(map) + const Offset(2, 2));
    await tester.pump();
    expect(on(map, 'Quads'), findsNothing);
  });

  testWidgets('exercises.muscle-tap: near the right edge the callout goes '
      'left of the muscle, and a near miss still picks it', (tester) async {
    await show(tester, exercisesOf(recorder(), mapOpen: true));
    final map = mapOf('Muscles worked');
    final mapRight = tester.getTopRight(map).dx;
    final v = bodyViews['mb']!;
    final box = tester.renderObject<RenderBox>(
      find.descendant(of: map, matching: find.byType(CustomPaint)).first,
    );
    final f = fitView(v, 1, box.size);
    final (m, path) = v.parts
        .where((p) => p.$1 != null)
        .reduce(
          (a, b) => a.$2.getBounds().right > b.$2.getBounds().right ? a : b,
        );
    final b = path.getBounds();
    final edge = Offset(b.right, b.center.dy);
    var inside = edge;
    while (muscleAt(v, inside, 0) != m) {
      inside -= const Offset(1, 0);
    }
    final miss = inside + Offset(Sizes.hitSlop / 2 / f.s, 0);
    expect(muscleAt(v, miss, 0), isNull);
    final at = box.localToGlobal(f.at + (miss - v.box.topLeft) * f.s);
    await tester.tapAt(at);
    await tester.pump();
    final callout = calloutOf(tester, map, m!.label);
    expect(callout.right, lessThan(at.dx));
    expect(callout.right, lessThanOrEqualTo(mapRight));
    expect(callout.left, greaterThanOrEqualTo(tester.getTopLeft(map).dx));
  });

  testWidgets('lift.muscles: what Squat trains and helps, its key, and what '
      'a tapped muscle says', (tester) async {
    await show(tester, liftOf(recorder(), 'squat'));
    expect(find.text('Muscles worked'), findsOneWidget);
    final map = mapOf('Muscles worked');
    final widget = tester.widget<MuscleMap>(map);
    expect(
      widget.label,
      'Muscles worked: Quads Trains, Glutes Trains, Adductors Helps, '
      'Lower back Helps',
    );
    expect(widget.outlined, {Muscle.adductors, Muscle.lowerBack});
    expect(widget.levels[Muscle.quads], 1);
    expect(tester.getSize(map).height, Sizes.liftMap);
    expect(find.text('Trains'), findsOneWidget);
    expect(find.text('Helps'), findsOneWidget);
    for (final (m, said, rear) in [
      (Muscle.quads, 'Trains', false),
      (Muscle.adductors, 'Helps', false),
      (Muscle.lowerBack, 'Helps', true),
      (Muscle.chest, 'Not worked', false),
    ]) {
      await tester.tapAt(spot(tester, map, m, rear: rear));
      await tester.pump();
      expect(on(map, m.label), findsOneWidget, reason: '$m');
      expect(
        find.descendant(
          of: find.ancestor(
            of: on(map, m.label),
            matching: find.byType(PhysicalShape),
          ),
          matching: find.text(said),
        ),
        findsOneWidget,
        reason: '$m',
      );
    }
  });

  testWidgets('exercises.muscle-tap and lift.muscles: every muscle\'s '
      'callout fits whole inside the map at 320 to 440 dp and every text '
      'size', (tester) async {
    addTearDown(tester.view.reset);
    for (final screen in [
      () => exercisesOf(recorder(), mapOpen: true),
      () => liftOf(recorder(), 'squat'),
    ]) {
      for (final width in [320.0, 360.0, 400.0, 440.0]) {
        for (final scale in [1.0, 1.4, 2.0]) {
          surface(tester, width, 3200);
          await tester.pumpWidget(app(screen(), width: width, scale: scale));
          await tester.pumpAndSettle();
          final map = mapOf('Muscles worked');
          final edges = tester.getRect(map);
          for (final m in Muscle.values) {
            final front = bodyViews['mf']!.parts.any((p) => p.$1 == m);
            await tester.tapAt(spot(tester, map, m, rear: !front));
            await tester.pump();
            final at = '$m at $width dp, ${scale}x';
            expect(on(map, m.label), findsOneWidget, reason: at);
            final callout = calloutOf(tester, map, m.label);
            expect(
              edges.inflate(0.5).contains(callout.topLeft),
              isTrue,
              reason: at,
            );
            expect(
              edges.inflate(0.5).contains(callout.bottomRight),
              isTrue,
              reason: at,
            );
            for (final e
                in find
                    .descendant(of: map, matching: find.byType(RichText))
                    .evaluate()) {
              final p = e.renderObject! as RenderParagraph;
              expect(p.didExceedMaxLines, isFalse, reason: at);
              expect(
                p.getMinIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(p.size.width + 0.01),
                reason: '"${p.text.toPlainText()}" $at',
              );
            }
          }
        }
      }
    }
  });
}
