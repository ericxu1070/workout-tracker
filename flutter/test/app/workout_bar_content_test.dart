import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/notice_log.dart' show noticeNext;
import 'package:repsilon/app/workout_bar.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/log/app_state.dart' show Exercise;
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart' show Glass, Sizes, Space;
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/ui/format.dart';
import 'package:repsilon/workout/format.dart';
import 'package:repsilon/workout/top_sets.dart' show topLines;

import '../looks.dart';
import '../onboarding/harness.dart';
import '../workout/harness.dart' as w;

/// The demo log with a program workout started 25 minutes before [now] and
/// its first set logged 30 s ago, resting for [restLeft] seconds of 120.
Rig lifting(Theme theme, {int? restLeft = 83}) {
  final start = now.plusSeconds(-1500);
  final set = now.plusSeconds(-30);
  final s = Store(utf8.encode('${demoLog(now).join('\n')}\n'));
  for (var m = Commands.missingWeight(s.state); m != null;) {
    final ex = m;
    s.dispatch(start, (s) => Commands.startingWeight(s, ex, 60));
    m = Commands.missingWeight(s.state);
  }
  s.dispatch(start, (s) => Commands.start(s, start));
  assert(s.state.active != null);
  final ex = s.state.sessionExercises().first;
  s.dispatch(
    set,
    (s) => Commands.logSet(s, ex, 1, ex.scheme.reps, ex.weight!, set, {}),
  );
  final rig = Rig(log: s.bytes)..prefs.theme = theme;
  if (restLeft != null) {
    rig.prefs
      ..restEndMillis = (now.epochSecond + restLeft) * 1000
      ..restTotalSec = 120
      ..restLabel = restLabel(ex, 1);
  }
  return rig;
}

Finder get bar => find.byType(WorkoutBar);

String said(WidgetTester tester) =>
    tester.getSemantics(find.bySemanticsLabel(RegExp('^Open workout'))).label;

void main() {
  test('the bar gives the next set by its weight and reps, its reps alone '
      'with no weight, a hold by its seconds', () {
    final h = w.gzclp();
    final ex = h.state.exercisesOf(h.state.nextDay).first;
    expect(setDetail(ex, 1, hold: false), '190 lb × 3');
    expect(setDetail(ex, ex.scheme.sets, hold: false), '190 lb × 3+');
    expect(setDetail(ex, 1, hold: true), '3 s');
    final none = Exercise(ex.id, ex.name, ex.tier, ex.scheme, null);
    expect(setDetail(none, 1, hold: false), '3\u00a0reps');
  });

  test('the bar gives the next set at the weight its row shows', () {
    final h = w.gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.prefs.plates.prescribe(h.state.sessionExercises().first);
    h.seed(
      Commands.logSet(
        h.state,
        ex,
        1,
        3,
        ex.weight! + 10,
        h.clock,
        h.restTargets,
      ),
    );
    final t = workoutBarText(h.state, h.prefs, h.clock)!;
    expect(t.detail, '${ex.weight! + 10} lb × 3');
  });

  testWidgets('rest, the next set and the time so far each follow the clock '
      'and the sets logged; the rest goes once it runs out', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = w.gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await tester.pumpWidget(
      w.page(
        h,
        (_) => Align(
          alignment: Alignment.bottomCenter,
          child: WorkoutBar(
            state: h.state,
            prefs: h.prefs,
            now: () => h.clock,
            onOpen: () {},
          ),
        ),
      ),
    );
    final squat = h.state.sessionExercises().first;
    expect(said(tester), contains('Next set: Squat, 190 lb × 3, 0 min'));
    h.wait(600);
    await tester.pump(const Duration(seconds: 1));
    expect(said(tester), contains('10 min'));
    await h.write(
      Commands.logSet(h.state, squat, 1, 3, 190, h.clock, h.restTargets),
    );
    h.prefs
      ..restEndMillis = (h.clock.epochSecond + 90) * 1000
      ..restTotalSec = 90;
    await tester.pump(const Duration(seconds: 1));
    expect(
      said(tester),
      startsWith('Open workout. Rest 1:30, Next set: Squat'),
    );
    expect(find.text('1:30', findRichText: true), findsOneWidget);
    h.wait(30);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1:00', findRichText: true), findsOneWidget);
    h.wait(61);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(said(tester), startsWith('Open workout. Next set: Squat'));
    expect(find.text('0:00', findRichText: true), findsNothing);
    semantics.dispose();
  });

  testWidgets('a top-sets session shows its next line and no clock', (
    tester,
  ) async {
    final h = w.gzclp();
    h.seed(Commands.startTop(h.state, h.clock));
    final t = workoutBarText(h.state, h.prefs, h.clock)!;
    expect(t.caption, 'Top sets');
    expect(t.next, h.state.exercisesOf(h.state.active!.day).first.name);
    expect(t.rest, isNull);
    expect(t.elapsed, isNull);
  });

  testWidgets('the bar shows over every tab but Home while a workout is open, '
      'above the tab bar at its width and height, and a tap opens the workout; '
      'with none open, or the keyboard up, it is gone (Eric 2026-12-16)', (
    tester,
  ) async {
    await launch(tester, Rig(log: utf8.encode('${demoLog(now).join('\n')}\n')));
    expect(bar, findsNothing);

    await launch(tester, lifting(darkTheme));
    for (final t in Tab.values) {
      await tester.tap(find.text(t.label).last, warnIfMissed: false);
      await settle(tester);
      if (t == Tab.home) {
        expect(bar, findsNothing);
        continue;
      }
      expect(bar.hitTestable(), findsOneWidget, reason: t.label);
      Rect glass(Finder of) => tester.getRect(
        find.descendant(of: of, matching: find.byType(GlassBar)),
      );
      final shown = glass(bar);
      final tabs = glass(find.byType(TabBar));
      expect(shown.width, tabs.width, reason: t.label);
      expect(shown.height, tabs.height, reason: t.label);
      expect(tabs.top - shown.bottom, Space.sm, reason: t.label);
    }
    await tester.tap(find.text('Progress').last, warnIfMissed: false);
    await settle(tester);
    await tester.tap(bar);
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(bar.hitTestable(), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(bar, findsNothing);
    await tester.tap(find.text('Progress').last, warnIfMissed: false);
    await settle(tester);
    expect(bar.hitTestable(), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.resetViewInsets);
    await settle(tester);
    expect(bar, findsNothing);
  });

  testWidgets('nothing shows through the bar: the page color fills under '
      'it and fades in above it, and at the end of every tab each control '
      'sits above the fade, at 360 dp and at 320 dp with 200% text '
      '(Eric 2026-12-17)', (tester) async {
    for (final (width, text) in [(360.0, 1.0), (320.0, 2.0)]) {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester, lifting(darkTheme), width: width);
      await tester.tap(find.text('Progress').last, warnIfMissed: false);
      await settle(tester);
      final glass = tester.getRect(
        find.descendant(of: bar, matching: find.byType(GlassBar)),
      );
      final screen = tester.getRect(find.byType(TabBar));
      final fill = find.ancestor(
        of: bar,
        matching: find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == darkLook.bg,
        ),
      );
      expect(fill, findsWidgets, reason: '$width');
      final under = tester.getRect(fill.first);
      expect(under.top, lessThanOrEqualTo(glass.top), reason: '$width');
      expect(under.top, greaterThan(glass.top - Space.xxl), reason: '$width');
      expect(under.bottom, greaterThanOrEqualTo(screen.bottom));
      final fadeTop = glass.top - Glass.scrollEdge;
      for (final t in Tab.values.where((t) => t != Tab.home)) {
        await tester.tap(find.text(t.label).last, warnIfMissed: false);
        await settle(tester);
        final scroll = find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .hitTestable()
            .first;
        final position = tester.state<ScrollableState>(scroll).position;
        do {
          position.jumpTo(position.maxScrollExtent);
          await settle(tester);
        } while (position.pixels < position.maxScrollExtent);
        final controls = find.descendant(
          of: scroll,
          matching: find.byWidgetPredicate(
            (w) => w is Pressable || w is GestureDetector,
          ),
        );
        for (final e in controls.evaluate()) {
          final box = e.renderObject! as RenderBox;
          final r = box.localToGlobal(Offset.zero) & box.size;
          if (r.top >= glass.bottom || r.height == 0) continue;
          expect(
            r.bottom,
            lessThanOrEqualTo(fadeTop + 0.5),
            reason: '${t.label} at $width dp: ${e.widget.runtimeType} $r',
          );
        }
      }
    }
  });

  testWidgets('the bar fits every width from 320 to 440 dp at six text '
      'sizes and two densities, with Android\'s text scaling and a linear '
      'one, its words inside it', (tester) async {
    final h = w.gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final squat = h.state.sessionExercises().first;
    h.seed(Commands.logSet(h.state, squat, 1, 3, 190, h.clock, h.restTargets));
    h.wait(3 * 3600 + 7);
    h.prefs.restEndMillis = (h.clock.epochSecond + 3599) * 1000;
    for (final (ratio, linear) in [
      (2.0, false),
      (3.0, false),
      (2.0, true),
      (3.0, true),
    ]) {
      for (final scale in [1.0, 1.15, 1.3, 1.5, 1.8, 2.0]) {
        for (var width = 320.0; width <= 440; width += 4) {
          tester.view
            ..devicePixelRatio = ratio
            ..physicalSize = Size(width * ratio, 300 * ratio);
          await tester.pumpWidget(
            w.page(
              h,
              width: width,
              scale: scale,
              (c) => Align(
                alignment: Alignment.bottomCenter,
                child: MediaQuery(
                  data: MediaQuery.of(c).copyWith(
                    textScaler: linear
                        ? TextScaler.linear(scale)
                        : MediaQuery.textScalerOf(c),
                  ),
                  child: WorkoutBar(
                    state: h.state,
                    prefs: h.prefs,
                    now: () => h.clock,
                    onOpen: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));
          final at =
              '$width dp, ${scale * 100}%, ${ratio}x, '
              '${linear ? 'linear' : 'Android'}';
          expect(tester.takeException(), isNull, reason: at);
          final box = tester.getRect(find.byType(GlassBar));
          expect(box.height, Sizes.tabBar, reason: at);
          for (final t in tester.widgetList<Text>(
            find.descendant(of: bar, matching: find.byType(Text)),
          )) {
            final r = tester.getRect(find.byWidget(t));
            expect(box.contains(r.topLeft), isTrue, reason: '$at ${t.data}');
            expect(
              box.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '$at ${t.data}',
            );
          }
        }
      }
    }
    tester.view.reset();
  });

  testWidgets('Home\'s card says what is left of the open workout: its sets, '
      'the rest and the next set', (tester) async {
    final rig = lifting(darkTheme);
    await launch(tester, rig);
    final left = find.byType(WorkoutLeft);
    Finder says(String s) =>
        find.descendant(of: left, matching: find.text(s, findRichText: true));
    final sets = rig.model.state.sessionExercises().fold(
      0,
      (n, ex) => n + ex.scheme.sets,
    );
    final ex = rig.model.state.sessionExercises().first;
    expect(says('${plural(sets - 1, 'set')} left · 25 min'), findsOneWidget);
    expect(says('Rest 1:23'), findsOneWidget);
    expect(
      says('Next: ${ex.name} · ${setDetail(ex, 2, hold: false)}'),
      findsOneWidget,
    );
    await rig.model.apply(
      Commands.logSet(
        rig.model.state,
        ex,
        2,
        ex.scheme.reps,
        ex.weight!,
        now,
        {},
      ),
    );
    await settle(tester);
    expect(says('${plural(sets - 2, 'set')} left · 25 min'), findsOneWidget);
  });

  testWidgets('what is left draws no frame while its page is out of sight', (
    tester,
  ) async {
    final h = w.gzclp();
    h.seed(Commands.start(h.state, h.clock));
    h.prefs
      ..restEndMillis = (h.clock.epochSecond + 90) * 1000
      ..restTotalSec = 90;
    Widget page(bool on) => w.page(
      h,
      (_) => TickerMode(
        enabled: on,
        child: WorkoutLeft(state: h.state, prefs: h.prefs, now: () => h.clock),
      ),
    );
    await tester.pumpWidget(page(true));
    expect(find.text('Rest 1:30'), findsOneWidget);
    await tester.pumpWidget(page(false));
    h.wait(10);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Rest 1:30'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(page(true));
    expect(find.text('Rest 1:20'), findsOneWidget);
  });

  testWidgets('a top-sets session counts the lines left, with no time', (
    tester,
  ) async {
    final h = w.gzclp();
    h.seed(Commands.startTop(h.state, h.clock));
    final lines = topLines(h.state, const []).length;
    Widget page() => w.page(
      h,
      (_) => WorkoutLeft(state: h.state, prefs: h.prefs, now: () => h.clock),
    );
    await tester.pumpWidget(page());
    expect(find.text('${plural(lines, 'line')} left'), findsOneWidget);
    expect(find.textContaining('Next: '), findsOneWidget);
  });

  test('the workout notification follows the open workout with a clock: '
      'shown as it starts and as the app comes back, cleared as it ends, '
      'and never for a top-sets session', () async {
    final rig = lifting(darkTheme, restLeft: null);
    final a = rig.model.state.active!;
    await rig.model.resumed();
    expect(rig.alarms.workout?.id, a.id);
    await rig.model.apply(Commands.end(rig.model.state, now, null));
    expect(rig.model.state.active, isNull);
    expect(rig.alarms.workout, isNull);
    await rig.model.apply(Commands.startTop(rig.model.state, now));
    expect(rig.model.state.active?.clock, isFalse);
    expect(rig.alarms.workout, isNull);
    expect(noticeNext(rig.model.state, rig.prefs), isNull);
    await rig.model.apply(Commands.endTop(rig.model.state, now, 0));
    for (var m = Commands.missingWeight(rig.model.state); m != null;) {
      await rig.model.apply(Commands.startingWeight(rig.model.state, m, 60));
      m = Commands.missingWeight(rig.model.state);
    }
    await rig.model.apply(Commands.start(rig.model.state, now));
    expect(rig.alarms.workout?.id, rig.model.state.active!.id);
  });

  test('the workout notification gives the next set under the time, and '
      'moves on as a set is logged', () async {
    final rig = lifting(darkTheme, restLeft: null);
    await rig.model.resumed();
    final a = rig.model.state.active!;
    final ex = rig.model.state.sessionExercises().first;
    expect(
      rig.alarms.next,
      '${ex.name} set 2 · ${setDetail(ex, 2, hold: false)}',
    );
    await rig.model.apply(
      Commands.logSet(
        rig.model.state,
        ex,
        2,
        ex.scheme.reps,
        ex.weight!,
        now,
        {},
      ),
    );
    expect(rig.alarms.workout?.id, a.id);
    expect(
      rig.alarms.next,
      '${ex.name} set 3 · ${setDetail(ex, 3, hold: false)}',
    );
  });
}
