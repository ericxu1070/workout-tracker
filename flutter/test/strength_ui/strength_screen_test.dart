import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/exercises/standing.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/standing.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/strength_ui/rated.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';

import '../account/account_cases_test.dart' show fold;
import '../social/people.dart';
import '../stretch_ui/harness.dart';
import '../number_input.dart';

const day = Day(2026, 11, 30);
final calls = <Object?>[];

Widget strength(AppState state, {int? birthYear, bool female = false}) =>
    StrengthScreen(
      state: state,
      female: female,
      birthYear: birthYear,
      today: day,
      onBack: () => calls.add('back'),
      onBirthYear: calls.add,
      onOpen: (id) => calls.add('open $id'),
    );

Future<void> show(WidgetTester tester, Widget child) async {
  calls.clear();
  surface(tester, 360, 800);
  await tester.pumpWidget(app(child));
  await whole(tester);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

final marked = fold([
  for (final l in liftingLines)
    l.contains('"exercise":"deadlift"') && l.contains('"actual_reps":1,')
        ? l.replaceFirst('"amrap":false', '"amrap":false,"max_attempt":true')
        : l,
]);

void main() {
  final peer = marked.peer(false, null, day)!;
  final rated = ratedLifts(marked);
  final lifts = {for (final e in rated.entries) e.key: e.value.lb};

  testWidgets(
    'strength.screen: the total, the lifts, and who you are compared as',
    (tester) async {
      await show(tester, strength(marked));
      final total = overall(lifts, peer)!;
      expect(
        find.text(
          'Total ${total.lb} lb, more than ${total.rank}% of ${describe(peer, '\u00a0')}',
        ),
        findsOneWidget,
      );
      expect(find.text('${ordinal(total.rank)} percentile'), findsOneWidget);
      for (final l in NormLift.lifts) {
        expect(find.text(l.label), findsOneWidget);
        expect(find.text(rated[l]!.what), findsOneWidget);
        expect(
          find.text(ordinal(standing(l, lifts[l]!, peer).rank)),
          findsOneWidget,
        );
      }
      expect(find.text('Male'), findsOneWidget);
      expect(find.text('${tenths(peer.bodyLb)} lb'), findsOneWidget);
      expect(
        find.text(
          'Body weight is your 7-day average; height is not used. Change gender in Settings, Appearance.',
        ),
        findsNothing,
      );
      expect(find.text(normsSource()), findsOneWidget);
      await tap(tester, find.text(NormLift.lifts.first.label));
      expect(calls, ['open ${NormLift.lifts.first.id}']);

      await show(tester, strength(lifting));
      expect(find.text('No total yet'), findsOneWidget);
      expect(
        find.text('Mark a single as Max attempt (or RPE 10) to count it'),
        findsOneWidget,
      );
      expect(find.text('No tested max yet'), findsOneWidget);
      expect(find.text('Not logged yet'), findsNothing);
      await tap(tester, find.text('Deadlift'));
      expect(calls, isEmpty);

      await show(
        tester,
        strength(
          fold([
            for (final l in liftingLines)
              if (!l.contains('"deadlift"')) l,
          ]),
        ),
      );
      expect(find.text('No total yet'), findsOneWidget);
      expect(find.text('Log deadlift to rank your total'), findsOneWidget);
      expect(find.text('Not logged yet'), findsOneWidget);
      expect(find.text('No tested max yet'), findsNothing);
      await tap(tester, find.text('Deadlift'));
      expect(calls, isEmpty);

      await show(tester, strength(AppState.fold(const [])));
      expect(find.text('No body weight yet'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      expect(
        find.text(
          'Log your body weight with the + in the tab bar to see percentiles.',
        ),
        findsNothing,
      );
      expect(find.text('Log weight'), findsNothing);
    },
  );

  testWidgets('strength.birth-year: turns within 13 to 90 years, and Clear', (
    tester,
  ) async {
    await show(tester, strength(lifting));
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Clear birth year'), findsNothing);
    await turnNumber(tester, 'Birth year', -1);
    expect(calls, [1995]);

    await show(tester, strength(lifting, birthYear: 1990));
    expect(find.text('1990'), findsOneWidget);
    await turnNumber(tester, 'Birth year', -1);
    await show(tester, strength(lifting, birthYear: 1990));
    await turnNumber(tester, 'Birth year', 1);
    expect(calls, [1991]);
    await tap(tester, find.text('Clear birth year'));
    expect(calls, [1991, null]);

    await show(tester, strength(lifting, birthYear: 1936));
    await turnNumber(tester, 'Birth year', -1);
    expect(calls, isEmpty);
    await show(tester, strength(lifting, birthYear: 2013));
    await turnNumber(tester, 'Birth year', 1);
    expect(calls, isEmpty);
  });

  testWidgets('lift.percentile-view: the standing, its curve, and Strength', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final lift = NormLift.lifts.first;
    Widget view(Peer? peer) => LiftStanding(
      lift: lift,
      rated: rated[lift]!,
      peer: peer,
      onStrength: () => calls.add('strength'),
    );
    await show(tester, view(peer));
    final s = standing(lift, rated[lift]!.lb, peer);
    expect(find.text('${ordinal(s.rank)} percentile'), findsOneWidget);
    expect(
      find.text(
        '${rated[lift]!.what}, more than ${s.rank}% of ${describe(peer, '\u00a0')}',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Set your birth year, and see all three lifts'),
      findsNothing,
    );
    final norm = Norms.of(false, lift);
    final median = (norm.liftAt(0.5, peer) / Norms.kgPerLb).round();
    final curve = find.bySemanticsLabel(RegExp('^${lift.label} among'));
    expect(
      tester.getSemantics(curve).label,
      '${lift.label} among ${describe(peer)}: median $median lb, you ${s.lb} lb, ${ordinal(s.rank)} percentile',
    );
    await tester.tapAt(tester.getRect(curve).centerLeft + const Offset(24, 0));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(curve).value, startsWith('1st percentile, '));
    expect(tester.getSemantics(curve).value, endsWith('× body weight'));
    await tester.pumpWidget(app(view(marked.peer(false, 1990, day))));
    expect(tester.getSemantics(curve).value, isEmpty);
    await tap(tester, find.text('Strength'));
    expect(calls, ['strength']);

    await show(tester, view(lifting.peer(false, 1990, day)));
    expect(find.text('All three lifts and your total'), findsNothing);

    await show(tester, view(null));
    expect(
      find.text(
        'Log your body weight with the + in the tab bar to see percentiles.',
      ),
      findsNothing,
    );
    expect(find.text('Log weight'), findsNothing);
    handle.dispose();
  });

  testWidgets('strength.screen: weigh-ins of 180.1 and 180.2 lb compare at '
      'their exact 180.15, shown as 180.2 lb', (tester) async {
    String weighIn(int seq, String day, String lb) =>
        '{"v":2,"seq":$seq,"ts":"${day}T07:05:00-08:00","type":"body_weight",'
        '"entry_id":"w$seq","at":"${day}T07:05:00-08:00","weight":$lb}';
    await show(
      tester,
      strength(
        fold([
          weighIn(1, '2026-11-28', '180.1'),
          weighIn(2, '2026-11-29', '180.2'),
        ]),
      ),
    );
    expect(find.text('180.2 lb'), findsOneWidget);
  });
}
