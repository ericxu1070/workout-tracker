import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

import '../history/fixtures.dart';
import '../history/history_test.dart' show showHistory;
import 'exercises_test.dart' show bodyWeightOf, liftOf, show, tapSegment;

(Stamp, Event) _weighIn(int daysAgo, double lb) {
  final d = now.date.minusDays(daysAgo);
  return (
    Stamp(d, 7 * 3600, -8 * 3600),
    BodyWeightLogged(
      entryId: 'w$daysAgo',
      at: '${d}T07:00:00-08:00',
      weight: lb,
    ),
  );
}

List<(Stamp, Event)> _squat(int daysAgo, int lb) {
  final d = now.date.minusDays(daysAgo);
  final id = 's$daysAgo';
  const day = 'A1';
  return [
    (at(d, 18), SessionStart(sessionId: id, program: Programs.gzclp, day: day)),
    (
      at(d, 18, 5),
      SetLogged(
        sessionId: id,
        exercise: 'squat',
        tier: 't1',
        stage: '5x3',
        setIndex: 0,
        targetReps: 1,
        actualReps: 1,
        targetWeight: lb,
        weight: lb,
        amrap: false,
      ),
    ),
    (
      at(d, 19),
      SessionEnd(
        sessionId: id,
        program: Programs.gzclp,
        day: day,
        startedAt: at(d, 18).format(),
        durationSec: 3600,
      ),
    ),
  ];
}

void main() {
  testWidgets('body-weight.screen: 179.7 then 180.6 lb average 180.15, '
      'shown 180.2 and up 0.5 lb in the title and on the chart', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      bodyWeightOf(recorder([_weighIn(2, 179.7), _weighIn(1, 180.6)])),
    );
    expect(find.text('180.2 lb'), findsOneWidget);
    expect(find.textContaining('up 0.5 lb since'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Avg [^;]*180\.2 lb')), findsWidgets);
    handle.dispose();
  });

  testWidgets('history.week.body-meals: 170.0 and 170.1 lb after 170.2 the '
      'week before is down 0.15, shown 0.2', (tester) async {
    await showHistory(
      tester,
      recorder([_weighIn(9, 170.2), _weighIn(3, 170.0), _weighIn(2, 170.1)]),
    );
    expect(find.text('−0.2 lb vs same days last week'), findsOneWidget);
  });

  testWidgets('lift.relative-view: 150 then 162 lb at 160.0 lb body weight '
      'is up 0.075 per body weight, shown 0.08', (tester) async {
    await show(
      tester,
      liftOf(
        recorder([_weighIn(10, 160.0), ..._squat(9, 150), ..._squat(2, 162)]),
        'squat',
      ),
    );
    await tapSegment(tester, 'Per body weight');
    expect(find.textContaining('up 0.08 since'), findsOneWidget);
  });
}
