import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

import '../history/fixtures.dart';
import 'exercises_test.dart' show bodyWeightOf, show;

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
}
