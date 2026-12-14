import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/track_menu.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/exercises/weigh_in.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/settings_ui/setup_screen.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/pickers.dart';
import 'package:repsilon/workout/top_sets.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart'
    show
        bubbleOf,
        bubbleRect,
        captionText,
        hold,
        trackCenter,
        trackScrim,
        weighed;

const labels = ['Cardio', 'Stretch', 'Workout', 'Food', 'Weight'];
const subs = ['Quick set', 'Program', 'Top sets'];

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

/// Saves each starting weight the program workout asks for, as its sheet
/// offers.
Future<void> throughStartingWeights(WidgetTester tester) async {
  final save = find.text('Save and continue').hitTestable();
  for (var i = 0; i < 6 && save.evaluate().isNotEmpty; i++) {
    await tester.tap(save);
    await settle(tester);
  }
}

/// Whether [label]'s caption breaks its lines only at spaces.
bool wrapsAtWords(WidgetTester tester, String label) {
  final p = tester.renderObject<RenderParagraph>(captionText(label));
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
void expectClear(WidgetTester tester, List<String> shown, String at) {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final top = tester.view.padding.top / tester.view.devicePixelRatio;
  final screen = Rect.fromLTRB(0, top, size.width, size.height);
  final bar = tester.getRect(find.byType(TabBar));
  final shapes = [
    for (final l in shown) ...[
      (l, bubbleRect(tester, l)),
      ('$l caption', tester.getRect(captionText(l))),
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
    expect(wrapsAtWords(tester, l), isTrue, reason: '$l at $at');
  }
}

double scaleOf(WidgetTester tester, String label) {
  final i = [...labels, ...subs].indexOf(label);
  return motion(tester).scale(i);
}

void main() {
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

  testWidgets('Track: a finger dragged along the arc magnifies the bubble '
      'under it most and its neighbours less, rolling from one to the next '
      'with a tick each', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add('${call.arguments}');
        return null;
      },
    );
    await launch(tester, weighed());
    final g = await hold(tester);
    for (final l in labels) {
      expect(scaleOf(tester, l), 1, reason: l);
    }
    final rest = bubbleRect(tester, 'Stretch');
    await g.moveTo(rest.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final reach = Curves.easeOut.transform(
      (((rest.center - trackCenter(tester)).distance - Sizes.trackButton / 2) /
              Sizes.trackButton)
          .clamp(0.0, 1.0),
    );
    double want(String l) {
      final d = (bubbleRect(tester, l).center - rest.center).distance;
      return 1 + 0.45 * reach * math.exp(-d * d / (2 * 50 * 50));
    }

    expect(scaleOf(tester, 'Stretch'), closeTo(1.45, 0.001));
    expect(
      bubbleRect(tester, 'Stretch').width / rest.width,
      closeTo(1.45, 0.01),
    );
    for (final l in ['Cardio', 'Workout']) {
      expect(scaleOf(tester, l), closeTo(want(l), 0.001), reason: l);
      expect(scaleOf(tester, l), inExclusiveRange(1.01, 1.45), reason: l);
    }
    expect(scaleOf(tester, 'Weight'), closeTo(1, 0.001));

    double at(String l) => scaleOf(tester, l);
    var last = at('Stretch');
    await g.moveTo(bubbleRect(tester, 'Food').center);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = at('Stretch');
      expect((now - last).abs(), lessThan(0.1), reason: 'frame $i');
      last = now;
    }
    expect(at('Food'), closeTo(1.45, 0.01));
    expect(at('Stretch'), lessThan(at('Workout')));
    expect(calls.where((c) => c.contains('selectionClick')), hasLength(2));
    await g.moveTo(const Offset(180, 100));
    await g.up();
    await settle(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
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
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(
      find.text('Starting weight for dumbbell row').hitTestable(),
      findsOneWidget,
    );
    await throughStartingWeights(tester);
    expect(rig.model.state.active, isNotNull);
    expect(rig.model.state.active!.clock, isTrue);
  });

  testWidgets('Track: a finger resting 180 ms on Workout blooms Quick set, '
      'Program and Top sets over it, and dims the rest', (tester) async {
    await launch(tester, weighed());
    final g = await hold(tester);
    await g.moveTo(bubbleRect(tester, 'Workout').center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    expect(motion(tester).bloom, 0);
    expect(bubbleOf('Program').hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 400));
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

  testWidgets('Track: a finger lifted on Quick set opens the workout page on '
      'the Quick log sheet', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    final lines = rig.lines.length;
    final g = await holdOn(tester, 'Workout');
    await g.moveTo(bubbleRect(tester, 'Quick set').center);
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(find.byType(QuickLogSheet).hitTestable(), findsOneWidget);
    expect(rig.lines, hasLength(lines));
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
    expect(
      find.text('Starting weight for dumbbell row').hitTestable(),
      findsOneWidget,
    );
    await throughStartingWeights(tester);
    final a = rig.model.state.active!;
    expect(a.clock, isTrue);
    expect(a.day.id, next.id);
  });

  testWidgets('Track: a finger lifted on Top sets starts a top-sets session', (
    tester,
  ) async {
    final rig = weighed();
    await launch(tester, rig);
    final g = await holdOn(tester, 'Workout');
    await g.moveTo(bubbleRect(tester, 'Top sets').center);
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(rig.model.state.active!.clock, isFalse);
    expect(find.byType(TopSetsScreen), findsOneWidget);
  });

  testWidgets('Track: with cardio running, Program asks its starting weight '
      'and starts nothing, as Start workout does, and Top sets starts '
      'nothing', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    await rig.model.apply(
      Commands.startCardio(rig.model.state, Activities.typed('Rowing')!, now),
    );
    await settle(tester);
    for (final (s, written) in [('Program', 1), ('Top sets', 0)]) {
      final lines = rig.lines.length;
      await tapTrack(tester);
      await settle(tester);
      await tester.tap(bubbleOf('Workout'));
      await settle(tester);
      await tester.tap(bubbleOf(s));
      await settle(tester);
      await throughStartingWeights(tester);
      expect(find.byType(WorkoutFlow), findsOneWidget, reason: s);
      expect(rig.model.state.active, isNull, reason: s);
      expect(rig.model.state.cardioActive, isNotNull, reason: s);
      expect(rig.lines, hasLength(lines + written), reason: s);
      await tester.binding.handlePopRoute();
      await settle(tester);
    }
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

  testWidgets('Track: lifting a held finger outside closes the menu in 180 ms '
      'with nothing left', (tester) async {
    await launch(tester, weighed());
    final g = await holdOn(tester, 'Workout');
    await g.moveTo(const Offset(40, 100));
    await tester.pump();
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final m = motion(tester);
    expect(m.scrim, inExclusiveRange(0, 1));
    expect(m.opacity(2), inExclusiveRange(0, 1));
    expect(m.opacity(6), m.opacity(2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(trackScrim, findsNothing);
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

  testWidgets('Track before the program starts: Workout opens Starting '
      'weights, and nothing blooms', (tester) async {
    final rig = Rig();
    rig.prefs.onboarding = Onboarding.done;
    await launch(tester, rig);
    await tapTrack(tester);
    await settle(tester);
    expect(bubbleOf('Program'), findsNothing);
    await tester.tap(bubbleOf('Workout'));
    await settle(tester);
    expect(find.byType(SetupScreen), findsOneWidget);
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
    await throughStartingWeights(tester);
    expect(rig.model.state.active!.clock, isTrue);
    semantics.dispose();
  });

  testWidgets('Track: TalkBack reaches Quick set and Top sets, and each '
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
    expect(rig.model.state.active!.clock, isFalse);
    semantics.dispose();
  });

  testWidgets('Track at 360 dp: the arc as the table draws it, lifted as one '
      'piece until Cardio and Weight clear the bar, Workout\'s three over it', (
    tester,
  ) async {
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
    expect(bar.top - cardio.bottom, closeTo(Space.sm, 0.01));
    for (final (s, dx, dy) in [
      ('Quick set', -88.0, -222.0),
      ('Program', 0.0, -256.0),
      ('Top sets', 88.0, -222.0),
    ]) {
      final at = c[s]! - (c['Workout']! + const Offset(0, 158));
      expect(at.dx, closeTo(dx, 0.01), reason: s);
      expect(at.dy, closeTo(dy, 0.01), reason: s);
    }
  });

  testWidgets('Track at 320 dp and 200% text on a short screen: Quick set and '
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
        for (final l in ['Quick set', 'Top sets']) {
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
            expectClear(tester, [
              ...labels,
              if (bloomed) ...subs,
            ], '$w dp, ${text}x, ${dpr}x${bloomed ? ', bloomed' : ''}');
          }
        }
      }
    }
  });
}
