import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/home/train_at_home.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/recovery.dart';

import '../workout/harness.dart' show guard, lines, tapText;
import 'harness.dart';

/// Home on Untrained over the demo, under an overlay as in the app, so the
/// Quick log sheet can rise; each quick log's events go to [written].
Future<void> pumpHome(WidgetTester tester, List<List<Event>> written) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1600);
  addTearDown(tester.view.reset);
  taps.clear();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Overlay(
        initialEntries: [
          OverlayEntry(
            builder: (_) => home(
              demo,
              view: MuscleView.untrained,
              onQuickLog: (name, sets, reps, weight, right) => written.add(
                Commands.quickLog(
                  demo,
                  name,
                  sets,
                  reps,
                  weight,
                  now,
                  right: right,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final moves = trainAtHome(demo.builtins, demo.hits(), now);

  test('the demo suggests a two-sided move, a one-sided hold and the calf '
      'raise', () {
    expect(
      [for (final m in moves) m.id],
      ['crunch', 'side_plank', homeGearException],
    );
  });

  for (final m in moves) {
    testWidgets('${m.id}: its row opens Quick log on the move and '
        'suggestion, and Log writes what a manual quick log writes', (
      tester,
    ) async {
      final written = <List<Event>>[];
      await pumpHome(tester, written);
      final name = demo.name(m.id);
      final say = homeSuggestion(demo, m);
      await tester.ensureVisible(find.text('Train at home'));
      await tester.tap(
        find.bySemanticsLabel('Quick log $name, $say, for ${m.muscle.label}'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Counts toward your stats, never your program.'),
        findsOneWidget,
      );
      final sided = demo.builtins.oneSided(m.id) ? m.reps : null;
      await guard(tester);
      await tapText(tester, 'Log $say');
      expect(written, hasLength(1));
      expect(
        lines(written.single),
        lines(
          Commands.quickLog(
            demo,
            name,
            m.sets,
            m.reps,
            null,
            now,
            right: sided,
          ),
        ),
      );
      expect(written.single, isNotEmpty);
    });
  }

  testWidgets('How to opens the move’s page', (tester) async {
    await pumpHome(tester, []);
    final name = demo.name(moves.first.id);
    await tester.ensureVisible(
      find.bySemanticsLabel(RegExp('^How to do $name')),
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^How to do $name')));
    await tester.pump();
    expect(taps, ['How to ${moves.first.id}']);
  });
}
