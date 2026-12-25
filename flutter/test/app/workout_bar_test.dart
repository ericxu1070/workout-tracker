import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/workout_bar.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/theme.dart';

import '../workout/harness.dart';

void main() {
  testWidgets('the workout bar draws a frame only when its text changed, each '
      'second of a rest, and at once when the app comes back', (tester) async {
    final host = gzclp();
    host.seed([
      SessionStart(
        sessionId: 's',
        program: host.state.programId,
        day: host.state.nextDay.id,
      ),
    ]);
    expect(host.state.active, isNotNull);
    var frames = 0;
    tester.binding.addPersistentFrameCallback((_) => frames++);
    Future<int> seconds(int n) async {
      final before = frames;
      for (var i = 0; i < n; i++) {
        host.wait(1);
        await tester.pump(const Duration(seconds: 1));
      }
      return frames - before;
    }

    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        builder: (_, _) => RepsilonTheme(
          palette: Palettes.of(true, Tint.iris),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: WorkoutBar(
              state: host.state,
              prefs: host.prefs,
              now: () => host.clock,
              onOpen: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await seconds(1);
    expect(find.text('<1 min'), findsOneWidget);
    expect(await seconds(28), 0);
    expect(await seconds(1), 1);
    expect(find.text('1 min'), findsOneWidget);
    expect(await seconds(59), 0);

    host.prefs
      ..restEndMillis = (host.clock.epochSecond + 90) * 1000
      ..restTotalSec = 90;
    await seconds(1);
    await tester.pumpAndSettle();
    expect(find.text('1:29'), findsOneWidget);
    expect(await seconds(20), 20);
    expect(find.text('1:09'), findsOneWidget);

    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    host.wait(40);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(find.text('0:29'), findsOneWidget);
  });
}
