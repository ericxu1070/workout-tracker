import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/ui/components.dart';

import 'fixtures.dart';

void main() {
  final seen = <int>[];
  int picked(WidgetTester t) => t
      .widgetList<Segmented>(find.byType(Segmented))
      .firstWhere((s) => s.options.contains('Month'))
      .selected;

  Future<void> show(WidgetTester t) async {
    final r = recorder();
    surface(t, 360, 800);
    await t.pumpWidget(
      app(
        Live(
          r,
          (s) => HistoryScreen(
            state: s,
            now: () => now,
            apply: r.apply,
            pickTime: FakePick(null).call,
            onOpen: (_) {},
            onExercise: (_) {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String view) =>
      t.tapAt(t.getCenter(find.text(view).first));

  testWidgets('from Week to All, and back, the switch never stops on Month', (
    t,
  ) async {
    await show(t);
    for (final (view, at) in [('All', 2), ('Week', 0)]) {
      await tap(t, view);
      seen.clear();
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 10));
        seen.add(picked(t));
      }
      expect(seen.toSet(), {at});
    }
  });

  testWidgets('pages stopped by a finger on their way name the page they '
      'stop at, and a swipe still switches', (t) async {
    await show(t);
    await tap(t, 'All');
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    final page = find.byType(PageView);
    final g = await t.startGesture(t.getCenter(page));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(60, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await t.pumpAndSettle();
    expect(picked(t), 0);
    expect(find.text('This week'), findsOneWidget);
    await t.fling(page, const Offset(-200, 0), 1000);
    await t.pumpAndSettle();
    expect(picked(t), 1);
  });

  testWidgets('with animations off a view shows at once', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await show(t);
    await tap(t, 'All');
    await t.pump();
    await t.pump();
    expect(picked(t), 2);
    expect(find.text('Search workouts'), findsOneWidget);
    await t.pumpAndSettle();
  });
}
