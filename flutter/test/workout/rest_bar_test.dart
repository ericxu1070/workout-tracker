import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';

import 'harness.dart';

void main() {
  test('the rest label names the exercise as every other place writes it', () {
    final squat = Exercise(
      'squat',
      'Squat',
      Tier.t1,
      Schemes.of(Tier.t1).first,
      190,
    );
    expect(restLabel(squat, 1), 'Rest after Squat set 1');
    expect(
      restLabel(squat, squat.scheme.sets),
      'Rest after Squat last\u00a0set',
    );
  });

  testWidgets('the rest bar counts down the time left, and goes at zero', (
    tester,
  ) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    h.prefs
      ..restEndMillis = (h.clock.epochSecond + 180) * 1000
      ..restTotalSec = 180
      ..restLabel = 'Rest after Squat set 1';
    await open(tester, h);
    Finder left(String text) => find.descendant(
      of: find.byType(RestBar),
      matching: find.textContaining(text, findRichText: true),
    );
    expect(left('3:00'), findsOneWidget);
    h.wait(61);
    await tester.pump(const Duration(seconds: 1));
    expect(left('1:59'), findsOneWidget);
    h.wait(119);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(RestBar), findsNothing);
    await close(tester);
  });
}
