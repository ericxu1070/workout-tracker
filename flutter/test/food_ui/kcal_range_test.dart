import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart';

import '../stretch_ui/harness.dart' show app;
import '../workout/harness.dart' show field, turn;
import 'fixtures.dart';

void main() {
  testWidgets('Low turned past High takes High along, and Save saves what '
      'shows', (tester) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 2400);
    addTearDown(tester.view.reset);
    final kit = Kit().seeded();
    final log = Recorder(() => now, foodSeed);
    await tester.pumpWidget(app(Overlay.wrap(child: food(kit, log))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Chicken salad'), 200);
    await tester.tap(find.text('Chicken salad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    int shown(String l) =>
        int.parse(tester.widget<NumberField>(field('$l kcal')).value);
    expect((shown('Low'), shown('High')), (450, 620));
    await turn(tester, 'Low kcal', 8);
    expect((shown('Low'), shown('High')), (650, 651));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = log.calls.expand((c) => c).whereType<FoodEstimate>().last;
    expect((saved.kcalLow, saved.kcalHigh), (650, 651));
  });
}
