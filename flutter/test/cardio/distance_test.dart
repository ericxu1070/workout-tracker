import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart';

import '../stretch_ui/harness.dart' show app;
import '../workout/harness.dart' show field, guard, turn;
import 'fixtures.dart';

void main() {
  testWidgets('a distance turned by tenths of a mile is the one saved', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 2400);
    addTearDown(tester.view.reset);
    final log = Recorder.timed(() => now, [
      (
        now.plusSeconds(-1800),
        const CardioStart(entryId: 'c9', activity: 'running', name: 'Running'),
      ),
    ]);
    await tester.pumpWidget(app(cardio(log)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Stop cardio'));
    await tester.pump(const Duration(milliseconds: 600));
    await turn(tester, 'Distance in mi', 5);
    expect(tester.widget<NumberField>(field('Distance in mi')).value, '0.5');
    await guard(tester);
    await tester.tap(find.text('Save cardio'));
    await tester.pump(const Duration(milliseconds: 600));
    final saved = log.calls.expand((c) => c).whereType<CardioLogged>().single;
    expect(saved.distanceM, 805);
    await tester.pumpWidget(const SizedBox());
  });
}
