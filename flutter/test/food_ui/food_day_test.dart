import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/history/week_view.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

import '../home/harness.dart' as home;
import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';

void main() {
  final late = at(today, 1, 30);
  final monday = today.monday;
  final mondayLate = at(monday, 1, 30);

  testWidgets('a 01:30 meal is the day before on Food, Home and History', (
    tester,
  ) async {
    final kit = Kit()..meal(late, 0x6aa84f);
    surface(tester, 360, 1600);
    await tester.pumpWidget(
      app(
        food(
          kit,
          Recorder(() => now, [
            FoodEstimate(
              meal: FoodLog.name(late),
              label: 'Toast',
              kcalLow: 150,
              kcalHigh: 220,
              confirmed: true,
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No meals yet today'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Day before'));
    await tester.pumpAndSettle();
    expect(find.text('Dinner · 150–220 kcal'), findsOneWidget);
    expect(find.text('1:30 AM · 150–220 kcal'), findsOneWidget);

    await home.pumpWhole(tester, home.home(AppState(), meals: [late]), 360);
    expect(find.text('No meals yet'), findsOneWidget);

    Future<void> week(Day m) async {
      await tester.pumpWidget(
        app(
          SingleChildScrollView(
            child: WeekView(
              state: AppState(),
              meals: [mondayLate],
              monday: m,
              today: today,
              onWeek: (_) {},
              onExercise: (_) {},
              onDay: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await week(monday);
    expect(find.text('Nothing logged this week'), findsOneWidget);
    await week(monday.minusDays(7));
    expect(find.text('Meals'), findsOneWidget);
  });
}
