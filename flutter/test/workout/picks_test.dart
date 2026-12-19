import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/workout/pickers.dart';

import 'flow_test.dart' show start;
import 'golden_test.dart' show looks, shot;
import '../stretch_ui/sweep.dart' show sweep;
import 'harness.dart';
import 'quick_log_test.dart' show sheet, squatted;
import 'swap_filter_test.dart' show listed;

/// A finished A1 workout with Squat swapped to [name] and one set logged,
/// ended without moving the program on, so the next workout is A1 again.
void swappedSquat(Host h, String name) {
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

List<String> tagged(WidgetTester tester) => [
  for (final t in tester.widgetList<Tag>(
    find.descendant(of: find.byType(Suggestions), matching: find.byType(Tag)),
  ))
    t.text,
];

void main() {
  testWidgets('swap.picks: a move the slot was swapped to before comes '
      'first, tagged once picked twice; with no history the fit order '
      'stays', (tester) async {
    final fresh = gzclp();
    await open(tester, fresh);
    await start(tester, fresh);
    await tapText(tester, 'Swap');
    final fit = listed(tester);
    expect(tagged(tester), isEmpty);
    await close(tester);
    final last = fit.last;
    expect(fit.first, isNot(last));

    final h = gzclp();
    swappedSquat(h, last);
    await open(tester, h);
    await start(tester, h);
    await tapText(tester, 'Swap');
    expect(listed(tester).first, last);
    expect(listed(tester).skip(1), [
      for (final n in fit)
        if (n != last) n,
    ]);
    expect(tagged(tester), isEmpty);
    await close(tester);

    swappedSquat(h, last);
    await open(tester, h);
    await start(tester, h);
    await tapText(tester, 'Swap');
    expect(listed(tester).first, last);
    expect(tagged(tester), ['You often pick this']);
    expect(
      find.descendant(
        of: find.ancestor(of: find.text(last), matching: find.byType(GroupRow)),
        matching: find.text('You often pick this'),
      ),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('quick.picks: Quick log opens on the last quick log\'s '
      'exercise with its sets, reps and weight; Log writes them', (
    tester,
  ) async {
    final h = squatted();
    await sheet(tester, h);
    expect(find.text('Squat', findRichText: true), findsOneWidget);
    final want = lines(Commands.quickLog(h.state, 'Squat', 3, 5, 135, h.clock));
    await guard(tester);
    await tapText(tester, 'Log 3 × 5');
    expect(h.batches.single, want);
  });

  test('quick.picks: sets, reps and weight all come from the last quick '
      'log, not a later workout', () {
    final h = squatted();
    h.wait(86400);
    h.seed([const SessionStart(sessionId: 'w1', program: 'gzclp', day: 'A1')]);
    h.seed(
      Commands.logSet(
        h.state,
        h.state.sessionExercises().first,
        1,
        2,
        200,
        h.clock,
        const {},
      ),
    );
    h.seed([
      SessionEnd(
        sessionId: 'w1',
        program: 'gzclp',
        day: 'A1',
        startedAt: h.clock.format(),
        durationSec: 600,
      ),
    ]);
    expect(h.state.sessions.last.sets.single.weight, 200);
    expect(quickDefaults(h.state, 'squat'), (3, 5, 135));
    expect(quickDefaults(h.state, 'bench'), (quickSetsDefault, 10, null));
  });

  testWidgets('quick.picks: the exercise row still opens the list, ranked '
      'by how often and how recently', (tester) async {
    final h = squatted();
    for (var i = 0; i < 3; i++) {
      h.seed(Commands.quickLog(h.state, 'Push-up', 1, 10, null, h.clock));
      h.wait(3600);
    }
    h.seed(Commands.quickLog(h.state, 'Squat', 3, 5, 135, h.clock));
    await sheet(tester, h);
    await tapText(tester, 'Squat');
    final chips = [
      for (final t in tester.widgetList<Txt>(
        find.descendant(of: find.byType(Pressable), matching: find.byType(Txt)),
      ))
        t.text,
    ];
    expect(chips.indexOf('Push-up'), lessThan(chips.indexOf('Squat')));
  });

  for (final (look, palette, width, scale) in looks) {
    testWidgets('swap picks $look', (tester) async {
      final h = gzclp();
      swappedSquat(h, 'Hack squat');
      swappedSquat(h, 'Hack squat');
      shadows();
      await open(tester, h, width: width, scale: scale, palette: palette);
      await start(tester, h);
      await tapText(tester, 'Swap');
      await shot(tester, 'swap-picks-$look');
      await close(tester);
    });

    testWidgets('quick log picks $look', (tester) async {
      final h = squatted();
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
      await expectLater(
        find.byType(QuickLogSheet),
        matchesGoldenFile('goldens/quick-log-picks-$look.png'),
      );
    });
  }

  testWidgets('a swap row with its tag fits every width and text size', (
    tester,
  ) async {
    await sweep(
      tester,
      Suggestions(
        const [
          ('Bulgarian split squat', 'Bulgarian split squat'),
          ('Hack squat', 'Hack squat'),
        ],
        (_) {},
        tags: const {'Bulgarian split squat': 'You often pick this'},
      ),
    );
  });
}
