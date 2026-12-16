import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/track_menu.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/theme.dart';

import '../app/shell_test.dart'
    show
        bubbleRect,
        haptics,
        platformCalls,
        releaseHaptic,
        tapHaptic,
        tickHaptic;
import 'vectors.dart';

const labels = ['Cardio', 'Stretch', 'Workout', 'Food', 'Weight'];
const subs = ['Quick set', 'Program', 'Top sets'];
const all = [...labels, ...subs];

/// The Track menu alone over a tab bar at 360 by 800 dp, its bubbles
/// recording what they open.
final class Rig {
  Rig(this.tester, this.calls);

  final WidgetTester tester;
  final List<String> calls;
  final open = ValueNotifier(false);
  final picked = <String>[];

  TrackOption option(String l, {List<TrackOption> more = const []}) =>
      TrackOption(l, Glyph.plus, (_) => picked.add(l), more: more);

  Future<void> pump({bool still = false, double slop = kTouchSlop}) =>
      tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF000000),
          builder: (context, _) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: still,
              gestureSettings: DeviceGestureSettings(touchSlop: slop),
            ),
            child: RepsilonTheme(
              palette: Palettes.darkBlue,
              child: TrackMenu(
                open: open,
                options: [
                  for (final l in labels)
                    option(
                      l,
                      more: l == 'Workout'
                          ? [for (final s in subs) option(s)]
                          : const [],
                    ),
                ],
                builder: (context, hold) => TabFrame(
                  tab: Tab.home,
                  onSelect: (_) {},
                  onTrack: () => open.value = !open.value,
                  hold: hold,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      );

  Offset get plus => tester.getCenter(find.bySemanticsLabel('Track').last);

  TrackMotion get motion =>
      (tester
                  .widget<CustomPaint>(
                    find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is TrackScrim,
                    ),
                  )
                  .painter!
              as TrackScrim)
          .motion;
}

Future<Rig> rig(WidgetTester tester, {bool still = false, double? slop}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(360, 800);
  addTearDown(tester.view.reset);
  final r = Rig(tester, platformCalls(tester));
  await r.pump(still: still, slop: slop ?? kTouchSlop);
  return r;
}

Future<void> rest(WidgetTester tester, [int ms = 600]) async {
  await tester.pump();
  await tester.pump(Duration(milliseconds: ms));
  await tester.pump();
}

/// Where each of the model's targets lies at 360 by 800 dp: the + button,
/// a spot far from every bubble, each bubble's rest center, the spot
/// 6 dp past its catching edge and the spot 10 dp from its center, past
/// a phone's 8 dp touch slop but within a tap's 18: down from Workout,
/// out to the side from the other four, and away from Workout for its
/// three.
final class Spots {
  Spots(this.plus, this.centers, this.radii);

  final Offset plus;
  final List<Offset> centers;
  final List<double> radii;
  static const off = Offset(24, 120);

  static const nudge = 10.0;
  static const phoneSlop = 8.0;

  double edge(int i) => radii[i] + 16;

  Offset out(int i) => switch (i) {
    2 => const Offset(0, 1),
    < 5 => Offset((centers[i].dx - plus.dx).sign, 0),
    _ => (centers[i] - centers[2]) / (centers[i] - centers[2]).distance,
  };

  Offset at(List<Object?> t) => switch (t) {
    ['plus'] => plus,
    ['off'] => off,
    ['on', final int i] => centers[i],
    ['near', final int i] => centers[i] + out(i) * (edge(i) + 6),
    ['nudged', final int i] => centers[i] + out(i) * nudge,
    _ => throw ArgumentError('$t'),
  };

  List<List<Object?>> get targets => [
    ['plus'],
    ['off'],
    for (var i = 0; i < all.length; i++) ...[
      ['on', i],
      ['near', i],
      ['nudged', i],
    ],
  ];
}

Future<Spots> spots(WidgetTester tester) async {
  final r = await rig(tester);
  await tester.tapAt(r.plus);
  await rest(tester);
  final arc = [for (final l in labels) bubbleRect(tester, l)];
  await tester.tapAt(arc[2].center);
  await rest(tester);
  final shown = [...arc, for (final l in subs) bubbleRect(tester, l)];
  final s = Spots(
    r.plus,
    [for (final b in shown) b.center],
    [for (final b in shown) b.width / 2],
  );
  await tester.pumpWidget(const SizedBox());
  return s;
}

double segment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / ab.distanceSquared)
      .clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

bool inside(Offset p, Offset a, Offset b, Offset c) {
  double side(Offset u, Offset v) =>
      (v.dx - u.dx) * (p.dy - u.dy) - (v.dy - u.dy) * (p.dx - u.dx);
  final s = [side(a, b), side(b, c), side(c, a)];
  return s.every((x) => x >= 0) || s.every((x) => x <= 0);
}

void main() {
  final cases = (leanVectors('menu')['cases']! as List).cast<Map>();

  testWidgets('the model\'s targets hold at 360 by 800 dp: each catches '
      'what the model says, sits apart from the others by more than a '
      'touch slop but its own nudge, and lies in Workout\'s corridor exactly '
      'when the model says', (tester) async {
    final s = await spots(tester);
    final hull = [
      for (var i = 2; i < all.length; i++)
        if (i == 2 || i >= 5) s.centers[i],
    ];
    bool corridor(Offset p) {
      for (var i = 0; i < hull.length; i++) {
        for (var j = i + 1; j < hull.length; j++) {
          if (segment(p, hull[i], hull[j]) <= Sizes.bubble / 2 + 40) {
            return true;
          }
          for (var k = j + 1; k < hull.length; k++) {
            if (inside(p, hull[i], hull[j], hull[k])) return true;
          }
        }
      }
      return false;
    }

    final ts = s.targets;
    int? bubble(List<Object?> t) => switch (t) {
      ['on', final int i] || ['nudged', final int i] => i,
      _ => null,
    };
    for (final t in ts) {
      final p = s.at(t);
      for (final u in ts) {
        if (u == t) continue;
        final d = (s.at(u) - p).distance;
        if (bubble(t) != null && bubble(t) == bubble(u)) {
          expect(d, closeTo(Spots.nudge, 1e-9), reason: '$t $u');
          expect(d, greaterThan(Spots.phoneSlop), reason: '$t $u');
          expect(d, lessThan(kTouchSlop), reason: '$t $u');
        } else {
          expect(d, greaterThan(kTouchSlop), reason: '$t $u');
        }
      }
      for (var j = 0; j < all.length; j++) {
        final d = (p - s.centers[j]).distance;
        if (t case ['on', final int i] when i == j) continue;
        if (t case ['nudged', final int i] when i == j) {
          expect(d, lessThan(s.radii[j]), reason: '$t');
          continue;
        }
        if (t case ['near', final int i] when i == j) {
          expect(d, closeTo(s.edge(j) + 6, 1e-9));
          continue;
        }
        expect(d, greaterThanOrEqualTo(s.edge(j) + 12), reason: '$t $j');
      }
      final inCorridor = switch (t) {
        ['on', final int i] ||
        ['near', final int i] ||
        ['nudged', final int i] => i == 2 || i >= 5,
        _ => false,
      };
      expect(corridor(p), inCorridor, reason: '$t');
    }
  });

  testWidgets('the + menu replays every Lean sequence: the haptics, the '
      'bubbles opened, whether it is open, and whether Workout\'s three show', (
    tester,
  ) async {
    final s = await spots(tester);
    for (final (n, c) in cases.indexed) {
      final r = await rig(
        tester,
        still: c['still'] as bool,
        slop: Spots.phoneSlop,
      );
      final events = (c['events'] as List).cast<List>();
      final open = (c['open'] as List).cast<bool>();
      final sub = (c['sub'] as List).cast<bool>();
      TestGesture? g;
      var finger = 1;
      for (final (k, e) in events.indexed) {
        switch (e) {
          case ['plus']:
            await tester.tapAt(s.plus);
            await rest(tester);
          case ['hold']:
            g = await tester.startGesture(s.plus, pointer: ++finger);
            await tester.pump(
              Motion.longPress + const Duration(milliseconds: 20),
            );
            await rest(tester);
          case ['down', final List t]:
            g = await tester.startGesture(s.at(t), pointer: ++finger);
            await tester.pump(const Duration(milliseconds: 16));
          case ['move', final List t]:
            await g!.moveTo(s.at(t));
            for (var f = 0; f < 3; f++) {
              await tester.pump(const Duration(milliseconds: 16));
            }
          case ['up']:
            await g!.up();
            g = null;
            await rest(tester);
          case ['liftAt', final List t]:
            await g!.updateWithCustomEvent(
              PointerUpEvent(pointer: finger, position: s.at(t)),
            );
            g = null;
            await rest(tester);
          case ['wait']:
            await tester.pump(const Duration(milliseconds: 200));
            await rest(tester, 1000);
        }
        final why = 'case $n, event $k: $e, ${events.take(k + 1).toList()}';
        expect(r.open.value, open[k], reason: why);
        if (open[k]) expect(r.motion.bloom > 0, sub[k], reason: why);
      }
      expect(haptics(r.calls), [
        for (final h in (c['haptics'] as List).cast<String>())
          switch (h) {
            'tap' => tapHaptic,
            'tick' => tickHaptic,
            'release' => releaseHaptic,
            _ => throw ArgumentError(h),
          },
      ], reason: 'case $n: $events');
      expect(r.picked, [
        for (final i in (c['picks'] as List).cast<int>()) all[i],
      ], reason: 'case $n: $events');
      await g?.up();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('F4: a press on a bubble that moves past the screen\'s touch '
      'slop but not 18 dp before the lift opens it with one release click', (
    tester,
  ) async {
    final r = await rig(tester, slop: Spots.phoneSlop);
    await tester.tapAt(r.plus);
    await rest(tester);
    final food = bubbleRect(tester, 'Food').center;
    final g = await tester.startGesture(food);
    await tester.pump(const Duration(milliseconds: 16));
    await g.moveTo(food + const Offset(10, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await g.up();
    await rest(tester);
    expect(r.picked, ['Food']);
    expect(haptics(r.calls).where((h) => h == tapHaptic).length, 1);
    expect(haptics(r.calls).where((h) => h == releaseHaptic).length, 1);
  });

  test('every case is replayed, at least once with a pick, a tick, a '
      'release, still '
      'and a nudge', () {
    expect(cases.where((c) => (c['picks'] as List).isNotEmpty), isNotEmpty);
    for (final h in ['tick', 'release']) {
      expect(
        cases.where((c) => (c['haptics'] as List).contains(h)),
        isNotEmpty,
        reason: h,
      );
    }
    expect(cases.where((c) => c['still'] as bool), isNotEmpty);
    expect(
      cases.where(
        (c) => (c['events'] as List).any(
          (e) => switch (e) {
            ['move', ['nudged', _]] => true,
            _ => false,
          },
        ),
      ),
      isNotEmpty,
    );
    expect(cases.length, greaterThan(400));
  });
}
