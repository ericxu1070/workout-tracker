import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/water/vessel.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'recorder.dart';

Future<Recorder> open(
  WidgetTester tester, {
  Day? day,
  int cupMl = 250,
  bool reduced = false,
  ValueChanged<int>? onCupSize,
}) async {
  surface(tester, 360, 1100);
  final log = Recorder(() => now, waterSeed);
  Widget screen = Live(
    log,
    (state) => WaterScreen(
      state: state,
      day: day ?? today,
      today: today,
      now: () => now,
      apply: log.apply,
      goalMl: 2600,
      cupMl: cupMl,
      onCupSize: onCupSize,
    ),
  );
  if (reduced) {
    screen = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: Live(
          log,
          (state) => WaterScreen(
            state: state,
            day: day ?? today,
            today: today,
            now: () => now,
            apply: log.apply,
            goalMl: 2600,
            cupMl: cupMl,
          ),
        ),
      ),
    );
  }
  await tester.pumpWidget(app(screen));
  await tester.pump();
  return log;
}

/// What Kotlin's `WaterLog.logWater` writes for [ml] on [day] over the seed.
List<String> logged(int ml, [Day? day]) => asLines(
  WaterLog.logWater(
    Recorder(() => now, waterSeed).state,
    ml,
    Stamp(day ?? today, now.secondOfDay, now.offset),
  ),
  now,
);

Future<void> wait410(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 410)),
);

WaterCupState cup(WidgetTester tester) =>
    tester.state<WaterCupState>(find.byType(WaterCup));

List<Corner> outline(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.painter)
    .whereType<CupPainter>()
    .single
    .points;

/// The middle of the size slider's thumb at [ml].
Offset thumb(WidgetTester tester, int ml) {
  final r = tester.getRect(find.byType(StepSlider));
  final inset = Sizes.sliderKnob / 2;
  return Offset(
    r.left + inset + (r.width - inset * 2) * (ml - 100) / 900,
    r.center.dy,
  );
}

void main() {
  test('water.cup: from the tumbler to the tall glass the right wall runs '
      'straight from the rim to the base, with no kink', () {
    for (var ml = 325; ml <= 550; ml += 5) {
      final wall = interpolatePoints(ml).sublist(1, 6);
      final (a, b) = (wall.first, wall.last);
      for (final p in wall) {
        final onLine = a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y);
        expect(
          (p.x - onLine).abs() * cupSide,
          lessThan(0.25),
          reason: '$ml ml',
        );
      }
    }
  });

  test('every vessel between the keyframes keeps 10 corners', () {
    for (var ml = 0; ml <= 1100; ml += 5) {
      expect(interpolatePoints(ml), hasLength(10), reason: '$ml ml');
    }
    for (final (i, size) in keyframeSizes.indexed) {
      expect(interpolatePoints(size), keyframes[i]);
    }
  });

  test('water.cup: the glasses and the bottle are even on both sides', () {
    for (var ml = 100; ml <= 775; ml += 5) {
      final p = interpolatePoints(ml);
      for (final (l, r) in [(0, 1), (9, 2), (8, 3), (7, 4), (6, 5)]) {
        expect(p[l].x + p[r].x, closeTo(1, 1e-9), reason: '$ml ml');
        expect(p[l].y, closeTo(p[r].y, 1e-9), reason: '$ml ml');
        expect(p[l].cut, closeTo(p[r].cut, 1e-9), reason: '$ml ml');
      }
    }
  });

  test('water.cup: at no size does an edge cross another or leave the '
      'square', () {
    double turn(Corner a, Corner b, Corner c) =>
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
    for (var ml = 100; ml <= 1000; ml++) {
      for (final p in [interpolatePoints(ml), ...handleAt(ml)]) {
        for (final c in p) {
          expect(c.x, inInclusiveRange(0.01, 0.99), reason: '$ml ml');
          expect(c.y, inInclusiveRange(0.01, 0.99), reason: '$ml ml');
        }
        for (var i = 0; i < p.length; i++) {
          for (var j = i + 1; j < p.length; j++) {
            final (a, b) = (p[i], p[(i + 1) % p.length]);
            final (c, d) = (p[j], p[(j + 1) % p.length]);
            expect(
              turn(a, b, c) * turn(a, b, d) < 0 &&
                  turn(c, d, a) * turn(c, d, b) < 0,
              isFalse,
              reason: '$ml ml, edges $i and $j',
            );
          }
        }
      }
    }
  });

  test('water.cup: the cup and the jug have an open handle outside the body, '
      'the others none', () {
    for (final ml in [100, 1000]) {
      final [outer, inner] = [for (final e in handleAt(ml)) roundedPath(e)];
      final body = roundedPath(interpolatePoints(ml));
      final wall = interpolatePoints(ml)[3];
      final hole = Offset(wall.x + (ml == 100 ? 0.06 : 0.1), wall.y) * cupSide;
      expect(outer.contains(hole), isTrue, reason: '$ml ml');
      expect(inner.contains(hole), isTrue, reason: '$ml ml');
      expect(body.contains(hole), isFalse, reason: '$ml ml');
    }
    for (final ml in [325, 550, 775]) {
      expect(handleAt(ml), isEmpty, reason: '$ml ml');
    }
  });

  test('vessel names follow the size', () {
    expect([100, 175, 200, 425, 450, 650, 700, 875, 900].map(vesselName), [
      'Espresso cup',
      'Espresso cup',
      'Tumbler',
      'Tumbler',
      'Tall glass',
      'Tall glass',
      'Bottle',
      'Bottle',
      'Jug',
    ]);
  });

  testWidgets('water.screen: Log CUP ml writes the line Kotlin writes, once', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.tap(find.text('Log 250 ml'));
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    expect(log.lines(), logged(250));
    await wait410(tester);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    expect(log.calls, hasLength(2));
    expect((log.calls[1].single as WaterLogged).id, 'wt${now.epochSecond}_1');
  });

  testWidgets('water.screen: a past day logs on that day', (tester) async {
    final day = today.minusDays(1);
    final log = await open(tester, day: day);
    expect(find.text('Yesterday'), findsOneWidget);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    expect(log.lines(), logged(250, day));
    expect(find.textContaining('pace'), findsNothing);
  });

  testWidgets('water.cup-tap: a tap on the cup logs one full cup, once', (
    tester,
  ) async {
    final log = await open(tester, cupMl: 500);
    await tester.tap(find.byType(WaterCup));
    await tester.tap(find.byType(WaterCup));
    await tester.pump();
    expect(log.lines(), logged(500));
    expect(
      tester.getSemantics(find.byType(WaterCup)),
      matchesSemantics(
        label: 'Log one cup',
        isButton: true,
        hasTapAction: true,
        customActions: [const CustomSemanticsAction(label: 'Log 500 ml')],
      ),
    );
  });

  testWidgets(
    'water.cup-pour: the fill follows the finger and logs its share',
    (tester) async {
      final log = await open(tester, cupMl: 400);
      final box = tester.getRect(find.byType(WaterCup));
      final g = await tester.startGesture(
        box.bottomCenter - const Offset(0, 4),
      );
      await g.moveBy(const Offset(0, -20));
      await tester.pump();
      for (final f in [0.25, 0.5, 0.7]) {
        await g.moveTo(
          Offset(box.center.dx, box.bottom - 2 - f * (box.height - 4)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(cup(tester).shown, closeTo(f, 0.001));
        expect(find.text('+ ${(f * 400).round()} ml'), findsOneWidget);
      }
      expect(cup(tester).phase, isNot(0));
      await g.up();
      await tester.pump();
      expect(log.lines(), logged(280));
      expect(cup(tester).shown, closeTo(0.7, 0.001));
      expect(find.text('Tumbler'), findsOneWidget);
    },
  );

  testWidgets('water.cup-pour: under 10% logs nothing and drains away', (
    tester,
  ) async {
    final log = await open(tester);
    final box = tester.getRect(find.byType(WaterCup));
    final g = await tester.startGesture(box.bottomCenter - const Offset(0, 2));
    await g.moveBy(const Offset(0, -12));
    await g.moveTo(
      Offset(box.center.dx, box.bottom - 2 - 0.08 * (box.height - 4)),
    );
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(log.calls, isEmpty);
    final from = cup(tester).shown;
    expect(from, allOf(greaterThan(0.05), lessThan(0.1)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(cup(tester).shown, allOf(greaterThan(0), lessThan(from)));
    await tester.pump(const Duration(milliseconds: 260));
    expect(cup(tester).shown, 0);
    expect(cup(tester).phase, 0);
  });

  testWidgets('reduced motion stops the wave and the drain', (tester) async {
    await open(tester, reduced: true);
    final box = tester.getRect(find.byType(WaterCup));
    final g = await tester.startGesture(box.bottomCenter - const Offset(0, 2));
    await g.moveBy(const Offset(0, -60));
    await tester.pump(const Duration(milliseconds: 500));
    expect(cup(tester).shown, greaterThan(0));
    expect(cup(tester).phase, 0);
    await g.moveBy(const Offset(0, 50));
    await g.up();
    await tester.pump();
    expect(cup(tester).shown, 0);
  });

  testWidgets('water.log: Undo N ml clears the newest entry', (tester) async {
    final log = await open(tester);
    expect(find.text('Log (3)'), findsOneWidget);
    expect(find.text('1:05 PM'), findsOneWidget);
    await tester.tap(find.text('Undo 330 ml'));
    await tester.pump();
    expect(log.lines(), asLines(WaterLog.clearWater('wt4'), now));
    expect(find.text('Log (2)'), findsOneWidget);
    expect(find.text('Undo 500 ml'), findsOneWidget);
  });

  testWidgets('water.log: no entries, no group', (tester) async {
    surface(tester, 360, 1100);
    final log = Recorder(() => now);
    await tester.pumpWidget(
      app(
        WaterScreen(
          state: log.state,
          day: today,
          today: today,
          now: () => now,
          apply: log.apply,
        ),
      ),
    );
    expect(find.textContaining('Log ('), findsNothing);
    expect(find.text('0 / 2,500 ml'), findsOneWidget);
  });

  testWidgets('water.cup-slider: the size steps by 50 ml and is kept', (
    tester,
  ) async {
    final chosen = <int>[];
    await open(tester, onCupSize: chosen.add);
    final slider = find.byType(StepSlider);
    final rect = tester.getRect(slider);
    await tester.tapAt(rect.centerRight - const Offset(10, 0));
    await tester.pump();
    expect(chosen.last, 1000);
    expect(find.text('Jug'), findsOneWidget);
    expect(find.text('Log 1,000 ml'), findsOneWidget);
    await tester.tapAt(rect.centerLeft + const Offset(10, 0));
    await tester.pump();
    expect(chosen.last, 100);
    expect(find.text('Espresso cup'), findsOneWidget);
  });

  testWidgets('water.cup-shape: at every size the outline blends under the '
      'finger, then rests on the named vessel with the amount unchanged', (
    tester,
  ) async {
    final chosen = <int>[];
    await open(tester, onCupSize: chosen.add);
    for (var ml = 100; ml <= 1000; ml += 50) {
      await tester.tapAt(thumb(tester, ml > 500 ? 100 : 1000));
      await tester.pumpAndSettle();
      final g = await tester.startGesture(thumb(tester, ml));
      await tester.pumpAndSettle();
      expect(chosen.last, ml);
      final held = outline(tester);
      expect(held, interpolatePoints(ml), reason: '$ml ml held');
      final sent = chosen.length;
      await g.up();
      await tester.pump();
      expect(outline(tester), held, reason: '$ml ml lifted');
      await tester.pumpAndSettle();
      final vessel = keyframes[keyframeSizes.indexOf(vesselSize(ml))];
      expect(outline(tester), vessel, reason: '$ml ml at rest');
      expect(chosen, hasLength(sent));
      expect(
        find.text('Log ${WaterLog.formatVolume(ml)}'),
        findsOneWidget,
        reason: '$ml ml',
      );
    }
  });

  testWidgets('water.cup-shape: a log and a pour while the outline settles '
      'write the chosen size', (tester) async {
    final log = await open(tester);
    await tester.tapAt(thumb(tester, 450));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(outline(tester), isNot(keyframes[2]));
    await tester.tap(find.text('Log 450 ml'));
    expect(log.lines(), logged(450));
    await tester.pumpAndSettle();

    await tester.tapAt(thumb(tester, 700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final box = tester.getRect(find.byType(WaterCup));
    final g = await tester.startGesture(box.bottomCenter - const Offset(0, 4));
    await g.moveTo(box.center + const Offset(0, 30));
    await g.moveTo(box.center);
    await tester.pump(const Duration(seconds: 1));
    expect(outline(tester), keyframes[3]);
    final now = tester.getRect(find.byType(WaterCup));
    await g.moveTo(now.center);
    await tester.pump();
    expect(cup(tester).shown, closeTo(0.5, 1e-9));
    await g.up();
    expect(log.calls, hasLength(2));
    expect((log.calls.last.single as WaterLogged).ml, 350);
    await tester.pumpAndSettle();
  });

  testWidgets('water.cup-shape: grabbed again while it settles, the outline '
      'goes on from where it is', (tester) async {
    await open(tester);
    await tester.tapAt(thumb(tester, 1000));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final before = outline(tester);
    expect(before, isNot(keyframes.last));
    final g = await tester.startGesture(thumb(tester, 600));
    await tester.pump();
    expect(outline(tester), before);
    await tester.pumpAndSettle();
    expect(outline(tester), interpolatePoints(600));
    await g.up();
    await tester.pumpAndSettle();
    expect(outline(tester), keyframes[2]);
  });

  testWidgets('water.cup-shape: with Remove animations it is on the shape at '
      'once', (tester) async {
    await open(tester, reduced: true);
    final g = await tester.startGesture(thumb(tester, 700));
    await tester.pump();
    expect(outline(tester), keyframes[3]);
    await g.up();
    await tester.pump();
    expect(outline(tester), keyframes[3]);
    expect(find.text('Log 700 ml'), findsOneWidget);
  });

  testWidgets('water.cup-shape: a finger that lifts after the page is gone '
      'changes nothing', (tester) async {
    for (final lift in [
      (TestGesture g) => g.up(),
      (TestGesture g) => g.cancel(),
    ]) {
      await open(tester);
      final g = await tester.startGesture(thumb(tester, 700));
      await tester.pump();
      await tester.pumpWidget(app(const SizedBox()));
      expect(find.byType(WaterScreen), findsNothing);
      await lift(g);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('water.ring: percent, amount and pace read as one sentence', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('41%'), findsOneWidget);
    expect(find.text('1,080 / 2,600 ml'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Water today, 1,080 of 2,600 ml, 41 percent, 427 ml behind pace',
      ),
      findsOneWidget,
    );
    expect(paceText(100, 2000, 0), 'On pace');
    expect(paceText(2000, 2000, 900), isNull);
    expect(paceText(100, 2000, null), isNull);
    expect(ringAmount(3050, 3000), '3,050 / 3,000 ml');
  });

  testWidgets('a write the log dropped changes nothing', (tester) async {
    final log = await open(tester);
    log.dropping = true;
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    expect(log.calls, isEmpty);
    expect(find.text('Log (3)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
