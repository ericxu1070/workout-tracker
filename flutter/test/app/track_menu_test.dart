import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/track_menu.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/exercises/weigh_in.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/haptics.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';
import 'package:repsilon/workout/pickers.dart';
import 'package:repsilon/workout/top_sets.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart'
    show
        bubbleOf,
        bubbleRect,
        captionText,
        haptics,
        hold,
        nav,
        offset,
        platformCalls,
        releaseHaptic,
        scrollOf,
        tapHaptic,
        tickHaptic,
        trackCenter,
        trackScrim,
        weighed;

const labels = ['Cardio', 'Stretch', 'Workout', 'Food', 'Weight'];
const subs = ['Quick log', 'Program', 'Top sets'];

TrackMotion motion(WidgetTester tester) =>
    (tester
                .widget<CustomPaint>(
                  find.byWidgetPredicate(
                    (w) => w is CustomPaint && w.painter is TrackScrim,
                  ),
                )
                .painter!
            as TrackScrim)
        .motion;

/// The whole screen as drawn.
Future<Uint8List> pixels(WidgetTester tester) async {
  final box = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  return (await tester.runAsync(() async {
    final image = await box.toImage(pixelRatio: 0.5);
    final bytes = await image.toByteData();
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

/// Bars over clear gaps, which [at] moves down.
class _Moving extends CustomPainter {
  _Moving(this.at) : super(repaint: at);

  final ValueNotifier<int> at;

  @override
  void paint(Canvas canvas, Size size) {
    for (var y = at.value % 97.0; y < size.height; y += 97) {
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, 30),
        Paint()..color = const Color(0xffffffff),
      );
    }
  }

  @override
  bool shouldRepaint(_Moving old) => false;
}

Future<void> tapTrack(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Track').last);
  await tester.pump();
}

/// Holds the Track button, then rests the finger on [label] until Workout's
/// three have bloomed when it is Workout.
Future<TestGesture> holdOn(WidgetTester tester, String label) async {
  final g = await hold(tester);
  await g.moveTo(bubbleRect(tester, label).center);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 400));
  return g;
}

/// Opens the Track menu, blooms Workout's three and taps [label].
Future<void> liftOn(WidgetTester tester, String label) async {
  await tapTrack(tester);
  await settle(tester);
  await tester.tap(bubbleOf('Workout'));
  await settle(tester);
  await tester.tap(bubbleOf(label));
  await settle(tester);
}

/// Saves each starting weight the program workout asks for, as its sheet
/// offers.
/// Whether [label]'s caption [p] breaks its lines only at spaces.
bool wrapsAtWords(RenderParagraph p, String label) {
  final lines = p.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: label.length),
  );
  for (final box in lines) {
    final start = p
        .getPositionForOffset(
          Offset(box.left + 0.5, (box.top + box.bottom) / 2),
        )
        .offset;
    if (start > 0 && label[start - 1] != ' ') return false;
  }
  return true;
}

/// How far apart [a] and [b] are along the axis that parts them most;
/// negative when they overlap.
double gap(Rect a, Rect b) => math.max(
  math.max(b.left - a.right, a.left - b.right),
  math.max(b.top - a.bottom, a.top - b.bottom),
);

/// Every bubble and caption shown sits on screen, under the status bar,
/// clear of the tab bar, at least 4 dp from every other one, and each
/// caption wraps only between words.
void expectClear(
  WidgetTester tester,
  List<String> shown,
  String at, [
  Map<String, Element>? found,
]) {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final top = tester.view.padding.top / tester.view.devicePixelRatio;
  final screen = Rect.fromLTRB(0, top, size.width, size.height);
  // A finder walks the whole app, so a sweep passes [found] to find each once.
  final cache = found ?? {};
  RenderBox box(String key, Finder Function() finder) {
    var e = cache[key];
    if (e == null || !e.mounted) e = cache[key] = tester.element(finder());
    return e.renderObject! as RenderBox;
  }

  Rect rect(RenderBox b) => Rect.fromPoints(
    b.localToGlobal(Offset.zero),
    b.localToGlobal(b.size.bottomRight(Offset.zero)),
  );
  final bar = rect(box('bar', () => find.byType(TabBar)));
  RenderBox caption(String l) => box('$l caption', () => captionText(l));
  final shapes = [
    for (final l in shown) ...[
      (
        l,
        rect(
          box(
            l,
            () => find
                .ancestor(of: bubbleOf(l), matching: find.byType(PhysicalShape))
                .first,
          ),
        ),
      ),
      ('$l caption', rect(caption(l))),
    ],
  ];
  for (final (i, (name, r)) in shapes.indexed) {
    final why = '$name at $at';
    expect(
      screen.contains(r.topLeft) && screen.contains(r.bottomRight),
      isTrue,
      reason: why,
    );
    expect(r.overlaps(bar), isFalse, reason: why);
    for (final (other, o) in shapes.skip(i + 1)) {
      expect(
        gap(r, o),
        greaterThan(Space.xs - 0.01),
        reason: '$why and $other',
      );
    }
  }
  for (final l in shown) {
    expect(
      wrapsAtWords(caption(l) as RenderParagraph, l),
      isTrue,
      reason: '$l at $at',
    );
  }
}

int at(String label) => [...labels, ...subs].indexOf(label);

double scaleOf(WidgetTester tester, String label) =>
    motion(tester).scale(at(label));

/// Bubble [label]'s circle as drawn: the transform from its own box to the
/// screen, its outline in its box and on the screen, the center of its rest
/// circle, its radius at rest, and how much longer it is drawn than wide.
typedef Drawn = ({
  Matrix4 m,
  Path path,
  List<Offset> points,
  Offset center,
  double r,
  double aspect,
});

Drawn drawn(WidgetTester tester, String label) =>
    drawnBox(circleOf(tester, label));

/// Bubble [label]'s circle box.
RenderBox circleOf(WidgetTester tester, String label) =>
    tester.renderObject<RenderBox>(
      find
          .ancestor(of: bubbleOf(label), matching: find.byType(PhysicalShape))
          .first,
    );

/// The unit vectors a degree apart over half a turn.
final _angles = [
  for (var k = 0; k < 180; k++)
    (math.cos(k * math.pi / 180), math.sin(k * math.pi / 180)),
];

/// [box] as [drawn] reads it.
Drawn drawnBox(RenderBox box) {
  final m = box.getTransformTo(null);
  final r = box.size.width / 2;
  final path = (box as RenderPhysicalShape).clipper!.getClip(box.size);
  final line = path.computeMetrics().first;
  final points = [
    for (var k = 0; k < 144; k++)
      MatrixUtils.transformPoint(
        m,
        line.getTangentForOffset(line.length * k / 144)!.position,
      ),
  ];
  double width((double, double) a) {
    var low = double.infinity, high = double.negativeInfinity;
    for (final p in points) {
      final along = p.dx * a.$1 + p.dy * a.$2;
      if (along < low) low = along;
      if (along > high) high = along;
    }
    return high - low;
  }

  final widths = [for (final a in _angles) width(a)];
  return (
    m: m,
    path: path,
    points: points,
    center: MatrixUtils.transformPoint(m, Offset(r, r)),
    r: r,
    aspect: widths.reduce(math.max) / widths.reduce(math.min),
  );
}

/// The points around [b]'s drawn outline.
List<Offset> outline(Drawn b) => b.points;

/// Drags [g] along the arc through the five bubbles' rest centers [rest],
/// one frame at a time, and checks every frame once it has reached Cardio:
/// some bubble is drawn stretched toward the finger at least [least] times
/// longer than wide, no bubble but the captured one leans over the finger,
/// into the captured one or over another bubble's caption, or moves its
/// caption under the captured one, and every caption sits under its own
/// circle and clear of the tab bar.
Future<void> sweepArc(
  WidgetTester tester,
  TestGesture g,
  Offset from,
  List<Offset> rest,
  String where, {
  double least = 1.12,
}) async {
  final m = motion(tester);
  final circles = {for (final l in labels) l: circleOf(tester, l)};
  final texts = {
    for (final l in labels) l: tester.renderObject<RenderBox>(captionText(l)),
  };
  Rect onScreen(RenderBox b) =>
      MatrixUtils.transformRect(b.getTransformTo(null), Offset.zero & b.size);
  final bar = tester.getRect(find.byType(TabBar));
  final still = {for (final l in labels) l: onScreen(texts[l]!)};
  final path = [from, ...rest, ...rest.reversed.skip(1)];
  var reached = false;
  for (var j = 0; j + 1 < path.length; j++) {
    final steps = ((path[j + 1] - path[j]).distance / 8).ceil();
    for (var k = 1; k <= steps; k++) {
      final finger = Offset.lerp(path[j], path[j + 1], k / steps)!;
      await g.moveTo(finger);
      await tester.pump(const Duration(milliseconds: 16));
      reached = reached || j > 0;
      if (!reached) continue;
      final shapes = {for (final l in labels) l: drawnBox(circles[l]!)};
      final captions = {for (final l in labels) l: onScreen(texts[l]!)};
      final caught = [
        for (final l in labels)
          if (m.captured == at(l)) l,
      ];
      final most = shapes.values.map((b) => b.aspect).reduce(math.max);
      final why = '$where, finger at $finger, caught $caught';
      expect(most, greaterThanOrEqualTo(least), reason: why);
      for (final MapEntry(key: l, value: b) in shapes.entries) {
        final k = captions[l]!;
        final bottom = outline(b).map((p) => p.dy).reduce(math.max);
        expect(
          k.top - bottom,
          greaterThan(Space.xs - 0.01),
          reason: '$l reaches its caption, $why',
        );
        expect(
          k.bottom,
          lessThan(bar.top - Space.xs + 0.01),
          reason: 'the caption of $l reaches the bar, $why',
        );
      }
      for (final MapEntry(key: l, value: b) in shapes.entries) {
        if (caught.contains(l)) continue;
        final leans = m.pull(at(l)).distance > 1e-6;
        final f = MatrixUtils.transformPoint(Matrix4.inverted(b.m), finger);
        final over = b.path.contains(f);
        expect(
          over && leans,
          isFalse,
          reason: '$l leans over the finger, $why',
        );
        for (final c in caught) {
          final round = shapes[c]!;
          final reach = outline(round)
              .map((p) => (p - round.center).distance)
              .reduce(math.max);
          final into = outline(b)
              .any((p) => (p - round.center).distance <= reach);
          expect(into && leans, isFalse, reason: '$l leans into $c, $why');
          final k = captions[l]!;
          final near = Offset(
            round.center.dx.clamp(k.left, k.right),
            round.center.dy.clamp(k.top, k.bottom),
          );
          expect(
            k.top > still[l]!.top + 0.01 &&
                (near - round.center).distance <= reach,
            isFalse,
            reason: 'the caption of $l moves under $c, $why',
          );
        }
        for (final o in labels.where((o) => o != l)) {
          final k = captions[o]!;
          expect(
            leans && outline(b).any(k.contains),
            isFalse,
            reason: '$l leans over the caption of $o, $why',
          );
        }
      }
    }
  }
  for (final l in labels) {
    expect(circleOf(tester, l), same(circles[l]), reason: l);
    expect(tester.renderObject(captionText(l)), same(texts[l]), reason: l);
  }
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets('Track during a fling${reduced ? ', Remove animations' : ''}: '
        'the page behind stops, shows once, and stays there after', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await launch(tester, weighed());
      await tester.fling(scrollOf(HomeScreen), const Offset(0, -200), 1500);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 48));
      final before = offset(tester, HomeScreen);
      await tester.pump(const Duration(milliseconds: 16));
      final at = offset(tester, HomeScreen);
      expect(at, greaterThan(before), reason: 'still gliding');

      final g = await tester.startGesture(trackCenter(tester));
      await tester.pump(const Duration(milliseconds: 60));
      await g.up();
      for (var ms = 0; ms < 700; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(offset(tester, HomeScreen), at, reason: 'open for $ms ms');
      }
      final open = await pixels(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(await pixels(tester), open);

      await tester.tapAt(const Offset(20, 100));
      await settle(tester);
      expect(trackScrim.hitTestable(), findsNothing);
      expect(offset(tester, HomeScreen), at);
      await tester.drag(scrollOf(HomeScreen), const Offset(0, 100));
      await settle(tester);
      expect(offset(tester, HomeScreen), lessThan(at));
    });
  }

  testWidgets('Track over a page that moves by itself: one still page while '
      'the menu is on screen, on a turn too, and live again after, at once on '
      'a new tab or a touch', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final open = ValueNotifier(false);
    addTearDown(open.dispose);
    final clock = ValueNotifier(0);
    addTearDown(clock.dispose);
    var tab = Tab.home;
    late StateSetter rebuild;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery.fromView(
          view: tester.view,
          child: RepsilonTheme(
            palette: Palettes.resolve(Appearance.fallback, systemDark: true),
            child: RepaintBoundary(
              child: StatefulBuilder(
                builder: (context, set) {
                  rebuild = set;
                  return TrackMenu(
                    open: open,
                    tab: tab,
                    options: [
                      for (final l in labels)
                        TrackOption(l, Glyph.plus, (_) {}),
                    ],
                    builder: (context, hold) => TabFrame(
                      tab: tab,
                      onSelect: (_) {},
                      onTrack: () => open.value = !open.value,
                      hold: hold,
                      child: CustomPaint(painter: _Moving(clock)),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    Future<bool> moves() async {
      final a = await pixels(tester);
      clock.value += 40;
      await tester.pump();
      return !listEquals(a, await pixels(tester));
    }

    Future<void> frames(int ms) async {
      for (var t = 0; t < ms; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    expect(await moves(), isTrue);
    open.value = true;
    await tester.pump();
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await frames(48);
      expect(await moves(), isFalse, reason: 'opening, step $i');
    }
    await frames(700);
    expect(await moves(), isFalse);
    tester.view.physicalSize = const Size(800, 360);
    await tester.pump();
    await tester.pump();
    expect(await moves(), isFalse, reason: 'turned');
    tester.view.physicalSize = const Size(360, 800);
    await tester.pump();
    await tester.pump();

    open.value = false;
    await tester.pump();
    await frames(96);
    expect(await moves(), isFalse, reason: 'closing');
    await frames(400);
    expect(await moves(), isTrue, reason: 'closed');

    open.value = true;
    await frames(700);
    open.value = false;
    rebuild(() => tab = Tab.account);
    await tester.pump();
    expect(await moves(), isTrue, reason: 'a new tab');
    await frames(400);

    open.value = true;
    await frames(700);
    open.value = false;
    await tester.pump();
    await tester.tapAt(const Offset(100, 200));
    await tester.pump();
    expect(await moves(), isTrue, reason: 'touched');
    await frames(400);
  });

  testWidgets('Track on a tap: the bubbles pop out of the button one ring '
      'after another, the outer pair first and Workout last', (tester) async {
    await launch(tester, weighed());
    await tapTrack(tester);
    final m = motion(tester);
    expect(m.held, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    expect(m.appear(0), greaterThan(0));
    expect(m.appear(0), m.appear(4));
    expect([m.appear(1), m.appear(2)], [0, 0]);
    await tester.pump(const Duration(milliseconds: 40));
    expect(m.appear(1), greaterThan(0));
    expect(m.appear(1), lessThan(m.appear(0)));
    expect(m.appear(2), 0);
    await tester.pump(const Duration(milliseconds: 60));
    expect(m.appear(2), greaterThan(0));
    expect(m.appear(2), lessThan(m.appear(1)));
    final early = bubbleRect(tester, 'Workout');
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 5; i++) {
      expect(
        [m.appear(i), m.travel(i), m.scale(i), m.opacity(i)],
        [1, 1, 1, 1],
        reason: labels[i],
      );
    }
    final rest = bubbleRect(tester, 'Workout');
    expect(early.width, lessThan(rest.width));
    expect(early.center.dy, greaterThan(rest.center.dy));
    expect(rest.size, const Size.square(Sizes.bubble));
  });

  testWidgets('Track on a hold: all five bloom together, quickly', (
    tester,
  ) async {
    await launch(tester, weighed());
    final g = await tester.startGesture(trackCenter(tester));
    await tester.pump(Motion.longPress);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final m = motion(tester);
    expect(m.held, isTrue);
    for (var i = 0; i < 5; i++) {
      expect(m.appear(i), inExclusiveRange(0, 1), reason: labels[i]);
      expect(m.appear(i), m.appear(0), reason: labels[i]);
    }
    await tester.pump(const Duration(milliseconds: 130));
    for (var i = 0; i < 5; i++) {
      expect(m.appear(i), 1, reason: labels[i]);
    }
    await g.up();
    await settle(tester);
  });

  testWidgets('Track: a held finger near the bubbles swells each with '
      'nearness, leans it toward the finger and stretches its circle along '
      'that line, its glyph staying true', (tester) async {
    await launch(tester, weighed());
    final g = await hold(tester);
    final m = motion(tester);
    final rest = {for (final l in labels) l: bubbleRect(tester, l).center};
    for (final l in labels) {
      expect([scaleOf(tester, l), m.pull(at(l)).distance], [1, 0], reason: l);
    }
    final workout = rest['Workout']!;
    for (final finger in [
      workout + const Offset(0, -72),
      workout + const Offset(-50, -60),
      rest['Food']! + const Offset(40, -60),
    ]) {
      await g.moveTo(finger);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      var pulled = 0;
      for (final l in labels) {
        final p = m.pull(at(l));
        if (p.distance < 0.05) continue;
        pulled++;
        final want = finger - rest[l]!;
        final cos =
            (p.dx * want.dx + p.dy * want.dy) / (p.distance * want.distance);
        expect(cos, greaterThan(0.9999), reason: '$l toward $finger');
        expect(scaleOf(tester, l), greaterThan(1), reason: l);
        final glyph = tester.getRect(
          find.descendant(of: bubbleOf(l), matching: find.byType(GlyphIcon)),
        );
        expect(glyph.width, closeTo(glyph.height, 0.01), reason: l);
      }
      expect(pulled, greaterThanOrEqualTo(2), reason: '$finger');
    }
    await g.moveTo(workout + const Offset(0, -72));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final ys = outline(drawn(tester, 'Workout')).map((p) => p.dy);
    final xs = outline(drawn(tester, 'Workout')).map((p) => p.dx);
    final grown = m.magnify(at('Workout')) * Sizes.bubble / 2;
    expect(
      ys.reduce(math.max) - ys.reduce(math.min),
      greaterThan(xs.reduce(math.max) - xs.reduce(math.min) + 4),
    );
    expect(ys.reduce(math.min), lessThan(workout.dy - grown - 4));
    expect(
      (xs.reduce(math.max) + xs.reduce(math.min)) / 2,
      closeTo(workout.dx, 0.5),
    );
    await g.moveTo(const Offset(180, 60));
    await g.up();
    await settle(tester);
  });

  testWidgets('Track: a bubble leaning toward a held finger stretches only '
      'its near end: its far edge stays on its circle\'s, its near edge '
      'reaches out by the whole stretch, and its glyph moves by the lean', (
    tester,
  ) async {
    await launch(tester, weighed());
    final g = await hold(tester);
    final m = motion(tester);
    final i = at('Workout');
    final rest = bubbleRect(tester, 'Workout').center;
    await g.moveTo(rest + const Offset(-80, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final p = m.pull(i);
    expect(p.dx, lessThan(-2));
    final b = drawn(tester, 'Workout');
    final grown = m.magnify(i) * b.r;
    final xs = outline(b).map((q) => q.dx);
    final far = xs.reduce(math.max) - rest.dx;
    final near = rest.dx - xs.reduce(math.min);
    expect(far, closeTo(grown, 0.5));
    expect(near - grown, greaterThan(4));
    expect(near - grown, closeTo(near + far - 2 * grown, 0.5));
    final glyph = tester.getRect(
      find.descendant(
        of: bubbleOf('Workout'),
        matching: find.byType(GlyphIcon),
      ),
    );
    expect(glyph.center.dx, closeTo(rest.dx + m.magnify(i) * p.dx, 0.5));
    expect(glyph.width, closeTo(glyph.height, 0.01));
    await g.moveTo(const Offset(180, 60));
    await g.up();
    await settle(tester);
  });

  testWidgets('Track after a tap: a tap haptic as the menu opens, none as it '
      'closes, and one for each bubble tapped, Workout\'s bloom included', (
    tester,
  ) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    await tapTrack(tester);
    await settle(tester);
    await tapTrack(tester);
    await settle(tester);
    expect(haptics(calls), [tapHaptic]);
    await tapTrack(tester);
    await settle(tester);
    await tester.tap(bubbleOf('Workout'));
    await settle(tester);
    await tester.tap(bubbleOf('Quick log'));
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(find.byType(QuickLogSheet).hitTestable(), findsOneWidget);
    expect(haptics(calls), [tapHaptic, tapHaptic, tapHaptic, tapHaptic]);
  });

  testWidgets('Track with Haptics off: opening, catching, the bloom and the '
      'release play no haptic, and the pick still opens its page (ADR 79)', (
    tester,
  ) async {
    addTearDown(() => Haptics.on = true);
    final calls = platformCalls(tester);
    final rig = weighed();
    await launch(tester, rig);
    rig.model.changeSettings((p) => p.haptics = false);
    await tapTrack(tester);
    await settle(tester);
    await tapTrack(tester);
    await settle(tester);
    final g = await holdOn(tester, 'Workout');
    await g.moveTo(bubbleRect(tester, 'Quick log').center);
    await tester.pump(const Duration(milliseconds: 16));
    await g.up();
    await settle(tester);
    expect(find.byType(QuickLogSheet).hitTestable(), findsOneWidget);
    expect(haptics(calls), isEmpty);
  });

  testWidgets('Track, held: a tick when a resting finger blooms Workout\'s '
      'three and when it catches one of them, and none for a lift on '
      'nothing', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    final g = await holdOn(tester, 'Workout');
    expect(haptics(calls), [tapHaptic, tickHaptic, tickHaptic]);
    await g.moveTo(bubbleRect(tester, 'Quick log').center);
    await tester.pump(const Duration(milliseconds: 16));
    await g.moveTo(const Offset(180, 40));
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(trackScrim, findsNothing);
    expect(haptics(calls), [tapHaptic, tickHaptic, tickHaptic, tickHaptic]);
  });

  testWidgets('Track: the bubbles follow a finger that moves on every frame '
      'as it moves, not only once it stops', (tester) async {
    await launch(tester, weighed());
    final g = await hold(tester);
    final m = motion(tester);
    final workout = bubbleRect(tester, 'Workout').center;
    final start = workout + const Offset(0, 110);
    await g.moveTo(start);
    await tester.pump(const Duration(milliseconds: 16));
    for (var k = 1; k <= 30; k++) {
      await g.moveTo(start - Offset(0, k * 1.5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final i = at('Workout');
    expect(m.pull(i).dy, greaterThan(5));
    expect(m.magnify(i), greaterThan(1.05));
    expect(drawn(tester, 'Workout').aspect, greaterThan(1.2));
    await g.moveTo(const Offset(180, 40));
    await g.up();
    await settle(tester);
  });

  testWidgets('Track: a finger dragged across the bubbles, held from the + '
      'or after a tap, always has a bubble stretched toward it at 100% text, '
      'the ones beside a captured one too, and none leans over the finger, '
      'into the captured one or over a caption; every caption stays under '
      'its own circle, clear of the captured one once moved and clear of the '
      'tab bar, the captured one\'s too, from 320 to 440 dp at 100% and 200% '
      'text', (tester) async {
    await launch(tester, weighed());
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final text in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      final least = text == 1 ? 1.12 : 1.0;
      for (final w in [for (var w = 320.0; w <= 440; w += 8) w, 1080 / 2.625]) {
        tester.view.physicalSize = Size(w * 2, 1600);
        await settle(tester);
        final g = await hold(tester);
        final rest = [for (final l in labels) bubbleRect(tester, l).center];
        await sweepArc(
          tester,
          g,
          trackCenter(tester),
          rest,
          '$w dp, ${text}x, held',
          least: least,
        );
        await g.moveTo(Offset(w / 2, 40));
        await g.up();
        await settle(tester);
        expect(trackScrim, findsNothing);

        await tapTrack(tester);
        await settle(tester);
        final empty = Offset(w / 2, 120);
        final t = await tester.startGesture(empty);
        await sweepArc(
          tester,
          t,
          empty,
          rest,
          '$w dp, ${text}x, tapped',
          least: least,
        );
        await t.moveTo(Offset(w / 2, 40));
        await t.up();
        await settle(tester);
        expect(trackScrim, findsNothing);
      }
    }
  });

  testWidgets('Track: a finger within reach of a bubble captures it, round '
      'and larger, with one tick, the rest at their size but leaning toward '
      'the finger; it lets go only '
      '12 dp further out, and catches again only back within reach', (
    tester,
  ) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    final g = await hold(tester);
    final m = motion(tester);
    final stretch = bubbleRect(tester, 'Stretch').center;
    final out =
        (stretch - trackCenter(tester)) /
        (stretch - trackCenter(tester)).distance;
    const edge = Sizes.bubble / 2 + 16;
    Future<void> to(double d) async {
      await g.moveTo(stretch + out * d);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    int ticks() => calls.where((c) => c == tickHaptic).length;
    await to(edge + 30);
    expect(ticks(), 0);
    expect(scaleOf(tester, 'Stretch'), lessThan(1.3));
    expect(m.pull(at('Stretch')).distance, greaterThan(1));

    await to(edge - 2);
    expect(ticks(), 1);
    expect(scaleOf(tester, 'Stretch'), closeTo(1.45, 0.001));
    expect(m.pull(at('Stretch')).distance, closeTo(0, 0.01));
    final round = bubbleRect(tester, 'Stretch');
    expect(round.width, closeTo(round.height, 0.01));
    expect(round.width, closeTo(Sizes.bubble * 1.45, 0.01));
    final finger = stretch + out * (edge - 2);
    for (final l in labels.where((l) => l != 'Stretch')) {
      expect(scaleOf(tester, l), 1, reason: l);
      final p = m.pull(at(l));
      final want = finger - bubbleRect(tester, l).center;
      if (p.distance > 0.05) {
        final cos =
            (p.dx * want.dx + p.dy * want.dy) / (p.distance * want.distance);
        expect(cos, greaterThan(0.999), reason: l);
      }
    }
    expect(
      labels.map((l) => m.pull(at(l)).distance).reduce(math.max),
      greaterThan(1),
    );

    await to(edge + 10);
    expect(scaleOf(tester, 'Stretch'), closeTo(1.45, 0.001));
    expect(ticks(), 1);
    await to(edge + 14);
    expect(scaleOf(tester, 'Stretch'), lessThan(1.3));
    await to(edge + 4);
    expect(scaleOf(tester, 'Stretch'), lessThan(1.3));
    expect(ticks(), 1);
    await g.up();
    await settle(tester);
    expect(trackScrim, findsNothing);
    expect(find.byType(StretchScreen), findsNothing);
  });

  testWidgets('Track: Workout\'s three stay while the finger is on Workout, '
      'on them or between, fall back into Workout once it leaves, and bloom '
      'again on Workout, at once from wherever they are mid-fall', (
    tester,
  ) async {
    await launch(tester, weighed());
    final g = await holdOn(tester, 'Workout');
    await tester.pump(const Duration(milliseconds: 400));
    final m = motion(tester);
    expect(m.bloom, 1);
    final c = {
      for (final l in ['Workout', ...subs]) l: bubbleRect(tester, l).center,
    };
    for (final (from, to) in [
      ('Workout', 'Top sets'),
      ('Top sets', 'Quick log'),
      ('Quick log', 'Program'),
      ('Program', 'Workout'),
      ('Workout', 'Quick log'),
    ]) {
      for (var k = 1; k <= 8; k++) {
        await g.moveTo(Offset.lerp(c[from], c[to], k / 8)!);
        await tester.pump(const Duration(milliseconds: 16));
        expect(m.bloom, greaterThan(0.99), reason: '$from to $to, $k');
      }
    }

    await g.moveTo(c['Quick log']! + const Offset(-110, 0));
    await tester.pump();
    final program = <double>[];
    final shown = <double>[];
    final bloom = <double>[];
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      bloom.add(m.bloom);
      shown.add(m.opacity(at('Program')));
      program.add(
        (bubbleRect(tester, 'Program').center - c['Workout']!).distance,
      );
    }
    for (var i = 1; i < 20; i++) {
      expect(bloom[i], lessThanOrEqualTo(bloom[i - 1]), reason: 'frame $i');
      expect(program[i], lessThanOrEqualTo(program[i - 1] + 0.05));
      if (bloom[i] >= 0.5) expect(shown[i], 1, reason: 'frame $i');
    }
    expect(bloom.last, lessThan(0.02));
    expect(bubbleOf('Program').hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(m.bloom, 0);

    await g.moveTo(c['Workout']!);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(m.bloom, 1);

    await g.moveTo(c['Quick log']! + const Offset(-110, 0));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final caught = m.bloom;
    expect(caught, inExclusiveRange(0, 1));
    await g.moveTo(c['Workout']!);
    await tester.pump();
    final back = <double>[];
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      back.add(m.bloom);
    }
    expect(back.reduce(math.min), greaterThan(caught / 2));
    expect(back.last, greaterThan(caught));
    await tester.pump(const Duration(milliseconds: 600));
    expect(m.bloom, closeTo(1, 0.001));
    await g.moveTo(const Offset(40, 100));
    await g.up();
    await settle(tester);
  });

  testWidgets('Track after a tap: a finger pressed anywhere on the menu and '
      'dragged swells, captures and opens the bubble it lifts on; a press '
      'that stays put is still a tap', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    final lines = rig.lines.length;
    await tapTrack(tester);
    await settle(tester);
    final food = bubbleRect(tester, 'Food').center;
    final g = await tester.startGesture(const Offset(60, 160));
    for (var k = 1; k <= 12; k++) {
      await g.moveTo(Offset.lerp(const Offset(60, 160), food, k / 12)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 450));
    expect(scaleOf(tester, 'Food'), closeTo(1.45, 0.01));
    await g.up();
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tapTrack(tester);
    await settle(tester);
    final stretch = bubbleRect(tester, 'Stretch').center;
    final from = bubbleRect(tester, 'Workout').center;
    final d = await tester.startGesture(from);
    for (var k = 1; k <= 8; k++) {
      await d.moveTo(Offset.lerp(from, stretch, k / 8)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await d.up();
    await settle(tester);
    expect(find.byType(StretchScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tapTrack(tester);
    await settle(tester);
    final w = await tester.startGesture(food);
    await w.moveTo(food + const Offset(6, 4));
    await tester.pump(const Duration(milliseconds: 16));
    await w.up();
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    expect(nav(tester).canPop(), isTrue);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(nav(tester).canPop(), isFalse);
    expect(rig.lines, hasLength(lines));

    await tapTrack(tester);
    await settle(tester);
    final e = await tester.startGesture(const Offset(60, 160));
    await e.moveTo(const Offset(120, 220));
    await tester.pump(const Duration(milliseconds: 16));
    await e.up();
    await settle(tester);
    expect(trackScrim, findsNothing);
    expect(nav(tester).canPop(), isFalse);
  });

  for (final (label, page) in [
    ('Cardio', find.byType(CardioScreen)),
    ('Stretch', find.byType(StretchScreen)),
    ('Food', find.byType(FoodScreen)),
    ('Weight', find.byType(WeighInNumber).hitTestable()),
  ]) {
    testWidgets('Track: a held finger lifted on $label opens it', (
      tester,
    ) async {
      final rig = weighed();
      await launch(tester, rig);
      final lines = rig.lines.length;
      final g = await hold(tester);
      await g.moveTo(bubbleRect(tester, label).center);
      await tester.pump();
      await g.up();
      await settle(tester);
      expect(page, findsOneWidget);
      expect(trackScrim, findsNothing);
      expect(rig.lines, hasLength(lines));
    });
  }

  testWidgets('Track: a held finger lifted on Workout at once starts the '
      'program workout', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    final g = await hold(tester);
    await g.moveTo(bubbleRect(tester, 'Workout').center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(motion(tester).bloom, 0);
    await g.up();
    await settle(tester);
    expect(find.byType(SessionScreen), findsOneWidget);
    expect(find.text('Starting weight for dumbbell row'), findsNothing);
    expect(rig.model.state.active, isNotNull);
    expect(rig.model.state.active!.clock, isTrue);
  });

  testWidgets('Track: a finger resting 180 ms on Workout blooms Quick log, '
      'Program and Top sets over it, and dims the rest; one passing over it '
      'blooms nothing', (tester) async {
    await launch(tester, weighed());
    final g = await hold(tester);
    final w = bubbleRect(tester, 'Workout').center;
    for (var i = 0; i <= 30; i++) {
      await g.moveTo(w + Offset(-60 + 4.0 * i, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 100));
    expect(motion(tester).bloom, 0);
    await g.moveTo(bubbleRect(tester, 'Workout').center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    expect(motion(tester).bloom, 0);
    expect(bubbleOf('Program').hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 1000));
    final m = motion(tester);
    expect(m.bloom, 1);
    for (final (j, s) in subs.indexed) {
      expect(m.opacity(5 + j), 1, reason: s);
      expect(bubbleOf(s).hitTestable(), findsOneWidget, reason: s);
    }
    expect(
      bubbleRect(tester, 'Program').size,
      const Size.square(Sizes.subBubble),
    );
    expect(m.opacity(2), 1);
    expect(m.opacity(0), closeTo(0.4, 1e-9));
    await g.moveTo(const Offset(180, 100));
    await g.up();
    await settle(tester);
  });

  for (final held in [true, false]) {
    testWidgets('Track: a finger resting on Food, '
        '${held ? 'held from the +' : 'pressed after a tap'}, logs one usual '
        'cup, closes the menu and offers Undo; lifting then opens nothing', (
      tester,
    ) async {
      final rig = weighed();
      await launch(tester, rig);
      final calls = platformCalls(tester);
      TestGesture g;
      if (held) {
        g = await hold(tester);
        await g.moveTo(bubbleRect(tester, 'Food').center);
      } else {
        await tapTrack(tester);
        await settle(tester);
        g = await tester.startGesture(bubbleRect(tester, 'Food').center);
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 480));
      expect(rig.model.state.water, isEmpty);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(seconds: 2));
      expect(rig.model.state.water.values.single.ml, WaterLog.defaultCupMl);
      expect(haptics(calls).last, releaseHaptic);
      expect(trackScrim, findsNothing);
      await g.moveBy(const Offset(0, -60));
      await g.up();
      await settle(tester);
      expect(rig.model.state.water, hasLength(1));
      expect(nav(tester).canPop(), isFalse);
      expect(find.text('Logged 250 ml'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(rig.model.state.water, isEmpty);
    });
  }

  for (final (name, from, by, steps) in const [
    ('one quick slide', Offset.zero, Offset(30, -90), 1),
    ('a slide from its edge', Offset(24, -32), Offset(1.6, -4), 10),
    ('a slide shorter than a drag', Offset(24, -32), Offset(5, -10), 1),
  ]) {
    testWidgets('Track: a finger pressed on Food that leaves it in $name logs '
        'nothing', (tester) async {
      final rig = weighed();
      await launch(tester, rig);
      await tapTrack(tester);
      await settle(tester);
      final g = await tester.startGesture(
        bubbleRect(tester, 'Food').center + from,
      );
      await tester.pump(const Duration(milliseconds: 60));
      for (var i = 0; i < steps; i++) {
        await g.moveBy(by);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(rig.model.state.water, isEmpty);
      await g.up();
      await settle(tester);
      expect(rig.model.state.water, isEmpty);
    });
  }

  testWidgets('Track: a screen reader logs the usual cup from Food by name', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final rig = weighed();
    await launch(tester, rig);
    await tapTrack(tester);
    await settle(tester);
    tester.semantics.customAction(
      find.semantics.byLabel('Food').last,
      const CustomSemanticsAction(label: 'Log your usual cup of water'),
    );
    await settle(tester);
    expect(rig.model.state.water, hasLength(1));
    expect(trackScrim, findsNothing);
    semantics.dispose();
  });

  testWidgets('Track: a finger lifted on Quick log opens Quick log over the '
      'tab shown, never the workout page; Log writes one set and returns '
      'to the tab (Eric 2026-12-16)', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    final lines = rig.lines.length;
    final g = await holdOn(tester, 'Workout');
    await g.moveTo(bubbleRect(tester, 'Quick log').center);
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(QuickLogSheet).hitTestable(), findsOneWidget);
    expect(rig.lines, hasLength(lines));
    await tapText(tester, 'Squat');
    await guard(tester);
    await tapText(tester, 'Log 1 × 5');
    expect(rig.lines, hasLength(lines + 1));
    expect(rig.model.state.oneOffs.values.single.sets, hasLength(1));
    expect(find.byType(QuickLogSheet).hitTestable(), findsNothing);
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
    expect(nav(tester).canPop(), isFalse);
    expect(find.text('Undo', findRichText: true), findsOneWidget);
  });

  testWidgets('Track: a finger lifted on Program starts the next program '
      'workout', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    final next = rig.model.state.nextDay;
    final g = await holdOn(tester, 'Workout');
    await g.moveTo(bubbleRect(tester, 'Program').center);
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(find.byType(SessionScreen), findsOneWidget);
    expect(find.text('Starting weight for dumbbell row'), findsNothing);
    final a = rig.model.state.active!;
    expect(a.clock, isTrue);
    expect(a.day.id, next.id);
  });

  testWidgets('Track: a finger lifted on Top sets opens the day\'s lines in '
      'a sheet over the tab shown and writes nothing; closing it untouched '
      'writes nothing (Eric 2026-12-16)', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    final lines = rig.lines.length;
    await liftOn(tester, 'Top sets');
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(find.byType(TopSetsSheet).hitTestable(), findsOneWidget);
    expect(find.byType(TopRow), findsWidgets);
    expect(rig.model.state.active, isNull);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(TopSetsSheet).hitTestable(), findsNothing);
    expect(rig.lines, hasLength(lines));
    await liftOn(tester, 'Top sets');
    await tapText(tester, 'Cancel');
    expect(find.byType(TopSetsSheet).hitTestable(), findsNothing);
    expect(rig.lines, hasLength(lines));
    expect(nav(tester).canPop(), isFalse);
  });

  testWidgets('Track: the Top sets sheet\'s first line writes the session\'s '
      'start with it; closed, the session stays open, and Finish saves it '
      'there', (tester) async {
    final rig = weighed(today: true);
    await launch(tester, rig);
    final before = rig.lines.length;
    await liftOn(tester, 'Top sets');
    final name = tester.widget<TopRow>(find.byType(TopRow).first).ex.name;
    await guard(tester);
    await tapLabel(tester, 'Log $name top set');
    expect(rig.lines.length, greaterThan(before + 1));
    expect(rig.model.state.active!.clock, isFalse);
    expect(find.text('Finish', findRichText: true).hitTestable(), findsOne);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(rig.model.state.active!.sets, hasLength(1));
    expect(nav(tester).canPop(), isFalse);

    await tapText(tester, 'Resume workout');
    expect(find.byType(TopSetsScreen), findsOneWidget);
    await guard(tester);
    await tapText(tester, 'Finish');
    await guard(tester);
    await tapText(tester, 'Save workout');
    expect(rig.model.state.active, isNull);
    expect(rig.model.state.sessions.last.sets, hasLength(1));
  });

  testWidgets('Track: with cardio running, Program writes the missing '
      'weight light and starts nothing, as Start workout does, and Top sets '
      'starts nothing', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    await rig.model.apply(
      Commands.startCardio(rig.model.state, Activities.typed('Rowing')!, now),
    );
    await settle(tester);
    var lines = rig.lines.length;
    await liftOn(tester, 'Program');
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(rig.model.state.active, isNull);
    expect(rig.lines, hasLength(lines + 1));
    await tester.binding.handlePopRoute();
    await settle(tester);
    lines = rig.lines.length;
    await liftOn(tester, 'Top sets');
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(
      find.text('Stop cardio to log top sets.', findRichText: true),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(rig.model.state.active, isNull);
    expect(rig.model.state.cardioActive, isNotNull);
    expect(rig.lines, hasLength(lines));
  });

  testWidgets('Track: a page grows as a circle from its bubble in 440 ms and '
      'shrinks back into it in 320 ms; a page pushed elsewhere slides', (
    tester,
  ) async {
    await launch(tester, weighed());
    await tapTrack(tester);
    await settle(tester);
    final from = bubbleRect(tester, 'Food').center;
    await tester.tap(bubbleOf('Food'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    RenderClipOval clip() => tester.renderObject<RenderClipOval>(
      find
          .ancestor(
            of: find.byType(FoodScreen),
            matching: find.byType(ClipOval),
          )
          .first,
    );
    final mid = clip().clipper!.getClip(clip().size);
    expect(mid.center.dx, closeTo(from.dx, 0.01));
    expect(mid.center.dy, closeTo(from.dy, 0.01));
    expect(mid.width / 2, greaterThan(Sizes.bubble / 2));
    expect(clip().clipBehavior, Clip.antiAlias);
    await tester.pump(const Duration(milliseconds: 360));
    expect(clip().clipBehavior, Clip.none);
    final size = tester.getSize(find.byType(FoodScreen));
    final full = clip().clipper!.getClip(size);
    expect(full.contains(Offset.zero), isTrue);
    expect(
      full.contains(size.bottomRight(Offset.zero) - const Offset(1, 1)),
      isTrue,
    );

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final back = clip().clipper!.getClip(size);
    expect((back.center - mid.center).distance, lessThan(0.01));
    expect(back.width, lessThan(full.width));
    await tester.pump(const Duration(milliseconds: 170));
    expect(find.byType(FoodScreen), findsNothing);

    await tester.ensureVisible(find.text('Meals'));
    await settle(tester);
    await tester.tap(find.text('Meals'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.ancestor(
        of: find.byType(FoodScreen),
        matching: find.byType(ClipOval),
      ),
      findsNothing,
    );
  });

  testWidgets('Track: lifting a held finger on nothing drops every bubble '
      'back into the button along its own path, Workout and its three first '
      'and the outer pair last, in 200 ms, faster than they came out, as the '
      '+ turns back', (tester) async {
    await launch(tester, weighed());
    final g = await holdOn(tester, 'Workout');
    await tester.pump(const Duration(milliseconds: 400));
    final plus = trackCenter(tester);
    final between = Offset.lerp(
      bubbleRect(tester, 'Workout').center,
      bubbleRect(tester, 'Quick log').center,
      0.58,
    )!;
    await g.moveTo(between);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final m = motion(tester);
    expect(m.bloom, 1);
    await g.up();
    await tester.pump();
    final shown = [...labels, ...subs];
    double away(String l) => (bubbleRect(tester, l).center - plus).distance;
    var last = {for (final l in shown) l: away(l)};
    for (var i = 1; i <= 11; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (i == 2) {
        expect(m.fall(2), greaterThan(m.fall(1)));
        expect(m.fall(1), greaterThan(m.fall(0)));
        expect(m.fall(0), m.fall(4));
        expect(m.fall(1), m.fall(3));
        expect(m.fall(5), m.fall(2));
      }
      final now = {for (final l in shown) l: away(l)};
      for (final l in shown) {
        expect(now[l]!, lessThanOrEqualTo(last[l]! + 0.05), reason: '$l $i');
      }
      last = now;
    }
    expect(Motion.trackClose, const Duration(milliseconds: 200));
    final plusTurn = tester.widget<AnimatedRotation>(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.byType(AnimatedRotation),
      ),
    );
    expect(plusTurn.turns, 0);
    expect(plusTurn.duration, Motion.trackClose);
    await tester.pump(const Duration(milliseconds: 30));
    expect(trackScrim, findsNothing);
  });

  testWidgets('Track: a bubble picked stays as its page grows from it, while '
      'the rest fall back into the button', (tester) async {
    await launch(tester, weighed());
    final g = await hold(tester);
    await g.moveTo(bubbleRect(tester, 'Food').center);
    await tester.pump();
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final m = motion(tester);
    final food = at('Food');
    expect([m.fall(food), m.travel(food), m.opacity(food)], [0, 1, 1]);
    for (final l in labels.where((l) => l != 'Food')) {
      expect(m.fall(at(l)), greaterThan(0), reason: l);
      expect(m.travel(at(l)), lessThan(1), reason: l);
    }
    expect(
      find.ancestor(
        of: find.byType(FoodScreen),
        matching: find.byType(ClipOval),
      ),
      findsWidgets,
    );
    await settle(tester);
    expect(trackScrim, findsNothing);
  });

  testWidgets('Track with Remove animations, held: a captured bubble shows by '
      'its larger size alone, nothing leans, stretches or swells', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    final g = await hold(tester);
    final m = motion(tester);
    final workout = bubbleRect(tester, 'Workout').center;
    await g.moveTo(workout + const Offset(0, -72));
    await tester.pump();
    for (final l in labels) {
      expect([scaleOf(tester, l), m.pull(at(l)).distance], [1, 0], reason: l);
    }
    final food = bubbleRect(tester, 'Food').center;
    await g.moveTo(food + const Offset(10, -20));
    await tester.pump();
    for (final l in labels) {
      expect(
        [scaleOf(tester, l), m.pull(at(l)).distance],
        [l == 'Food' ? 1.45 : 1, 0],
        reason: l,
      );
    }
    await g.up();
    await tester.pump();
    await tester.pump();
    expect(find.byType(FoodScreen).hitTestable(), findsWidgets);
    expect(haptics(calls), [tapHaptic, tickHaptic, releaseHaptic]);
  });

  testWidgets('Track with a workout in progress: Workout opens it, and '
      'nothing blooms', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    await rig.model.apply(Commands.startTop(rig.model.state, now));
    await settle(tester);
    final g = await holdOn(tester, 'Workout');
    expect(bubbleOf('Program'), findsNothing);
    await g.up();
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapTrack(tester);
    await settle(tester);
    await tester.tap(bubbleOf('Workout'));
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsOneWidget);
  });

  testWidgets('Track before the program starts: Workout opens the first '
      'set, started light, and nothing blooms', (tester) async {
    final rig = Rig();
    rig.prefs.onboarding = Onboarding.done;
    await launch(tester, rig);
    await tapTrack(tester);
    await settle(tester);
    expect(bubbleOf('Program'), findsNothing);
    await tester.tap(bubbleOf('Workout'));
    await settle(tester);
    expect(find.byType(SessionScreen), findsOneWidget);
  });

  testWidgets('Track with Remove animations: every bubble at rest on the '
      'first frame, Workout\'s three on the next, gone at once, and the page '
      'opens whole', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await launch(tester, weighed());
    await tapTrack(tester);
    final m = motion(tester);
    final first = {for (final l in labels) l: bubbleRect(tester, l)};
    expect(m.scrim, 1);
    for (var i = 0; i < 5; i++) {
      expect([m.travel(i), m.scale(i), m.opacity(i)], [1, 1, 1]);
    }
    await tester.tap(bubbleOf('Workout'));
    await tester.pump();
    expect(m.bloom, 1);
    expect(m.scale(6), 1);
    await settle(tester);
    expect({for (final l in labels) l: bubbleRect(tester, l)}, first);
    await tester.tapAt(const Offset(180, 60));
    await tester.pump();
    expect(trackScrim, findsNothing);

    await tapTrack(tester);
    await tester.tap(bubbleOf('Food'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(FoodScreen).hitTestable(), findsWidgets);
    expect(find.byType(ClipOval), findsWidgets);
    final clip = tester.renderObject<RenderClipOval>(
      find
          .ancestor(
            of: find.byType(FoodScreen),
            matching: find.byType(ClipOval),
          )
          .first,
    );
    expect(clip.size, tester.getSize(find.byType(FoodScreen)));
  });

  testWidgets('Track with TalkBack and the keyboard: Workout shows its three '
      'and moves focus to Program, each reads its caption, and Enter on '
      'Program starts the program workout', (tester) async {
    final semantics = tester.ensureSemantics();
    final rig = weighed();
    await launch(tester, rig);
    tester.semantics.tap(find.semantics.byLabel('Track'));
    await settle(tester);
    expect(find.bySemanticsLabel('Program'), findsNothing);
    tester.semantics.tap(find.semantics.byLabel('Workout').last);
    await settle(tester);
    for (final s in subs) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(s).last),
        matchesSemantics(
          label: s,
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          isFocused: s == 'Program',
          hasFocusAction: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
        reason: s,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(rig.model.state.active!.clock, isTrue);
    semantics.dispose();
  });

  testWidgets('Track: TalkBack reaches Quick log and Top sets, and each '
      'opens its flow', (tester) async {
    final semantics = tester.ensureSemantics();
    final rig = weighed();
    await launch(tester, rig);
    tester.semantics.tap(find.semantics.byLabel('Track'));
    await settle(tester);
    tester.semantics.tap(find.semantics.byLabel('Workout').last);
    await settle(tester);
    tester.semantics.tap(find.semantics.byLabel('Top sets').last);
    await settle(tester);
    expect(find.byType(TopSetsSheet).hitTestable(), findsOneWidget);
    expect(rig.model.state.active, isNull);
    semantics.dispose();
  });

  testWidgets(
    'Track: a screen reader finds the bubbles, the bar and Undo while '
    'the menu is open, not the page behind, and the page again after',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final rig = weighed();
      await launch(tester, rig);
      await rig.model.apply(Commands.startTop(rig.model.state, now));
      await settle(tester);
      int found(Pattern label) =>
          find.semantics.byLabel(label).evaluate().length;
      final track = find.semantics.byLabel('Track');
      final workout = RegExp('^Open workout');
      final lists = find.semantics.scrollable();
      expect(found('Settings'), 1);
      expect(found(workout), 1);
      expect(lists, findsWidgets);

      tester.semantics.tap(track);
      await settle(tester);
      expect(found('Settings'), 0);
      expect(found(workout), 0);
      expect(lists, findsNothing);
      for (final l in labels) {
        expect(found(l), 1, reason: l);
      }
      expect(found('Account'), 1);

      tester.semantics.customAction(
        find.semantics.byLabel('Food'),
        const CustomSemanticsAction(label: 'Log your usual cup of water'),
      );
      await settle(tester);
      expect(found('Settings'), 1);
      expect(found(workout), 1);
      expect(lists, findsWidgets);

      tester.semantics.tap(track);
      await settle(tester);
      expect(found('Settings'), 0);
      expect(found(workout), 0);
      tester.semantics.tap(find.semantics.byLabel('Undo'));
      await settle(tester);
      expect(rig.model.state.water, isEmpty);
      semantics.dispose();
    },
  );

  testWidgets('Track at 360 dp: the arc as the table draws it, lifted as one '
      'piece until Cardio and Weight clear the bar by 4 dp past a capture\'s '
      'growth, Workout\'s three over it', (tester) async {
    await launch(tester, weighed());
    await tapTrack(tester);
    await settle(tester);
    await tester.tap(bubbleOf('Workout'));
    await settle(tester);
    final c = {
      for (final l in [...labels, ...subs]) l: bubbleRect(tester, l).center,
    };
    Offset polar(double r, double deg) =>
        Offset(math.cos(deg * math.pi / 180), -math.sin(deg * math.pi / 180)) *
        r;
    final origin = c['Workout']! - polar(158, 90);
    for (final (l, r, deg) in [
      ('Cardio', 152.0, 162.0),
      ('Stretch', 152.0, 124.0),
      ('Food', 152.0, 56.0),
      ('Weight', 152.0, 18.0),
    ]) {
      final want = origin + polar(r, deg);
      expect(c[l]!.dx, closeTo(want.dx, 0.01), reason: l);
      expect(c[l]!.dy, closeTo(want.dy, 0.01), reason: l);
    }
    final plus = trackCenter(tester);
    expect(origin.dx, closeTo(plus.dx, 0.01));
    final bar = tester.getRect(find.byType(TabBar));
    final cardio = tester.getRect(captionText('Cardio'));
    expect(
      bar.top - cardio.bottom,
      closeTo(Space.xs + 0.45 * Sizes.bubble / 2, 0.01),
    );
    for (final (s, dx, dy) in [
      ('Quick log', -88.0, -222.0),
      ('Program', 0.0, -256.0),
      ('Top sets', 88.0, -222.0),
    ]) {
      final at = c[s]! - (c['Workout']! + const Offset(0, 158));
      expect(at.dx, closeTo(dx, 0.01), reason: s);
      expect(at.dy, closeTo(dy, 0.01), reason: s);
    }
  });

  testWidgets('Track at 320 dp and 200% text on a short screen: Quick log and '
      'Top sets keep one line while it fits under the status bar, then wrap '
      'and still keep 4 dp', (tester) async {
    await launch(tester, weighed());
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tapTrack(tester);
    await settle(tester);
    await tester.tap(bubbleOf('Workout'));
    await settle(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    for (final dpr in [2.0, 3.0]) {
      for (final (h, wraps) in [(520, false), (500, true), (480, true)]) {
        tester.view
          ..devicePixelRatio = dpr
          ..padding = FakeViewPadding(top: 24 * dpr)
          ..physicalSize = Size(320 * dpr, h * dpr);
        await tester.pump();
        final at = '$h dp tall, ${dpr}x';
        for (final l in ['Quick log', 'Top sets']) {
          expect(
            tester.getSize(captionText(l)).height >
                tester.getSize(captionText('Program')).height,
            wraps,
            reason: '$l at $at',
          );
        }
        expectClear(tester, [...labels, ...subs], at);
      }
    }
  });

  testWidgets('Track: the bubbles and captions keep 4 dp from each other '
      'and stay clear of the bar and the screen edge, open and with Workout\'s three, wrapping '
      'only between words, from 320 to 440 dp at six text sizes and two '
      'densities', (tester) async {
    await launch(tester, weighed());
    tester.view.padding = const FakeViewPadding(top: 48);
    addTearDown(tester.view.resetPadding);
    await tapTrack(tester);
    await settle(tester);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final found = <String, Element>{};
    for (final bloomed in [false, true]) {
      if (bloomed) {
        await tester.tap(bubbleOf('Workout'));
        await settle(tester);
      }
      for (final text in [1.0, 1.15, 1.3, 1.5, 1.8, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        for (final dpr in [2.0, 3.0]) {
          for (var w = 320; w <= 440; w += 2) {
            tester.view
              ..devicePixelRatio = dpr
              ..padding = FakeViewPadding(top: 24 * dpr)
              ..physicalSize = Size(w * dpr, 800 * dpr);
            await tester.pump();
            expectClear(
              tester,
              [...labels, if (bloomed) ...subs],
              '$w dp, ${text}x, ${dpr}x${bloomed ? ', bloomed' : ''}',
              found,
            );
          }
        }
      }
    }
  });
}
