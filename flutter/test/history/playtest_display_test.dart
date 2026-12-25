import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/library.dart' show FigureRow;
import 'package:repsilon/history/history_math.dart'
    show lbTenths, minutesChange;
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/cardio_kcal.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/day_mix.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/week.dart';
import 'package:repsilon/ui/format.dart';
import 'package:repsilon/ui/sheets.dart';

import '../exercises/exercises_test.dart'
    show exercisesOf, liftOf, show, tapSegment;
import 'fixtures.dart';
import 'history_test.dart' show showHistory;

const nb = ' ';

final _monday = now.date.monday;

AppState _fold(List<(Stamp, Event)> events) => AppState.fold([
  for (final (i, (ts, e)) in events.indexed) Entry(i + 1, ts, e),
]);

/// [base] with each of [taps] written at its time by the command it names,
/// against the log as it stood, in time order.
List<(Stamp, Event)> tapped(
  List<(Stamp, Event)> base,
  List<(Stamp, List<Event> Function(AppState))> taps,
) {
  final out = [...base];
  for (final (at, tap) in taps) {
    out.addAll([for (final e in tap(_fold(out))) (at, e)]);
  }
  return out..sort((a, b) => a.$1.compareTo(b.$1));
}

(Stamp, List<Event> Function(AppState)) quick(
  Stamp at,
  String name,
  int sets,
  int reps, {
  int weight = 0,
  int? right,
}) => (
  at,
  (s) => Commands.quickLog(s, name, sets, reps, weight, at, right: right),
);

(Stamp, List<Event> Function(AppState)) weighIn(Stamp at, double lb) =>
    (at, (s) => Commands.logBodyWeight(s, null, at, lb));

/// A workout of [sec] seconds with one squat set, started at [at].
List<(Stamp, Event)> workout(String id, Stamp at, int sec) {
  final day = Programs.of(Programs.gzclp).days.first.id;
  return [
    (at, SessionStart(sessionId: id, program: Programs.gzclp, day: day)),
    (
      at.plusSeconds(60),
      SetLogged(
        sessionId: id,
        exercise: 'squat',
        tier: 't1',
        stage: '5x3',
        setIndex: 1,
        targetReps: 3,
        actualReps: 3,
        targetWeight: 225,
        weight: 225,
        amrap: false,
      ),
    ),
    (
      at.plusSeconds(sec),
      SessionEnd(
        sessionId: id,
        program: Programs.gzclp,
        day: day,
        startedAt: at.format(),
        durationSec: sec,
      ),
    ),
  ];
}

Finder rowOf(String id) =>
    find.byWidgetPredicate((w) => w is FigureRow && w.id == id);

List<String> textsIn(Finder f) => [
  for (final e
      in find.descendant(of: f, matching: find.byType(RichText)).evaluate())
    (e.widget as RichText).text.toPlainText(),
];

void main() {
  group('finding 1: a date in another year says its year', () {
    testWidgets('a hold logged last December, later in the year than '
        'today, shows its year on Exercises', (tester) async {
      final r = recorder(
        tapped(seed(), [
          quick(at(Day(2029, 12, 21), 11), 'Side plank', 2, 30, right: 25),
        ]),
      );
      await show(tester, exercisesOf(r));
      await tester.scrollUntilVisible(
        rowOf('side_plank'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        textsIn(rowOf('side_plank')).join(' | '),
        contains('Dec${nb}21,${nb}2029'),
      );
    });
  });

  group('finding 2: the week counts what its dots show', () {
    testWidgets('a quick log that draws a lifting dot is counted beside the '
        'workouts', (tester) async {
      final r = recorder();
      final w = r.state.week(_monday);
      final oneOffs = r.state.oneOffs.values
          .where((o) => o.startedAt.toLocalDate().monday == _monday)
          .length;
      expect(oneOffs, 1);
      await showHistory(tester, r);
      expect(find.text('${w.workouts} workouts · 1 quick log'), findsOneWidget);
    });

    testWidgets('a day with only a stretch opens what was logged on it', (
      tester,
    ) async {
      final base = seed();
      final s = _fold(base);
      final logged = {for (final b in s.bouts()) b.day};
      final day = [
        for (
          var d = now.date.minusDays(1);
          d.month == now.date.month;
          d = d.minusDays(1)
        )
          if (!logged.contains(d)) d,
      ].first;
      final stretched = at(day, 21);
      final r = recorder([
        ...base,
        (
          stretched,
          StretchLogged(
            id: 'st1',
            at: stretched.format(),
            routine: 'desk-reset',
            durationSec: 600,
            moves: const ['neck_side_tilt'],
          ),
        ),
      ]);
      await showHistory(tester, r, view: 'Month');
      await tester.tap(
        find.bySemanticsLabel(RegExp('Stretching 10 min on Mar.${day.day}\$')),
      );
      await tester.pumpAndSettle();
      final sheet = find.byWidgetPredicate((w) => w is Sheet && w.visible);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.textContaining('10 min')),
        findsWidgets,
      );
    });
  });

  group('finding 5: no "0 ×" or "0 lb" for a bodyweight or hold move', () {
    List<(Stamp, Event)> home() => tapped(seed(), [
      weighIn(at(_monday.minusDays(6), 7), 180),
      quick(at(_monday.minusDays(6), 11), 'Plank', 3, 57),
      quick(at(_monday.minusDays(6), 11, 10), 'Bodyweight squat', 3, 20),
      weighIn(at(_monday, 7), 178),
      quick(at(_monday, 11), 'Plank', 3, 57),
      quick(at(_monday, 11, 10), 'Bodyweight squat', 3, 20),
      quick(at(_monday, 11, 20), 'Single-leg calf raise', 3, 15, right: 14),
    ]);

    testWidgets('Week compares holds by seconds, bodyweight moves by reps, '
        'and names an estimated 1RM change', (tester) async {
      await showHistory(tester, recorder(home()));
      final lines = [
        for (final e in find.byType(RichText).evaluate())
          (e.widget as RichText).text.toPlainText(),
      ];
      expect(lines.where((l) => RegExp(r'(^|[^\d.])0 ×').hasMatch(l)), isEmpty);
      expect(lines, contains('57${nb}s vs 57${nb}s, Mar${nb}5'));
      expect(lines, contains('±0${nb}s'));
      expect(lines, contains('20${nb}reps vs 20${nb}reps, Mar${nb}5'));
      expect(lines, contains('±0${nb}reps'));
      expect(
        lines.where((l) => RegExp('^[+−±]\\d+${nb}lb\$').hasMatch(l)),
        isEmpty,
      );
      expect(
        lines.where((l) => l.endsWith('${nb}lb est.${nb}1RM')),
        isNotEmpty,
      );
    });

    testWidgets('Exercises shows a move done with no weight by its reps', (
      tester,
    ) async {
      await show(tester, exercisesOf(recorder(home())));
      for (final id in ['single_leg_calf_raise', 'plank', 'bodyweight_squat']) {
        await tester.scrollUntilVisible(
          rowOf(id),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        final texts = textsIn(rowOf(id));
        expect(
          texts.where((t) => RegExp(r'(^|[^\d.])0 lb').hasMatch(t)),
          isEmpty,
          reason: id,
        );
        expect(
          texts.where((t) => RegExp(r'(^|[^\d.])0 ×').hasMatch(t)),
          isEmpty,
          reason: id,
        );
      }
    });

    for (final id in ['plank', 'bodyweight_squat', 'single_leg_calf_raise']) {
      testWidgets('$id\'s page says no weight it was not lifted with', (
        tester,
      ) async {
        await show(tester, liftOf(recorder(home()), id));
        final lines = [
          for (final e in find.byType(RichText).evaluate())
            (e.widget as RichText).text.toPlainText(),
        ];
        expect(
          lines.where((l) => RegExp(r'(^|[^\d.])0 lb').hasMatch(l)),
          isEmpty,
        );
        expect(
          lines.where((l) => RegExp(r'(^|[^\d.])0 ×').hasMatch(l)),
          isEmpty,
        );
      });
    }
  });

  group('finding 6: one body weight, the 7-day average', () {
    testWidgets('Per body weight divides by the average, and says so', (
      tester,
    ) async {
      final r = recorder(
        tapped(seed(), [
          weighIn(at(now.date.minusDays(2), 6), 190),
          weighIn(at(now.date.minusDays(1), 6), 170),
        ]),
      );
      final squat = r.state.exerciseLogs().firstWhere((l) => l.id == 'squat');
      final last = squat.bests.last.at.toLocalDate();
      final average = sevenDayAverage(r.state.dailyBodyWeight())
          .inEffect(last)!;
      await show(tester, liftOf(r, 'squat'));
      await tapSegment(tester, 'Per body weight');
      expect(
        find.textContaining('${lbTenths(average)} 7-day average'),
        findsOneWidget,
      );
    });
  });

  group('finding 6: the week and cardio use the 7-day average too', () {
    testWidgets('Week\'s body weight is the 7-day average, not the week\'s '
        'mean', (tester) async {
      final r = recorder(
        tapped(seed(), [
          weighIn(at(_monday.minusDays(3), 6), 200),
          weighIn(at(_monday, 6), 170),
          weighIn(at(now.date, 6), 180),
        ]),
      );
      final average = sevenDayAverage(r.state.dailyBodyWeight())
          .inEffect(now.date)!;
      expect(
        lbTenths(average),
        isNot(lbTenths(r.state.week(_monday).bodyWeight!)),
      );
      await showHistory(tester, r);
      expect(find.text(lbTenths(average)), findsOneWidget);
    });

    testWidgets('a cardio session\'s kcal use the 7-day average', (
      tester,
    ) async {
      final run = at(now.date, 7);
      final r = recorder(
        tapped(
          [
            ...seed(),
            (
              run,
              CardioLogged(
                entryId: 'c9',
                activity: 'running',
                name: 'Run',
                startedAt: run.format(),
                durationSec: 3600,
                distanceM: 10000,
              ),
            ),
          ],
          [
            weighIn(at(now.date.minusDays(2), 6), 250),
            weighIn(at(now.date, 6), 150),
          ],
        ),
      );
      final c = r.state.cardio['c9']!;
      final daily = r.state.dailyBodyWeight();
      final averaged = cardioKcalText([c], sevenDayAverage(daily))!;
      expect(averaged, isNot(cardioKcalText([c], daily)));
      await showHistory(tester, r, view: 'All');
      expect(find.textContaining(averaged), findsWidgets);
    });
  });

  group('finding 11: a week\'s change is the two shown totals apart', () {
    testWidgets('2 hr 45 min against 2 hr 44 min is +1 min', (tester) async {
      final r = recorder([
        ...seed().where((e) => e.$1.date.isBefore(_monday.minusDays(7))),
        ...workout('a', at(_monday.minusDays(7), 18), 9850),
        ...workout('b', at(_monday, 18), 9870),
      ]);
      await showHistory(tester, r);
      expect(find.text('2 hr 45 min'), findsOneWidget);
      expect(find.text('+1 min vs same days last week'), findsOneWidget);
    });

    test('over every pair of totals to 4 hours, the change is the shown '
        'minutes apart', () {
      int shown(int sec) {
        final text = Fmt.minutes(sec);
        if (text == '<1 min') return 0;
        final hr = RegExp(r'(\d+) hr').firstMatch(text)?.group(1);
        final min = RegExp(r'(\d+) min').firstMatch(text)?.group(1);
        return int.parse(hr ?? '0') * 60 + int.parse(min ?? '0');
      }

      String signed(int m) => m == 0
          ? '±0 min'
          : '${m > 0 ? '+' : '−'}${Fmt.minutes(m.abs() * 60)}';
      for (var a = 0; a <= 4 * 3600; a += 7) {
        for (final b in [0, 29, 30, 89, 90, 9850, 9870, a + 20, a - 31]) {
          if (b < 0) continue;
          expect(
            minutesChange(a, b).replaceFirst(RegExp('^0 min\$'), '±0 min'),
            signed(shown(a) - shown(b)),
            reason: '$a against $b',
          );
        }
      }
    });
  });
}
