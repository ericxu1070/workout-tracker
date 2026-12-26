import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/step_pill.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/format.dart';
import 'package:repsilon/workout/session.dart';

import 'harness.dart';

final bottom = find.byType(BottomBar);
Finder inBar(String what) => find.bySemanticsLabel(RegExp('^Next, .* $what\$'));
Finder log = find.descendant(
  of: bottom,
  matching: find.textContaining(RegExp(r'^Log( set|$)'), findRichText: true),
);
Finder rowField(String label) => find.byWidgetPredicate(
  (w) => w is NumberField && w.label == label,
  skipOffstage: false,
);
String shown(WidgetTester t, String label) =>
    t.widget<NumberField>(rowField(label)).value;
ScrollPosition page(WidgetTester t) =>
    t.state<ScrollableState>(find.byType(Scrollable).first).position;

Future<(Host, Exercise)> start(
  WidgetTester t, {
  double width = 390,
  double height = 800,
}) async {
  final h = gzclp();
  h.prefs.wheelHinted = true;
  h.seed(Commands.start(h.state, h.clock));
  await open(t, h, width: width, height: height);
  final ex = h.prefs.plates.prescribe(h.state.sessionExercises().first);
  return (h, ex);
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 60; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

Future<void> tapLog(WidgetTester t) async {
  await guard(t);
  await t.tap(log);
  await settle(t);
}

Future<void> raise(WidgetTester t, String what) async {
  final node = t.getSemantics(inBar(what));
  node.owner!.performAction(node.id, SemanticsAction.increase);
  await t.pump(const Duration(milliseconds: 50));
}

/// Everything on the page with a place of its own, but the wheel.
Map<String, Rect> places(WidgetTester t) => {
  for (final (i, e)
      in find
          .byWidgetPredicate(
            (w) =>
                w is NumberField ||
                w is PillButton ||
                w is PlateLine ||
                w is SetRow ||
                w is BottomBar,
          )
          .evaluate()
          .indexed)
    '$i ${e.widget.runtimeType}': t.getRect(find.byWidget(e.widget)),
};

void main() {
  testWidgets('the bar logs the numbers it shows, and Undo brings them back', (
    t,
  ) async {
    final (h, ex) = await start(t);
    expect(
      find.descendant(of: bottom, matching: find.text('End workout')),
      findsNothing,
    );
    await raise(t, 'weight');
    await raise(t, 'RPE');
    await tapLog(t);
    var set = h.state.active!.at(ex, 1)!.event;
    expect(
      (set.weight, set.count, set.rpe),
      (ex.weight! + 5, ex.scheme.reps, 8.0),
    );
    await answerEffort(t);
    await tapText(t, 'Undo');
    await settle(t);
    expect(h.state.active!.at(ex, 1), isNull);
    expect(h.prefs.restEndMillis, 0);
    await tapLog(t);
    set = h.state.active!.at(ex, 1)!.event;
    expect((set.weight, set.rpe), (ex.weight! + 5, 8.0));
    await close(t);
  });

  testWidgets('two sets logged within 8 seconds, neither covered by Undo', (
    t,
  ) async {
    for (final height in [600.0, 800.0]) {
      final (h, ex) = await start(t, height: height);
      await tapLog(t);
      await answerEffort(t);
      final check = find.bySemanticsLabel('Log ${ex.name} set 2');
      await t.ensureVisible(check);
      await t.pump();
      await tapLog(t);
      expect(h.state.active!.at(ex, 2), isNotNull, reason: 'bar, $height');
      final undo = find.byType(UndoBar);
      expect(t.getSize(undo).height, greaterThan(40));
      expect(t.getRect(undo).overlaps(t.getRect(log)), isFalse);
      final third = find.bySemanticsLabel('Log ${ex.name} set 3');
      expect(
        t.getRect(undo).overlaps(t.getRect(third)),
        isFalse,
        reason: 'check under Undo, $height',
      );
      await guard(t);
      await t.tap(third);
      await settle(t);
      expect(h.state.active!.at(ex, 3), isNotNull, reason: 'row, $height');
      await close(t);
    }
  });

  testWidgets('a double tap on Log logs one set', (t) async {
    final (h, _) = await start(t);
    await guard(t);
    final at = t.getCenter(log);
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 100));
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 100));
    expect(h.state.active!.sets.length, 1);
    await close(t);
  });

  for (final height in [568.0, 914.0]) {
    testWidgets('a number typed in the bar logs, $height high', (t) async {
      final (h, ex) = await start(t, height: height);
      await t.tap(inBar('weight'));
      await t.pump(const Duration(milliseconds: 300));
      t.view.viewInsets = const FakeViewPadding(bottom: 520);
      await settle(t);
      t.testTextInput.enterText('147');
      await t.pump();
      await tapLog(t);
      expect(h.state.active!.at(ex, 1)!.event.weight, 147);
      await close(t);
    });
  }

  testWidgets('Log opens the weight of a lift that has none', (t) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final first = h.state.sessionExercises().first;
    h.seed(Commands.swap(h.state, first, 'Hack squat', keepSets: true));
    await open(t, h);
    await tapLog(t);
    expect(h.state.active!.sets, isEmpty);
    t.testTextInput.enterText('20');
    await t.pump();
    await tapLog(t);
    expect(h.state.active!.sets.values.single.event.weight, 20);
    await close(t);
  });

  testWidgets('the row shows each number turned in the bar, nothing moves, '
      'and it lands once', (t) async {
    final (h, ex) = await start(t);
    final label = '${ex.name} set 1 weight';
    final still = places(t);
    final g = await t.startGesture(t.getCenter(inBar('weight')));
    final seen = <String>{};
    for (var i = 0; i < 16; i++) {
      await g.moveBy(const Offset(0, -10));
      await t.pump(const Duration(milliseconds: 30));
      seen.add(shown(t, label));
      expect(shown(t, 'Next, $label'), '', reason: 'not fed back');
      expect(places(t), still);
    }
    expect(seen.length, greaterThan(4));
    expect(page(t).pixels, 0);
    await t.pump(const Duration(milliseconds: 300));
    await g.up();
    await settle(t);
    final landed = shown(t, label);
    expect(landed, seen.last);
    expect(shown(t, 'Next, $label'), landed);
    expect(h.state.active!.sets, isEmpty);
    await tapLog(t);
    expect(h.state.active!.at(ex, 1)!.event.weight, int.parse(landed));
    await close(t);
  });

  testWidgets('with the row out of view, the number shows by the lift, clear '
      'of its wheel', (t) async {
    for (final what in ['weight', 'reps', 'RPE']) {
      await start(t);
      page(t).jumpTo(page(t).maxScrollExtent);
      await t.pump();
      final still = places(t);
      final by = find.descendant(
        of: bottom,
        matching: find.textContaining(
          RegExp(r'^(\d+ (lb|reps)|RPE \d.*)$'),
          findRichText: true,
        ),
      );
      expect(by, findsNothing);
      final g = await t.startGesture(t.getCenter(inBar(what)));
      for (var i = 0; i < 16; i++) {
        await g.moveBy(const Offset(0, -5));
        await t.pump(const Duration(milliseconds: 30));
        expect(places(t), still);
      }
      final wheel = find.descendant(
        of: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Popout'),
        matching: find.byType(PhysicalShape),
      );
      expect(by, findsOneWidget, reason: what);
      expect(t.getRect(by).overlaps(t.getRect(wheel)), isFalse, reason: what);
      await g.up();
      await settle(t);
      expect(by, findsNothing);
      await close(t);
    }
  });

  testWidgets('a finger that slides sideways keeps turning and never logs', (
    t,
  ) async {
    for (final (width, height) in [(390.0, 800.0), (390.0, 568.0)]) {
      final (h, ex) = await start(t, width: width, height: height);
      final label = '${ex.name} set 1 weight';
      final from = t.getCenter(inBar('weight'));
      final to = t.getCenter(log);
      final g = await t.startGesture(from);
      for (var i = 0; i < 4; i++) {
        await g.moveBy(const Offset(0, -10));
        await t.pump(const Duration(milliseconds: 30));
      }
      final before = shown(t, label);
      await g.moveTo(to);
      await t.pump(const Duration(milliseconds: 30));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(0, -10));
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(shown(t, label), isNot(before));
      await g.moveTo(to);
      await t.pump(const Duration(milliseconds: 300));
      await g.up();
      await settle(t);
      expect(h.state.active!.sets, isEmpty);
      await close(t);
    }
  });

  for (final still in [false, true]) {
    testWidgets('the page moves only to a next set out of view, '
        'animations off: $still', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final (h, _) = await start(t);
      final sets = h.state.sessionExercises().fold(
        0,
        (n, ex) => n + ex.scheme.sets,
      );
      var moves = 0;
      for (var i = 1; i < sets; i++) {
        final from = page(t).pixels;
        await tapLog(t);
        await answerEffort(t);
        await settle(t);
        final next = t.getRect(
          find.byWidgetPredicate((w) => w is SetRow && w.current),
        );
        expect(next.top, greaterThanOrEqualTo(Sizes.tapTarget));
        final undo = t.getRect(find.byType(UndoBar));
        expect(
          next.bottom,
          lessThanOrEqualTo(math.min(undo.top, t.getRect(bottom).top) + 0.5),
        );
        if (page(t).pixels != from) moves++;
      }
      expect(moves, inExclusiveRange(0, sets - 1));
      await close(t);
    });
  }

  testWidgets('a finger down holds the page until it lifts', (t) async {
    final (h, ex) = await start(t, height: 600);
    final g = await t.startGesture(const Offset(195, 20));
    for (var i = 1; i <= 3; i++) {
      h.seed(Commands.logSet(h.state, ex, i, 3, 190, h.clock, h.restTargets));
    }
    await open(t, h, width: 390, height: 600);
    await settle(t);
    expect(page(t).pixels, 0);
    await g.up();
    await settle(t);
    expect(page(t).pixels, greaterThan(0));
    await close(t);
  });

  Future<(Host, Exercise, int)> startLogged(WidgetTester t, int left) async {
    final (h, _) = await start(t);
    final sets = [
      for (final ex in h.state.sessionExercises())
        for (var i = 1; i <= ex.scheme.sets; i++) (ex, i),
    ];
    for (final (ex, i) in sets.take(sets.length - left)) {
      h.seed(
        Commands.logSet(
          h.state,
          ex,
          i,
          ex.scheme.reps,
          ex.weight ?? 20,
          h.clock,
          h.restTargets,
        ),
      );
    }
    await open(t, h);
    await settle(t);
    return (h, sets.last.$1, sets.last.$2);
  }

  final endInBar = find.descendant(
    of: bottom,
    matching: find.text('End workout', findRichText: true),
  );

  testWidgets('End workout is in the bar once every set is logged', (t) async {
    await startLogged(t, 1);
    final pill = find.descendant(of: bottom, matching: find.byType(PillButton));
    final wide = t.getSize(pill).width;
    await tapLog(t);
    expect(log, findsNothing);
    expect(endInBar, findsOneWidget);
    expect(t.getSize(pill).width, wide);
    await close(t);
  });

  for (final gap in [50, 100, 150, 200, 250, 300, 400, 500, 700, 900]) {
    testWidgets('a second tap on the last Log, $gap ms later, does not end '
        'the workout', (t) async {
      final (h, ex, i) = await startLogged(t, 1);
      await guard(t);
      final at = t.getCenter(log);
      await t.tapAt(at);
      for (var ms = 0; ms < gap; ms += 10) {
        await t.pump(const Duration(milliseconds: 10));
      }
      await t.tapAt(at);
      await settle(t);
      expect(h.state.active?.at(ex, i), isNotNull);
      expect(find.text('Undo', findRichText: true), findsOneWidget);
      await t.tap(endInBar);
      await settle(t);
      expect(h.state.active, isNull);
      await close(t);
    });
  }

  for (final what in ['weight', 'reps', 'RPE']) {
    testWidgets('the phone turned sideways while $what turns keeps the '
        'number', (t) async {
      final (h, ex) = await start(t);
      final g = await t.startGesture(t.getCenter(inBar(what)));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(0, -10));
        await t.pump(const Duration(milliseconds: 30));
      }
      t.view.physicalSize = const Size(1600, 780);
      await t.pump(const Duration(milliseconds: 50));
      expect(t.takeException(), isNull);
      await g.up();
      await settle(t);
      expect(shown(t, '${ex.name} set 1 $what'), isNotEmpty);
      expect(h.batches, isEmpty);
      await close(t);
    });
  }

  testWidgets('the Undo bar for a later set leaves the next set in view', (
    t,
  ) async {
    final (_, ex) = await start(t);
    await tapLog(t);
    await answerEffort(t);
    await t.pump(const Duration(seconds: 9));
    await settle(t);
    final check = find.bySemanticsLabel('Log ${ex.name} set 2');
    final row = find.byWidgetPredicate((w) => w is SetRow && w.current);
    final at = page(t);
    at.jumpTo(at.pixels + t.getRect(row).bottom - t.getRect(bottom).top);
    await settle(t);
    final later = find.bySemanticsLabel('Log ${ex.name} set 3');
    final tap = t.getSemantics(later);
    tap.owner!.performAction(tap.id, SemanticsAction.tap);
    await settle(t);
    final undo = t.getRect(find.byType(UndoBar));
    expect(undo.height, greaterThan(40));
    expect(undo.overlaps(t.getRect(check)), isFalse);
    await close(t);
  });

  testWidgets('a changed weight keeps its plates on the current row', (
    t,
  ) async {
    await start(t);
    await raise(t, 'weight');
    await settle(t);
    final plates = find.descendant(
      of: find.byWidgetPredicate((w) => w is SetRow && w.current),
      matching: find.byType(PlateLine),
    );
    final pill = find.ancestor(of: plates, matching: find.byType(StepPill));
    expect(pill, findsOneWidget);
    await close(t);
  });

  testWidgets('in landscape the page keeps clear of the camera', (t) async {
    t.view.padding = const FakeViewPadding(left: 118, right: 118);
    await start(t, width: 852, height: 393);
    for (final e in find.byType(SetRow).evaluate()) {
      final row = t.getRect(find.byWidget(e.widget));
      expect(row.left, greaterThanOrEqualTo(59));
      expect(row.right, lessThanOrEqualTo(852 - 59));
    }
    expect(t.getRect(log).right, lessThanOrEqualTo(852 - 59));
    await close(t);
  });
}
