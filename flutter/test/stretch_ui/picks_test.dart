import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/ui/celebration.dart';

import '../app/pages_test.dart' show back, now, seeded;
import '../workout/harness.dart' show tapText;
import 'harness.dart' show FakeCoach;

/// [seeded] with Limber 11 run [runs] times.
Future<AppModel> launch(WidgetTester tester, int runs) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1560);
  addTearDown(tester.view.reset);
  final s = Store(seeded());
  for (var i = 1; i <= runs; i++) {
    final at = now.minusDays(i);
    s.dispatch(
      at,
      (_) => [
        StretchLogged(
          id: 'st${at.epochSecond}',
          at: at.format(),
          routine: 'limber-11',
          durationSec: 600,
        ),
      ],
    );
  }
  final model = AppModel.memory(now, logLines(s.bytes));
  await tester.pumpWidget(
    Repsilon(
      model: model,
      coachOf: (_) => FakeCoach(),
      celebrations: Celebrations(CelebrationPrefs(MemoryStore())),
    ),
  );
  await tester.pump();
  return model;
}

StretchScreen screen(WidgetTester tester) =>
    tester.widget<StretchScreen>(find.byType(StretchScreen));

void main() {
  testWidgets('stretch.picks: Stretching opens on the routine run three '
      'times, marked as the one you run most; a Settings choice wins', (
    tester,
  ) async {
    final model = await launch(tester, 3);
    await tapText(tester, 'Stretching');
    expect(screen(tester).defaultId, 'limber-11');
    expect(screen(tester).usual, isTrue);
    expect(
      find.textContaining('You run this most', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Default', findRichText: true), findsNothing);
    await back(tester);

    model.changeSettings((p) => p.stretchRoutine = 'desk-reset');
    await tester.pump();
    await tapText(tester, 'Stretching');
    expect(screen(tester).defaultId, 'desk-reset');
    expect(screen(tester).usual, isFalse);
    expect(
      find.textContaining('You run this most', findRichText: true),
      findsNothing,
    );
  });

  testWidgets('stretch.picks: under three runs, After workout stays the '
      'default', (tester) async {
    await launch(tester, 2);
    await tapText(tester, 'Stretching');
    expect(screen(tester).defaultId, 'after_workout');
    expect(screen(tester).usual, isFalse);
  });
}
