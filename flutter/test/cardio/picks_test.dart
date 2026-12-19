import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart';

import 'cardio_test.dart' show open, tapText;
import 'fixtures.dart';

/// Rowing three times, 20, 40 and 25 minutes, long ago; Running and Cycling
/// once each since.
final rowed = <Event>[
  session(
    'r1',
    'rowing_machine',
    'Rowing machine',
    at(today.minusDays(40), 7, 0),
    20,
  ),
  session(
    'r2',
    'rowing_machine',
    'Rowing machine',
    at(today.minusDays(39), 7, 0),
    40,
  ),
  session(
    'r3',
    'rowing_machine',
    'Rowing machine',
    at(today.minusDays(38), 7, 0),
    25,
  ),
  session('c1', 'cycling', 'Cycling', at(today.minusDays(20), 7, 0), 60),
  session('u1', 'running', 'Running', at(today.minusDays(10), 7, 0), 30),
];

List<String> names(WidgetTester tester, String header) {
  final top = tester.getTopLeft(find.text(header)).dy;
  return [
    for (final e in find.byType(GroupRow).evaluate())
      if (tester.getTopLeft(find.byWidget(e.widget)).dy > top)
        for (final t in tester.widgetList<Txt>(
          find.descendant(
            of: find.byWidget(e.widget),
            matching: find.byType(Txt),
          ),
        ))
          if (!t.text.startsWith('Usually')) t.text,
  ];
}

void main() {
  testWidgets('cardio.picks: activities rank by sessions, the usual length '
      'shows beside one done three times, and a past session starts at it', (
    tester,
  ) async {
    await open(tester, seed: rowed);
    expect(names(tester, 'Quick start').take(3), [
      'Rowing machine',
      'Running',
      'Cycling',
    ]);
    expect(find.widgetWithText(Tag, 'Usually 25 min'), findsOneWidget);
    await tapText(tester, 'Log past session');
    expect(names(tester, 'Recent').take(3), [
      'Rowing machine',
      'Running',
      'Cycling',
    ]);
    expect(find.widgetWithText(Tag, 'Usually 25 min'), findsNWidgets(2));
    await tester.tap(find.text('Rowing machine').at(1));
    await tester.pumpAndSettle();
    expect(find.text('25:00'), findsOneWidget);
  });

  testWidgets('cardio.picks: under three sessions, no tag and 30 minutes', (
    tester,
  ) async {
    await open(tester, seed: rowed.skip(1).toList());
    expect(find.byType(Tag), findsNothing);
    await tapText(tester, 'Log past session');
    await tester.tap(find.text('Rowing machine').at(1));
    await tester.pumpAndSettle();
    expect(find.text('30:00'), findsOneWidget);
  });
}
