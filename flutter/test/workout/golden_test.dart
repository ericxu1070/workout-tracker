import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/streak.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/celebration.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';

import '../form_ui/figure_ready.dart' show figuresHere;
import 'celebration_test.dart' show lifted;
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

/// The whole surface, celebrations included.
Future<void> screen(WidgetTester tester, String name) => expectLater(
  find.byType(CelebrationScope),
  matchesGoldenFile('goldens/$name.png'),
);

/// The demo log a week long, on the day its streak reaches 7.
Host week() {
  final at = Stamp(Day(2030, 3, 10), 12 * 3600, -8 * 3600);
  return Host(
    AppState.fold([for (final l in demoLog(at, weeks: 1)) LogCodec.decode(l)!]),
    at,
  );
}

void main() {
  for (final (look, palette, width, scale) in looks) {
    Future<void> show(WidgetTester tester, Host h) async {
      shadows();
      await open(tester, h, width: width, scale: scale, palette: palette);
    }

    testWidgets('lifting $look', (tester) async {
      await show(tester, week());
      await screen(tester, 'lifting-$look');
      await close(tester);
    });

    for (final still in [false, true]) {
      final kind = still ? 'still-' : '';

      testWidgets('record $kind$look', (tester) async {
        final h = lifted();
        shadows();
        await open(
          tester,
          h,
          width: width,
          scale: scale,
          palette: palette,
          still: still,
        );
        final ex = h.state.sessionExercises().firstWhere(
          (e) => h.state.pastBest(e.id) != null,
        );
        final check = find.bySemanticsLabel('Log ${ex.name} set 1').first;
        await Scrollable.ensureVisible(
          tester.element(check),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
        await tester.pump();
        await guard(tester);
        await tester.tap(check);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await screen(tester, 'record-$kind$look');
        await tester.pump(const Duration(seconds: 2));
        await close(tester);
      });

      testWidgets('milestone $kind$look', (tester) async {
        final h = week();
        shadows();
        await open(
          tester,
          h,
          width: width,
          scale: scale,
          palette: palette,
          still: still,
        );
        h.celebrations.streak(streak(h.state, h.meals, h.clock.date));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1000));
        await screen(tester, 'milestone-$kind$look');
        await tester.pump(const Duration(seconds: 4));
        await close(tester);
      });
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
        await answerEffort(tester);
      }
      h.wait(75);
      await tester.pump(const Duration(seconds: 1));
      await whole(tester, width);
      await shot(tester, 'in-progress-$look');
      await close(tester);
    });

    testWidgets('form once $look', (tester) async {
      figuresHere();
      final h = gzclp();
      h.prefs.level = 'noob';
      h.seed(Commands.start(h.state, h.clock));
      await show(tester, h);
      await tester.pump();
      await tester.pump();
      expect(h.prefs.formSeen, {'squat'});
      await shot(tester, 'form-once-$look');
      await close(tester);
    });

    Host light({bool allowed = true}) {
      final h = Host(AppState())..alarms.allowed = allowed;
      h.seed(Commands.setupLight(h.state));
      h.seed(Commands.start(h.state, h.clock));
      return h;
    }

    testWidgets('first set light $look', (tester) async {
      await show(tester, light());
      await shot(tester, 'first-set-light-$look');
      await close(tester);
    });

    testWidgets('effort $look', (tester) async {
      final h = light();
      await show(tester, h);
      h.wait(60);
      await tapWrite(tester, 'Log Squat set 1');
      await tester.pump(const Duration(seconds: 1));
      await shot(tester, 'effort-$look');
      await close(tester);
    });

    testWidgets('rest warm up $look', (tester) async {
      final h = light(allowed: false);
      await show(tester, h);
      h.wait(60);
      await tapWrite(tester, 'Log Squat set 1');
      await answerEffort(tester);
      await tester.pump(const Duration(seconds: 1));
      await shot(tester, 'rest-warm-up-$look');
      await close(tester);
    });

    testWidgets('swap $look', (tester) async {
      final h = gzclp();
      h.seed(Commands.start(h.state, h.clock));
      await show(tester, h);
      await tapText(tester, 'Swap');
      await tester.pump(const Duration(seconds: 1));
      await shot(tester, 'swap-$look');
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
      for (var i = 1; i <= 10; i++) {
        h.wait(90);
        h.seed(
          Commands.logSet(
            h.state,
            squat,
            i,
            i == 10 ? 0 : 1,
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
