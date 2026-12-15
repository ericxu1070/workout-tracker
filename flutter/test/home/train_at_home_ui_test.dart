import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/hold_timer.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/home/train_at_home.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/recovery.dart';
import 'package:repsilon/platform/screen.dart';
import 'package:repsilon/stretch/stretch_coach.dart';
import 'package:repsilon/ui/format.dart' show nb;
import 'package:repsilon/ui/components.dart' show NumberField, PillButton;
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/pickers.dart' show quickLogged;

import '../platform/screen_calls.dart';
import '../workout/harness.dart' show lines;
import 'harness.dart';

/// Home on Untrained over the demo, under an overlay as in the app, so the
/// hold timer's sheet can rise; each quick log's events go to [written].
Future<void> pumpHome(
  WidgetTester tester,
  List<List<Event>> written, {
  StretchCoach? coach,
}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1600);
  addTearDown(tester.view.reset);
  taps.clear();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Overlay(
        initialEntries: [
          OverlayEntry(
            builder: (_) => home(
              demo,
              view: MuscleView.untrained,
              coach: coach,
              onQuickLog: (name, sets, reps, weight, right) => written.add(
                Commands.quickLog(
                  demo,
                  name,
                  sets,
                  reps,
                  weight,
                  now,
                  right: right,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Runs the clock [ms] on in the steps the player takes, a frame each.
Future<void> run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 250) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Log on [name]'s row, then the sheet's Timer.
Future<void> openTimer(WidgetTester tester, String name) async {
  await tapLabel(tester, 'Log $name');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Timer'));
  await tester.pumpAndSettle();
}

Finder _numberField(String label) =>
    find.byWidgetPredicate((w) => w is NumberField && w.label == label);

Finder _field(String label) => find.descendant(
  of: _numberField(label),
  matching: find.byType(EditableText),
);

/// The greyed text [label]'s field shows while it is empty, and its color.
(String?, Color?) hint(WidgetTester tester, String label) {
  final t = tester.widget<Text>(
    find.descendant(of: _numberField(label), matching: find.byType(Text)).last,
  );
  return (t.data, t.style?.color);
}

/// The sheet's Log pill reading [text], its spaces as drawn.
Finder pill(String text) => find.byWidgetPredicate(
  (w) => w is Text && w.data?.replaceAll(nb, ' ') == text,
);

/// What the sheet's [label] field holds as typed.
String typed(WidgetTester tester, String label) =>
    tester.widget<EditableText>(_field(label)).controller.text;

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.enterText(_field(label), text);
  await tester.pumpAndSettle();
}

Future<void> tapLabel(WidgetTester tester, String label) async {
  final f = find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}'));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
}

/// Train at home's card alone, [width] wide at [scale] text, for a sweep
/// of widths that pumping all of Home makes slow.
Widget card(double width, double scale) => WidgetsApp(
  color: Palettes.darkBlue.accent,
  builder: (context, _) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: RepsilonTheme(
      palette: Palettes.darkBlue,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: MusclesCard(
            state: demo,
            now: now,
            female: false,
            onQuickLog: (_, _, _, _, _) {},
            onExercise: (_) {},
            coach: HomeCoach.new,
            initial: MuscleView.untrained,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final moves = trainAtHome(demo.builtins, demo.hits(), now);
  final crunch = moves.first;
  const sidePlank = 'Side plank';

  test('the demo suggests a two-sided move, a one-sided hold and the calf '
      'raise', () {
    expect(
      [for (final m in moves) m.id],
      ['crunch', 'side_plank', homeGearException],
    );
    expect(
      [for (final m in moves) demo.builtins.hold(m.id)],
      [false, true, false],
    );
  });

  for (final m in moves) {
    testWidgets('${m.id}: Log opens the fields that fit it with the '
        'suggestion greyed in each, and logs it untouched', (tester) async {
      final written = <List<Event>>[];
      await pumpHome(tester, written);
      final name = demo.name(m.id);
      final hold = demo.builtins.hold(m.id);
      final sided = demo.builtins.oneSided(m.id);
      await tapLabel(tester, 'Log $name');
      await tester.pumpAndSettle();
      expect(written, isEmpty);
      final unit = hold ? 'seconds' : 'reps';
      final labels = [
        'Sets',
        if (sided) ...[
          'Left $unit',
          'Right $unit',
        ] else
          hold ? 'Seconds' : 'Reps',
      ];
      for (final l in labels) {
        expect(_numberField(l), findsOneWidget, reason: l);
        expect(typed(tester, l), isEmpty, reason: l);
      }
      expect(_numberField(hold ? 'Reps' : 'Seconds'), findsNothing);
      expect(find.text('Timer'), hold ? findsOneWidget : findsNothing);
      for (final l in labels) {
        expect(hint(tester, l), (
          l == 'Sets' ? '${m.sets}' : '${m.reps}',
          Palettes.darkBlue.fg3,
        ), reason: l);
      }
      await tester.tap(find.textContaining('Log ${m.sets}'));
      await tester.pumpAndSettle();
      expect(written, hasLength(1));
      expect(
        lines(written.single),
        lines(
          Commands.quickLog(
            demo,
            name,
            m.sets,
            m.reps,
            null,
            now,
            right: sided ? m.reps : null,
          ),
        ),
      );
      final saved = quickLogged(demo, [
        for (final e in written.single) Entry(1, now, e),
      ]);
      expect(saved?.$1.replaceAll(nb, ' '), switch (m.id) {
        'crunch' => 'Saved Crunch · 3 × 15',
        'side_plank' => 'Saved $name · 3 × 30 s L, 30 s R',
        _ => 'Saved $name · 3 × 15 L, 15 R',
      });
      expect(taps, isEmpty);
      expect(pill('Log ${m.sets} ×'), findsNothing);
    });
  }

  testWidgets('a typed field replaces its suggestion, and an empty right '
      'side logs the left', (tester) async {
    final written = <List<Event>>[];
    await pumpHome(tester, written);
    await tapLabel(tester, 'Log Crunch');
    await tester.pumpAndSettle();
    await type(tester, 'Sets', '2');
    await type(tester, 'Reps', '20');
    await tester.tap(pill('Log 2 × 20'));
    await tester.pumpAndSettle();
    expect(
      lines(written.last),
      lines(Commands.quickLog(demo, 'Crunch', 2, 20, null, now)),
    );
    final calf = demo.name(homeGearException);
    await tapLabel(tester, 'Log $calf');
    await tester.pumpAndSettle();
    expect(typed(tester, 'Sets'), isEmpty);
    await type(tester, 'Left reps', '12');
    expect(hint(tester, 'Right reps'), ('12', Palettes.darkBlue.fg3));
    expect(pill('Log 3 × 12 L, 12 R'), findsOneWidget);
    await type(tester, 'Right reps', '10');
    await tester.tap(pill('Log 3 × 12 L, 10 R'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      lines(written.last),
      lines(Commands.quickLog(demo, calf, 3, 12, null, now, right: 10)),
    );
  });

  testWidgets('a count out of range holds Log back until it is fixed or '
      'cleared', (tester) async {
    final written = <List<Event>>[];
    await pumpHome(tester, written);
    await tapLabel(tester, 'Log Crunch');
    await tester.pumpAndSettle();
    await type(tester, 'Reps', '0');
    await tester.tap(find.widgetWithText(PillButton, 'Log'));
    await tester.pumpAndSettle();
    expect(written, isEmpty);
    await type(tester, 'Reps', '');
    await tester.tap(pill('Log 3 × 15'));
    await tester.pumpAndSettle();
    expect(written, hasLength(1));
  });

  testWidgets('a hold’s Timer starts from the typed seconds, and its Cancel '
      'comes back to the fields as they were', (tester) async {
    final written = <List<Event>>[];
    await pumpHome(tester, written);
    await tapLabel(tester, 'Log $sidePlank');
    await tester.pumpAndSettle();
    await type(tester, 'Sets', '2');
    await type(tester, 'Left seconds', '40');
    await tester.tap(find.text('Timer'));
    await tester.pumpAndSettle();
    expect(find.text('40'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsNothing);
    expect(typed(tester, 'Sets'), '2');
    expect(typed(tester, 'Left seconds'), '40');
    await tester.tap(pill('Log 2 × 40 s L, 40 s R'));
    await tester.pumpAndSettle();
    expect(
      lines(written.single),
      lines(Commands.quickLog(demo, sidePlank, 2, 40, null, now, right: 40)),
    );
  });

  testWidgets('a second tap on the sheet’s Log, or on Stop, writes nothing '
      'more', (tester) async {
    final written = <List<Event>>[];
    await pumpHome(tester, written);
    await tapLabel(tester, 'Log Crunch');
    await tester.pumpAndSettle();
    await tester.tap(pill('Log 3 × 15'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(pill('Log 3 × 15'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(written, hasLength(1));
    await openTimer(tester, sidePlank);
    await tester.tap(find.text('Start'));
    await run(tester, 8000 + 400);
    await tester.tap(find.text('Next side'), warnIfMissed: false);
    await run(tester, 100);
    expect(find.text('Left side'), findsOneWidget);
    await run(tester, 5000);
    await tester.tap(find.text('Next side'));
    await run(tester, 3000 + 5000);
    await tester.tap(find.text('Stop'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Stop'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(written, hasLength(2));
    expect(
      lines(written.last),
      lines(Commands.quickLog(demo, sidePlank, 1, 6, null, now, right: 5)),
    );
  });

  testWidgets('a tap on the name opens the move’s page and logs nothing', (
    tester,
  ) async {
    final written = <List<Event>>[];
    await pumpHome(tester, written);
    await tester.ensureVisible(find.text('Crunch'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('Crunch')));
    await tester.pump();
    expect(taps, ['How to ${crunch.id}']);
    expect(written, isEmpty);
    taps.clear();
    await tester.tap(find.bySemanticsLabel('Crunch, how to'));
    await tester.pump();
    expect(taps, ['How to ${crunch.id}']);
  });

  testWidgets('each row keeps Log beside its name, centered on it and one '
      'size, at every width and text size', (tester) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(880, 4000);
    addTearDown(tester.view.reset);
    for (final scale in [1.0, 1.3, 2.0]) {
      final sizes = <Size>{};
      for (var width = 320.0; width <= 440; width++) {
        await tester.pumpWidget(card(width - 2 * Space.lg, scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final at = '$width dp at ${scale * 100}%';
        for (final m in moves) {
          final name = demo.name(m.id);
          final log = tester.getRect(
            find.bySemanticsLabel(RegExp('^Log $name')),
          );
          final block = tester.getRect(find.bySemanticsLabel('$name, how to'));
          final text = tester.getRect(find.text(name));
          final muscle = tester.getRect(find.text(m.muscle.label).last);
          sizes.add(log.size);
          expect(text.right, lessThanOrEqualTo(log.left), reason: at);
          expect(muscle.right, lessThanOrEqualTo(log.left), reason: at);
          expect(muscle.top, greaterThanOrEqualTo(text.bottom), reason: at);
          expect(log.top, greaterThanOrEqualTo(block.top), reason: at);
          expect(log.bottom, lessThanOrEqualTo(block.bottom), reason: at);
          expect(
            (log.center.dy - block.center.dy).abs(),
            lessThan(0.5),
            reason: at,
          );
          expect(find.textContaining('×'), findsNothing, reason: at);
        }
      }
      expect(sizes, hasLength(1), reason: '${scale * 100}%');
    }
  });

  testWidgets(
    'Timer on a hold’s sheet opens its timer; a set time runs out, the '
    'player’s cues play, and the seconds held log as one set',
    (tester) async {
      final written = <List<Event>>[];
      final coach = HomeCoach();
      final screen = screenCalls(tester);
      await pumpHome(tester, written, coach: coach);
      await openTimer(tester, sidePlank);
      expect(written, isEmpty);
      expect(screen, isEmpty);
      expect(find.text('30'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Increase hold'));
      await tester.pumpAndSettle();
      expect(find.text('35'), findsOneWidget);
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(screen, [('keepOn', true)]);
      await run(tester, 8000 + 35000 + 3000 + 35000 + 1000);
      expect(screen, [('keepOn', true), ('keepOn', false)]);
      await tester.pumpAndSettle();
      expect(written, hasLength(1));
      expect(
        lines(written.single),
        lines(Commands.quickLog(demo, sidePlank, 1, 35, null, now, right: 35)),
      );
      expect(
        [for (final c in coach.played) ?c.words],
        [sidePlank, 'Start', '3', '2', '1', 'Switch', 'Start', '3', '2', '1'],
      );
      expect(coach.closed, 1);
    },
  );

  testWidgets('Next side ends the first side early, and Stop logs both sides '
      'as held', (tester) async {
    final written = <List<Event>>[];
    await pumpHome(tester, written);
    await openTimer(tester, sidePlank);
    await tester.tap(find.text('Start'));
    await run(tester, 8000 + 10000);
    expect(find.text('Left side'), findsOneWidget);
    await tester.tap(find.text('Next side'));
    await run(tester, 3000 + 7000);
    expect(find.text('Right side'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(
      lines(written.single),
      lines(Commands.quickLog(demo, sidePlank, 1, 10, null, now, right: 7)),
    );
  });

  testWidgets('Cancel stops the timer, lets the screen go and logs '
      'nothing', (tester) async {
    final written = <List<Event>>[];
    final coach = HomeCoach();
    final screen = screenCalls(tester);
    await pumpHome(tester, written, coach: coach);
    await openTimer(tester, sidePlank);
    await tester.tap(find.text('Start'));
    await run(tester, 8000 + 5000);
    await tester.tap(find.text('Cancel'));
    final heard = coach.played.length;
    await run(tester, 60000);
    await tester.pumpAndSettle();
    expect(written, isEmpty);
    expect(coach.played, hasLength(heard));
    expect(coach.hushed, greaterThan(0));
    expect(find.text('Start'), findsNothing);
    expect(find.text('Timer'), findsOneWidget);
    expect(screen, [('keepOn', true), ('keepOn', false)]);
  });

  testWidgets('Stop on a two-sided hold logs the seconds held so far', (
    tester,
  ) async {
    final held = <(int, int?)>[];
    await tester.pumpWidget(
      WidgetsApp(
        color: Palettes.darkBlue.accent,
        builder: (context, _) => RepsilonTheme(
          palette: Palettes.darkBlue,
          child: HoldTimer(
            name: 'Plank',
            seconds: 30,
            oneSided: false,
            coach: HomeCoach.new,
            running: true,
            onCancel: () {},
            onHeld: (l, r) => held.add((l, r)),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await run(tester, 8000 + 12000);
    expect(find.text('Stop'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(held, [(12, null)]);
  });

  testWidgets('a timer leaving mid-hold lets the screen go, and never '
      'touches the gym pass’s brightness', (tester) async {
    final screen = screenCalls(tester);
    await brighten(true);
    await tester.pumpWidget(
      WidgetsApp(
        color: Palettes.darkBlue.accent,
        builder: (context, _) => RepsilonTheme(
          palette: Palettes.darkBlue,
          child: HoldTimer(
            name: 'Plank',
            seconds: 30,
            oneSided: false,
            coach: HomeCoach.new,
            running: true,
            onCancel: () {},
            onHeld: (_, _) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await run(tester, 10000);
    await tester.pumpWidget(const SizedBox());
    expect(screen, [('bright', true), ('keepOn', true), ('keepOn', false)]);
  });
}
