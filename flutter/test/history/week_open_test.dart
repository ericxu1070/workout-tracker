import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:repsilon/history/week_view.dart';
import 'package:repsilon/log/commands.dart';

import '../workout/harness.dart';

void main() {
  testWidgets('the Week counts the open workout\'s logged sets, as Home '
      'does', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    h.wait(120);
    h.seed(
      Commands.logSet(h.state, ex, 1, 3, ex.weight!, h.clock, h.restTargets),
    );
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      page(
        h,
        (_) => WeekView(
          state: h.state,
          meals: const [],
          monday: h.clock.date.monday,
          today: h.clock.date,
          onWeek: (_) {},
          onExercise: (_) {},
          onDay: (_) {},
        ),
      ),
    );
    await tester.pump();
    expect(
      find.text('Nothing logged this week', findRichText: true),
      findsNothing,
    );
    expect(find.text('1 workout', findRichText: true), findsOneWidget);
    expect(h.state.active, isNotNull);
  });
}
