import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/water/water_screen.dart';

import '../food_ui/usual_fixtures.dart' show usualHistory;
import 'harness.dart';

Host _host({bool history = true}) {
  final host = Host(
    build: [...fixture(), if (history) (_) => usualHistory(monday.date)],
  );
  host.model.changeSettings(
    (p) => p
      ..mealReminder = true
      ..waterReminder = true,
  );
  return host;
}

Future<void> _page(WidgetTester tester, Host host, SettingsPage p) =>
    open(tester, host, (c, nav) => nav.page(c, p), height: 2000);

Finder _tag(String text) =>
    find.descendant(of: find.byType(Tag), matching: find.text(text));

void main() {
  testWidgets('Reminders shows the usual meal and water times, and one set '
      'by hand replaces its tag and its reminders', (tester) async {
    final host = _host();
    await _page(tester, host, SettingsPage.reminders);
    expect(_tag('Usually 8:10 AM'), findsOneWidget);
    expect(_tag('Usually 12:30 PM'), findsOneWidget);
    expect(_tag('Usually 7:10 PM'), findsOneWidget);
    expect(_tag('Usually 7:30 AM'), findsOneWidget);
    expect(_tag('Usually 9:30 PM'), findsOneWidget);
    host.picked = 7 * 60 + 15;
    await tapText(tester, 'Breakfast');
    expect(host.model.prefs.mealMinutes('breakfast'), 7 * 60 + 15);
    expect(_tag('Usually 8:10 AM'), findsNothing);
    expect(find.text('7:15 AM'), findsOneWidget);
    await tester.pump();
    expect(
      host.alarms.reminders[HabitKind.meal]!.where((t) => t.hour == 7),
      everyElement(predicate<DateTime>((t) => t.minute == 35)),
    );
    host.picked = 22 * 60;
    await tapText(tester, 'Water until');
    expect(host.model.prefs.waterUntilMinutes, 22 * 60);
    expect(_tag('Usually 9:30 PM'), findsNothing);
    expect(_tag('Usually 7:30 AM'), findsOneWidget);
  });

  testWidgets('with no history the rows show the fixed times, untagged', (
    tester,
  ) async {
    final host = _host(history: false);
    await _page(tester, host, SettingsPage.reminders);
    expect(find.byType(Tag), findsNothing);
    for (final t in ['8:00 AM', '12:30 PM', '6:30 PM', '9:00 PM']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('7:00 AM'), findsNWidgets(2));
  });

  testWidgets('a reminder off hides its times', (tester) async {
    final host = _host();
    host.model.changeSettings(
      (p) => p
        ..mealReminder = false
        ..waterReminder = false,
    );
    await _page(tester, host, SettingsPage.reminders);
    expect(find.text('Breakfast'), findsNothing);
    expect(find.text('Water from'), findsNothing);
  });

  testWidgets('Goals shows the usual cup, and a step sets it by hand', (
    tester,
  ) async {
    final host = _host();
    await _page(tester, host, SettingsPage.goals);
    expect(_tag('Usually 500 ml'), findsOneWidget);
    expect(find.text('500 ml'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Larger cup'));
    await settle(tester);
    expect(host.model.prefs.waterCupSetMl, 550);
    expect(find.text('550 ml'), findsOneWidget);
    expect(find.byType(Tag), findsNothing);
  });

  testWidgets('Home\'s Water opens with the usual cup and pace hours', (
    tester,
  ) async {
    final host = _host();
    await open(tester, host, (c, nav) => host.pages.water(c));
    final screen = tester.widget<WaterScreen>(find.byType(WaterScreen));
    expect(
      (screen.cupMl, screen.cupUsual, screen.wakeSec, screen.activeHours),
      (500, true, 7 * 3600 + 30 * 60, 14),
    );
    host.model.changeSettings((p) => p.waterCupMl = 300);
    await open(tester, host, (c, nav) => host.pages.water(c));
    final set = tester.widget<WaterScreen>(find.byType(WaterScreen).last);
    expect((set.cupMl, set.cupUsual), (300, false));
  });

  testWidgets('Food\'s Water logs on the day Food shows, takes a new goal and '
      'goes back to Food', (tester) async {
    final host = _host(history: false);
    await open(tester, host, (c, nav) => host.pages.food(c));
    await tapLabel(tester, 'Day before');
    await tapText(tester, '0 / 2,500 ml');
    expect(find.byType(WaterScreen), findsOneWidget);
    await tapText(tester, 'Log 250 ml');
    host.model.changeSettings((p) => p.waterGoalOverrideMl = 3000);
    await settle(tester);
    expect(find.text('250 / 3,000 ml'), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(find.byType(WaterScreen), findsNothing);
    expect(find.byType(FoodScreen), findsOneWidget);
    expect(find.text('250 / 3,000 ml'), findsOneWidget);
  });
}
