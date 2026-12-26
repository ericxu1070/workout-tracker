import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';

import '../onboarding/harness.dart' as app;
import 'flow_test.dart' show mixed, named, start;
import 'harness.dart';

/// A log started light, as setup left with no 5RM writes it.
Host light({bool allowed = true}) {
  final h = Host(AppState())..alarms.allowed = allowed;
  h.seed(Commands.setupLight(h.state));
  return h;
}

Finder sheetText(String text) => find.descendant(
  of: find.byType(Sheet),
  matching: find.text(text, findRichText: true),
);

List<String> chips(WidgetTester tester, {bool selected = false}) => [
  for (final c in tester.widgetList<FilterChip>(find.byType(FilterChip)))
    if (!selected || c.selected) c.text,
];

List<String> listed(WidgetTester tester) => [
  for (final t in tester.widgetList<Txt>(
    find.descendant(of: find.byType(Suggestions), matching: find.byType(Txt)),
  ))
    t.text,
];

Finder inBlock(Exercise ex, String text) => find.descendant(
  of: find.byKey(ValueKey((ex.id, ex.tier))),
  matching: find.text(text, findRichText: true),
);

Future<void> tapIn(WidgetTester tester, Exercise ex, String text) async {
  await tester.ensureVisible(inBlock(ex, text));
  await tester.pump();
  await tester.tap(inBlock(ex, text));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> logFirst(WidgetTester tester, Host h, String name) async {
  h.wait(60);
  await tapWrite(tester, 'Log $name set 1');
}

void main() {
  group('the first workout from Home', () {
    testWidgets('with setup left early, Start workout opens the first set in '
        'one tap: a light start, no 5RM screen, no notification ask', (
      tester,
    ) async {
      final rig = app.Rig(allowed: false)..prefs.onboarding = Onboarding.done;
      await app.launch(tester, rig);
      await app.tapText(tester, 'Start workout');
      expect(find.byType(SessionScreen), findsOneWidget);
      expect(find.text('Starting weights'), findsNothing);
      expect(rig.alarms.prompts, 0);
      final types = [
        for (final l in rig.lines) RegExp('"type":"(\\w+)"').firstMatch(l)![1],
      ];
      expect(types, containsAllInOrder(['program_start', 'session_start']));
      expect(shownNumber(tester, 'Squat set 1 weight'), '45');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a started program with an exercise that has no weight still '
        'opens the first set in one tap, the exercise started light', (
      tester,
    ) async {
      final rig = app.Rig(log: app.started())
        ..prefs.onboarding = Onboarding.done;
      await app.launch(tester, rig);
      await app.tapText(tester, 'Start workout');
      expect(find.byType(SessionScreen), findsOneWidget);
      final ex = rig.model.state.sessionExercises();
      expect(ex.every((e) => e.weight != null), isTrue);
      final t3 = ex.firstWhere((e) => e.tier == Tier.t3);
      expect(t3.weight, Commands.firstWeight(rig.model.state.builtins, t3.id));
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('a lift never logged opens its weight as its starting weight, '
      'the one editor, and the new weight fills its sets', (tester) async {
    final h = light();
    await start(tester, h);
    final squat = named(h, 'Squat');
    await tapLabel(tester, 'Change Squat weight');
    expect(sheetText('Starting weight for squat'), findsOneWidget);
    await tapLabel(tester, 'Increase squat weight');
    final want = lines(Commands.editWeight(h.state, squat, squat.weight! + 5));
    await guard(tester);
    await tapText(tester, 'Save 50 lb');
    expect(h.batches.last, want);
    expect(shownNumber(tester, 'Squat set 1 weight'), '50');
    await close(tester);
  });

  testWidgets('a weight typed into the first set of a lift never logged '
      'becomes its starting weight', (tester) async {
    final h = light();
    await start(tester, h);
    final squat = named(h, 'Squat');
    await type(tester, 'Squat set 1 weight', '95');
    h.wait(60);
    final edit = Commands.editWeight(h.state, squat, 95);
    expect(edit, isNotEmpty);
    final want = lines([
      ...edit,
      ...Commands.logSet(h.state, squat, 1, 3, 95, h.clock, h.restTargets),
    ]);
    await tapWrite(tester, 'Log Squat set 1');
    expect(h.batches.last, want);
    expect(named(h, 'Squat').weight, 95);
    await answer(tester, 'Good');
    await close(tester);
  });

  for (final (kind, host) in [
    ('GZCLP started light', light),
    (
      'a cycle program',
      () {
        final h = gzclp();
        h.seed(Commands.chooseProgram(h.state, 'bro'));
        for (final ex in h.state.exercisesOf(h.state.nextDay)) {
          h.seed(Commands.startingWeight(h.state, ex, 95));
        }
        return h;
      },
    ),
    ('a built program with plans', mixed),
  ]) {
    testWidgets('on $kind, a first set logged at its own weight changes no '
        'weight', (tester) async {
      final h = host();
      await start(tester, h);
      final first = h.state.sessionExercises().firstWhere(
        (e) => !h.state.builtins.hold(e.id) && (e.weight ?? 0) > 0,
      );
      await logFirst(tester, h, first.name);
      expect(
        h.batches.last.where((l) => l.contains('"type":"progression"')),
        isEmpty,
      );
      expect(h.batches.last, hasLength(1));
      await answerEffort(tester);
      await close(tester);
    });
  }

  group('the effort check', () {
    testWidgets('after the first set of a new lift: Easy adds one step to the '
        'next set, asked once for that lift', (tester) async {
      final h = light();
      await start(tester, h);
      final squat = named(h, 'Squat');
      final batches = h.batches.length;
      await logFirst(tester, h, 'Squat');
      for (final t in ['Easy', 'Good', 'Hard']) {
        expect(sheetText(t), findsOneWidget);
      }
      await answer(tester, 'Easy');
      expect(h.batches.length, batches + 1);
      expect(
        shownNumber(tester, 'Squat set 2 weight'),
        '${squat.weight! + h.state.step('squat')}',
      );
      await tapWrite(tester, 'Log Squat set 2');
      expect(sheetText('Easy'), findsNothing);
      await close(tester);
    });

    testWidgets('Hard takes one step off, never below the empty bar; Good '
        'keeps the weight', (tester) async {
      final h = light();
      await start(tester, h);
      final pulldown = named(h, 'Lat pulldown');
      await logFirst(tester, h, 'Squat');
      await answer(tester, 'Hard');
      expect(shownNumber(tester, 'Squat set 2 weight'), '45');
      await logFirst(tester, h, 'Bench press');
      await answer(tester, 'Good');
      expect(shownNumber(tester, 'Bench press set 2 weight'), '45');
      await logFirst(tester, h, 'Lat pulldown');
      await answer(tester, 'Hard');
      expect(
        shownNumber(tester, 'Lat pulldown set 2 weight'),
        '${pulldown.weight! - h.state.step(pulldown.id)}',
      );
      await close(tester);
    });

    testWidgets('a dismissed check is not asked again for that lift', (
      tester,
    ) async {
      final h = light();
      await start(tester, h);
      await logFirst(tester, h, 'Squat');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheetText('Easy'), findsNothing);
      await tapWrite(tester, 'Clear Squat set 1');
      await logFirst(tester, h, 'Squat');
      expect(sheetText('Easy'), findsNothing);
      await close(tester);
    });

    testWidgets('a lift with history is not asked', (tester) async {
      final h = gzclp();
      for (var day = 0; day < 2; day++) {
        h.seed(Commands.start(h.state, h.clock));
        for (final ex in h.state.sessionExercises()) {
          h.seed(Commands.logSet(h.state, ex, 1, 3, ex.weight!, h.clock, {}));
        }
        h.seed(Commands.end(h.state, h.clock, null));
        h.wait(2 * 86400);
      }
      await start(tester, h);
      await logFirst(tester, h, 'Squat');
      expect(sheetText('Easy'), findsNothing);
      await close(tester);
    });
  });

  group(
    'a question that comes by itself takes no tap for its first second,',
    () {
      for (final ms in [350, 500, 900]) {
        testWidgets(
          'so a second tap on Log after $ms ms does not answer Hard',
          (tester) async {
            final h = light();
            await start(tester, h);
            final log = tester.getCenter(find.text('Log set 1 of 5'));
            await tester.tapAt(log);
            await tester.pump();
            await tester.pump(Duration(milliseconds: ms));
            final hard = find.ancestor(
              of: sheetText('Hard'),
              matching: find.byType(PillButton),
            );
            expect(tester.getRect(hard).contains(log), isTrue);
            await tester.tapAt(log);
            await tester.pump();
            expect(h.prefs.efforts(h.state.active!.id), isEmpty);
            await tester.pump(Duration(milliseconds: 1000 - ms));
            await tester.tapAt(log);
            await tester.pump();
            expect(h.prefs.efforts(h.state.active!.id), hasLength(1));
            await close(tester);
          },
        );
      }

      testWidgets('so a second tap on a row does not turn rest alerts off', (
        tester,
      ) async {
        final h = light(allowed: false);
        await start(tester, h);
        await logFirst(tester, h, 'Squat');
        await answer(tester, 'Good');
        await tester.tapAt(const Offset(180, 200));
        await tester.pump(const Duration(milliseconds: 400));
        expect(sheetText('Get a buzz when rest is over'), findsOneWidget);
        expect(h.prefs.restAlerts, isTrue);
        await close(tester);
      });

      for (final ms in [0, 350, 900]) {
        testWidgets('so a tap on Log $ms ms after Still lifting? opens does '
            'not finish the workout', (tester) async {
          final reader = tester.ensureSemantics();
          final h = light();
          await start(tester, h);
          await logFirst(tester, h, 'Squat');
          await answer(tester, 'Good');
          await guard(tester);
          final bar = tester.getRect(
            find.widgetWithText(PillButton, 'Log set 2 of 5'),
          );
          final log = Offset(bar.right - 40, bar.center.dy);
          final behind = find.semantics.byLabel('Log Squat set 2');
          expect(behind, findsWidgets);
          final writes = h.batches.length;
          h.wait(stillLiftingAfterSec + 60);
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(Duration(milliseconds: ms));
          SemanticsData finish() => tester
              .getSemantics(find.bySemanticsLabel('Finish workout').last)
              .getSemanticsData();
          await tester.tapAt(log);
          await tester.tapAt(const Offset(180, 200));
          await tester.pump();
          expect(h.batches, hasLength(writes));
          expect(h.state.active!.sets, hasLength(1));
          expect(h.stillLifting(), isNotNull);
          expect(finish().hasAction(SemanticsAction.tap), isFalse);
          expect(behind, findsNothing);
          await tester.pump(Duration(milliseconds: 1000 - ms));
          await tester.pump();
          expect(finish().hasAction(SemanticsAction.tap), isTrue);
          expect(behind, findsNothing);
          final button = find.ancestor(
            of: sheetText('Finish workout'),
            matching: find.byType(PillButton),
          );
          expect(tester.getRect(button).contains(log), isTrue);
          await tester.tapAt(log);
          await tester.pump();
          expect(h.state.active, isNull);
          expect(h.state.sessions.last.sets, hasLength(1));
          await close(tester);
          reader.dispose();
        });
      }
    },
  );

  group('the notification ask', () {
    testWidgets('waits for the first rest, warms up, and Not now is final', (
      tester,
    ) async {
      final h = light(allowed: false);
      await start(tester, h);
      expect(h.alarms.prompts, 0);
      await logFirst(tester, h, 'Squat');
      await answer(tester, 'Good');
      expect(sheetText('Get a buzz when rest is over'), findsOneWidget);
      await answer(tester, 'Not now');
      expect(h.alarms.prompts, 0);
      expect(h.prefs.restAlerts, isFalse);
      h.wait(200);
      await tapWrite(tester, 'Log Squat set 2');
      expect(sheetText('Get a buzz when rest is over'), findsNothing);
      expect(h.alarms.rest, isNull);
      await close(tester);
    });

    testWidgets('Allow asks the phone', (tester) async {
      final h = light(allowed: false);
      await start(tester, h);
      await logFirst(tester, h, 'Squat');
      await answer(tester, 'Good');
      await answer(tester, 'Allow');
      expect(h.alarms.prompts, 1);
      expect(h.alarms.allowed, isTrue);
      await close(tester);
    });

    testWidgets('not asked once notifications are allowed', (tester) async {
      final h = light();
      await start(tester, h);
      await logFirst(tester, h, 'Squat');
      await answer(tester, 'Good');
      expect(sheetText('Get a buzz when rest is over'), findsNothing);
      await close(tester);
    });
  });

  group('Swap', () {
    testWidgets('opens on the muscles of the exercise and the day as chips, '
        'the best fits first', (tester) async {
      final h = gzclp();
      await start(tester, h);
      final squat = named(h, 'Squat');
      await tapIn(tester, squat, 'Swap');
      final own = h.state.builtins.targets('squat')!.primary;
      expect(chips(tester, selected: true), [for (final m in own) m.label]);
      final day = {
        for (final e in h.state.sessionExercises())
          ...h.state.builtins.targets(e.id)!.primary,
      };
      expect(chips(tester), [
        for (final m in own) m.label,
        for (final m in day)
          if (!own.contains(m)) m.label,
      ]);
      expect(chips(tester), isNot(contains('Core')));
      final shown = listed(tester);
      expect(shown.first, isNot('Archer push-up'));
      final first = h.state.moves.values.firstWhere(
        (m) => m.name == shown.first,
      );
      expect(
        h.state.builtins.targets(first.id)!.primary.any(own.contains),
        isTrue,
      );
      await tapText(tester, 'Show all exercises');
      expect(chips(tester, selected: true), isEmpty);
      await close(tester);
    });

    testWidgets('stays after a set is logged; the logged set stays and the '
        'rest change', (tester) async {
      final h = gzclp();
      await start(tester, h);
      final squat = named(h, 'Squat');
      await logFirst(tester, h, 'Squat');
      await answer(tester, 'Good');
      final logged = h.state.active!.sets.length;
      expect(inBlock(squat, 'Swap'), findsOneWidget);
      await tapIn(tester, squat, 'Swap');
      await guard(tester);
      await tapText(tester, 'Leg press');
      expect(h.state.active!.swaps[squat.key], 'leg_press');
      expect(h.state.active!.sets.length, logged);
      expect(find.bySemanticsLabel('Clear Leg press set 1'), findsOneWidget);
      for (final field in ['weight', 'reps', 'RPE']) {
        final f = find.bySemanticsLabel('Leg press set 1 $field');
        expect(
          tester.getSemantics(f),
          isSemantics(
            isSlider: true,
            hasEnabledState: true,
            isEnabled: false,
            hasIncreaseAction: false,
            hasDecreaseAction: false,
            hasTapAction: false,
          ),
        );
        await tester.ensureVisible(f);
        await tester.tap(f, warnIfMissed: false);
        await tester.pump();
        expect(tester.testTextInput.hasAnyClients, isFalse, reason: field);
      }
      expect(find.bySemanticsLabel('Log Leg press set 2'), findsOneWidget);
      expect(
        unloggedSets(h.state),
        h.state.sessionExercises().fold<int>(0, (n, e) => n + e.scheme.sets) -
            1,
      );
      await close(tester);
    });
  });

  test('a T1 swapped at 10×1 asks no 5RM for the lift it replaced', () {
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
    final squat = h.state.sessionExercises().first;
    expect(squat.scheme, Schemes.t1[2]);
    h.seed(Commands.logSet(h.state, squat, 1, 1, squat.weight!, h.clock, {}));
    h.seed(Commands.swap(h.state, squat, 'Leg press', keepSets: true));
    final press = h.state.sessionExercises().first;
    for (var i = 2; i <= press.scheme.sets; i++) {
      h.seed(Commands.logSet(h.state, press, i, 0, 100, h.clock, {}));
    }
    expect(Commands.pendingFiveRm(h.state), isNull);
  });

  test('a set kept by one slot is not taken by another slot\'s swap', () {
    final h = mixed();
    h.seed(Commands.start(h.state, h.clock));
    final [a, b, ...] = h.state.sessionExercises();
    h.seed(Commands.swap(h.state, a, 'Leg press', keepSets: true));
    final press = h.state.sessionExercises().firstWhere(
      (e) => e.id == 'leg_press',
    );
    h.seed(Commands.logSet(h.state, press, 1, 10, 50, h.clock, {}));
    h.seed(Commands.swap(h.state, press, a.name, keepSets: true));
    expect(Commands.swap(h.state, b, 'Leg press', keepSets: true), isEmpty);
    expect(Commands.swap(h.state, a, 'Leg press', keepSets: true), isNotEmpty);
  });

  test('a swap after a logged set leaves the swapped lift\'s progression '
      'alone at the end', () {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final squat = h.state.sessionExercises().first;
    h.seed(Commands.logSet(h.state, squat, 1, 3, squat.weight!, h.clock, {}));
    final swap = Commands.swap(h.state, squat, 'Leg press', keepSets: true);
    expect(swap, isNotEmpty);
    h.seed(swap);
    final end = Commands.end(h.state, h.clock, null);
    expect(
      end.whereType<ProgressionEvent>().where((e) => e.exercise == 'squat'),
      isEmpty,
    );
    h.seed(end);
    expect(
      h.state.records.last.sets.where((s) => s.exercise == 'squat'),
      hasLength(1),
    );
  });
}
