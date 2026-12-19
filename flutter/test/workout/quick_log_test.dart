import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/workout/format.dart';
import 'package:repsilon/workout/pickers.dart';

import 'harness.dart';

/// A started GZCLP log with Squat quick-logged at 3 × 5, 135 lb.
Host squatted() {
  final h = gzclp();
  h.seed(Commands.quickLog(h.state, 'Squat', 3, 5, 135, h.clock));
  h.wait(3600);
  return h;
}

/// The quick log sheet over [h], opened on [exercise]; each Log writes what
/// the app writes for it.
Future<void> sheet(
  WidgetTester tester,
  Host h, {
  String? exercise,
  bool single = false,
}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1560);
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
            exercise: exercise,
            single: single,
            onClose: () {},
            onLog: (name, sets, reps, weight, right) => h.write(
              Commands.quickLog(
                h.state,
                name,
                sets,
                reps,
                weight,
                h.clock,
                right: right,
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
  testWidgets('opened on an exercise, it starts from the sets of its last '
      'quick log and its last reps and weight (ADR 100)', (tester) async {
    final h = squatted();
    await sheet(tester, h, exercise: 'squat');
    expect(find.text('Squat', findRichText: true), findsOneWidget);
    final want = lines(Commands.quickLog(h.state, 'Squat', 3, 5, 135, h.clock));
    await guard(tester);
    await tapText(tester, 'Log 3 × 5');
    expect(h.batches.single, want);
  });

  testWidgets('a max attempt is one set of one rep at the last weight', (
    tester,
  ) async {
    final h = squatted();
    await sheet(tester, h, exercise: 'squat', single: true);
    final want = lines(Commands.quickLog(h.state, 'Squat', 1, 1, 135, h.clock));
    await guard(tester);
    await tapText(tester, 'Log 1 × 1');
    expect(h.batches.single, want);
  });

  testWidgets('an exercise never logged starts at 1 × 10, no weight', (
    tester,
  ) async {
    final h = gzclp();
    await sheet(tester, h, exercise: 'deadlift');
    final want = lines(
      Commands.quickLog(h.state, 'Deadlift', 1, 10, null, h.clock),
    );
    await guard(tester);
    await tapText(tester, 'Log 1 × 10');
    expect(h.batches.single, want);
  });

  testWidgets('without one, it opens on the exercise list', (tester) async {
    await sheet(tester, gzclp());
    expect(find.text('Choose', findRichText: true), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Search')), findsWidgets);
  });

  testWidgets('workout.quick-log.sides: L and R fields, R taken from L', (
    tester,
  ) async {
    final h = gzclp();
    await sheet(tester, h, exercise: 'bulgarian_split_squat');
    expect(find.bySemanticsLabel(RegExp('Left reps')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('Right reps')), findsWidgets);
    await type(tester, 'Left reps', '8');
    final name = h.state.name('bulgarian_split_squat');
    final want = lines(
      Commands.quickLog(h.state, name, 1, 8, null, h.clock, right: 8),
    );
    await guard(tester);
    await tapText(tester, 'Log 1 × ${repsDrawn('8 L, 8 R')}');
    expect(h.batches.single, want);
  });

  testWidgets('workout.quick-log.bodyweight-footer: the load after a weigh-in, '
      'none before', (tester) async {
    final h = gzclp();
    await sheet(tester, h, exercise: 'push_up');
    expect(
      find.text(
        'Log a weigh-in and your body weight counts as the load.',
        findRichText: true,
      ),
      findsNothing,
    );
    expect(find.bySemanticsLabel(RegExp('Added weight, lb')), findsWidgets);
    h.seed(Commands.logBodyWeight(h.state, null, h.clock, 172.4));
    await sheet(tester, h, exercise: 'push_up');
    expect(
      find.text(
        'Your body weight, 172.4 lb, counts as the load, plus anything added.',
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('workout.quick-log.new-exercise: a typed new name is offered '
      'and starts at 1 × 10, no weight', (tester) async {
    final h = gzclp();
    await sheet(tester, h);
    await type(tester, 'Search exercises', 'Zercher squat');
    await tapText(tester, 'Add “Zercher squat”');
    expect(find.text('Zercher squat', findRichText: true), findsOneWidget);
    final want = lines(
      Commands.quickLog(h.state, 'Zercher squat', 1, 10, null, h.clock),
    );
    await guard(tester);
    await tapText(tester, 'Log 1 × 10');
    expect(h.batches.single, want);
  });

  test('one set writes the line a three-set log wrote first, in the same '
      'shape', () {
    final h = squatted();
    final one = lines(Commands.quickLog(h.state, 'Squat', 1, 5, 135, h.clock));
    final three = lines(
      Commands.quickLog(h.state, 'Squat', 3, 5, 135, h.clock),
    );
    expect(one, hasLength(1));
    expect(one.single, three.first);
  });
}
