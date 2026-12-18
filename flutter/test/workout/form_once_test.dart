import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/settings/prefs.dart' hide Mode, Tint, Theme;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';

import '../onboarding/harness.dart';

Future<Rig> workout(
  WidgetTester tester,
  String? level, {
  Set<String> seen = const {},
}) async {
  final store = MemoryStore();
  Prefs(store)
    ..level = level
    ..formSeen = seen;
  final rig = Rig(log: started(), prefStore: store);
  await launch(tester, rig);
  await tapText(tester, 'Start workout');
  expect(find.byType(WorkoutFlow), findsOneWidget);
  await tapText(tester, 'Start or log');
  await tapText(tester, 'Start workout');
  await tapText(tester, 'Save and continue');
  expect(find.byType(SessionScreen), findsOneWidget);
  return rig;
}

void main() {
  testWidgets('workout.form-once: a noob\'s workout opens the next lift\'s '
      'form once, remembers it per lift, and Hide form keeps it closed '
      '(Eric 2026-12-17)', (tester) async {
    final rig = await workout(tester, 'noob');
    expect(find.text('Hide form'), findsOneWidget);
    expect(find.byType(FormView), findsOneWidget);
    expect(rig.prefs.formSeen, {'squat'});

    await tapText(tester, 'Hide form');
    await tester.pump();
    await settle(tester);
    expect(find.text('Hide form'), findsNothing);
    expect(find.byType(FormView), findsNothing);
    expect(rig.prefs.formSeen, {'squat'});
  });

  testWidgets('workout.form-once: a lift whose form has opened before stays '
      'closed', (tester) async {
    await workout(tester, 'noob', seen: {'squat'});
    expect(find.text('Hide form'), findsNothing);
    expect(find.byType(FormView), findsNothing);
  });

  for (final level in ['regular', 'hacker', null]) {
    testWidgets('workout.form-once: level $level gets no form opened', (
      tester,
    ) async {
      final rig = await workout(tester, level);
      expect(find.text('Hide form'), findsNothing);
      expect(rig.prefs.formSeen, isEmpty);
    });
  }
}
