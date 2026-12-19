import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/ui/celebration.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/workout/pickers.dart';

import '../app/pages_test.dart' show now, seeded;
import '../cardio/fixtures.dart' as cf;
import '../stretch_ui/harness.dart' as sh show FakeCoach, app, surface;
import 'flow_test.dart' show start;
import 'golden_test.dart' show looks;
import 'harness.dart';

final _dir = Platform.environment['PICKS_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(seconds: 1));
  final image = await captureImage(tester.binding.rootElement!);
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

void _swapped(Host h, String name) {
  h.wait(86400);
  final id = 's${h.clock.epochSecond}';
  h.seed([SessionStart(sessionId: id, program: 'gzclp', day: 'A1')]);
  h.seed(Commands.swap(h.state, h.state.sessionExercises().first, name));
  h.seed(
    Commands.logSet(
      h.state,
      h.state.sessionExercises().first,
      1,
      5,
      200,
      h.clock,
      const {},
    ),
  );
  h.seed([
    SessionEnd(
      sessionId: id,
      program: 'gzclp',
      day: 'A1',
      startedAt: h.clock.format(),
      durationSec: 600,
      counts: false,
    ),
  ]);
}

final _rowed = <Event>[
  for (final (i, m) in [20, 40, 25].indexed)
    cf.session(
      'r$i',
      'rowing_machine',
      'Rowing machine',
      cf.at(cf.today.minusDays(40 - i), 7, 0),
      m,
    ),
  cf.session(
    'c1',
    'cycling',
    'Cycling',
    cf.at(cf.today.minusDays(20), 7, 0),
    60,
  ),
  cf.session(
    'u1',
    'running',
    'Running',
    cf.at(cf.today.minusDays(10), 7, 0),
    30,
  ),
];

void main() {
  final skip = _dir == null;
  for (final (look, palette, width, scale) in looks) {
    testWidgets('swap $look', skip: skip, (tester) async {
      final h = gzclp();
      _swapped(h, 'Hack squat');
      _swapped(h, 'Hack squat');
      await open(tester, h, width: width, scale: scale, palette: palette);
      await start(tester, h);
      await tapText(tester, 'Swap');
      await _shot(tester, 'swap-$look');
      await close(tester);
    });

    testWidgets('quick log $look', skip: skip, (tester) async {
      final h = gzclp();
      h.seed(Commands.quickLog(h.state, 'Squat', 3, 5, 135, h.clock));
      h.wait(3600);
      tester.view
        ..devicePixelRatio = 2
        ..physicalSize = Size(width * 2, 1560);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        page(
          h,
          (context) => Sheet(
            visible: true,
            onDismiss: () {},
            children: [
              QuickLogSheet(
                state: h.state,
                now: h.clock,
                onClose: () {},
                onLog: (_, _, _, _, _) {},
              ),
            ],
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await _shot(tester, 'quick-log-$look');
    });

    testWidgets('cardio $look', skip: skip, (tester) async {
      sh.surface(tester, width, 800);
      await tester.pumpWidget(
        sh.app(
          cf.cardio(cf.Recorder(() => cf.now, _rowed)),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await _shot(tester, 'cardio-$look');
      await tester.scrollUntilVisible(
        find.text('Log past session'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log past session').last);
      await tester.pumpAndSettle();
      await _shot(tester, 'cardio-recent-$look');
      await tester.tap(find.text('Rowing machine').at(1));
      await tester.pumpAndSettle();
      await _shot(tester, 'cardio-past-$look');
    });

    testWidgets('stretching $look', skip: skip, (tester) async {
      tester.view
        ..devicePixelRatio = 2
        ..physicalSize = Size(width * 2, 1560);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final s = Store(seeded());
      for (var i = 1; i <= 3; i++) {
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
      model.changeSettings(
        (p) => p.theme = look.startsWith('dark')
            ? (mode: prefs.Mode.dark, tint: prefs.Tint.blue)
            : (mode: prefs.Mode.light, tint: prefs.Tint.graphite),
      );
      await tester.pumpWidget(
        Repsilon(
          model: model,
          coachOf: (_) => sh.FakeCoach(),
          celebrations: Celebrations(prefs.CelebrationPrefs(MemoryStore())),
        ),
      );
      await tester.pump();
      await tapText(tester, 'Stretching');
      await tester.pump(const Duration(milliseconds: 600));
      for (var k = 0; k < 10; k++) {
        if (find
            .textContaining('Limber 11', findRichText: true)
            .evaluate()
            .isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(StretchScreen), const Offset(0, -200));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.ensureVisible(
        find.textContaining('Limber 11', findRichText: true),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, 'stretching-$look');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
