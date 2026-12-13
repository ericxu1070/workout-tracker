import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';

import 'harness.dart';

final looks = [
  ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
  ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
  ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
  ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
];

Future<void> shot(WidgetTester tester, String name) => expectLater(
  find.byType(WorkoutFlow),
  matchesGoldenFile('goldens/$name.png'),
);

void main() {
  for (final (look, palette, width, scale) in looks) {
    Future<void> show(WidgetTester tester, Host h) async {
      shadows();
      await open(tester, h, width: width, scale: scale, palette: palette);
    }

    testWidgets('start menu $look', (tester) async {
      final h = gzclp();
      await show(tester, h);
      await tapText(tester, 'Start or log');
      await shot(tester, 'start-menu-$look');
      await close(tester);
    });

    testWidgets('in progress $look', (tester) async {
      final h = gzclp();
      h.seed(Commands.start(h.state, h.clock));
      await show(tester, h);
      for (final i in [1, 2]) {
        h.wait(60);
        await tapWrite(tester, 'Log Squat set $i');
      }
      h.wait(75);
      await tester.pump(const Duration(seconds: 1));
      await whole(tester, width);
      await shot(tester, 'in-progress-$look');
      await close(tester);
    });

    testWidgets('top sets $look', (tester) async {
      final h = gzclp();
      h.seed(Commands.startTop(h.state, h.clock));
      await show(tester, h);
      h.wait(600);
      await tapWrite(tester, 'Log Squat top set');
      await tester.pump(const Duration(seconds: 1));
      await whole(tester, width);
      await shot(tester, 'top-sets-$look');
      await close(tester);
    });

    testWidgets('how long $look', (tester) async {
      final h = gzclp();
      h.seed(Commands.startTop(h.state, h.clock));
      await show(tester, h);
      h.wait(600);
      await tapWrite(tester, 'Log Squat top set');
      await tapText(tester, 'Finish');
      await shot(tester, 'how-long-$look');
      await close(tester);
    });

    testWidgets('finish $look', (tester) async {
      final h = gzclp();
      h.seed([
        ProgressionEvent(
          exercise: 'squat',
          tier: 't1',
          kindId: ChangeKind.stageChange.id,
          fromWeight: 190,
          toWeight: 190,
          fromStage: Schemes.t1[1].label,
          toStage: Schemes.t1[2].label,
        ),
      ]);
      h.seed(Commands.start(h.state, h.clock));
      final squat = h.state.sessionExercises().first;
      for (var i = 1; i <= 9; i++) {
        h.wait(90);
        h.seed(
          Commands.logSet(
            h.state,
            squat,
            i,
            1,
            squat.weight!,
            h.clock,
            h.restTargets,
          ),
        );
      }
      await show(tester, h);
      await tapText(tester, 'End workout');
      await guard(tester);
      await tapText(tester, 'End workout', last: true);
      await shot(tester, 'finish-$look');
      await close(tester);
    });
  }
}
