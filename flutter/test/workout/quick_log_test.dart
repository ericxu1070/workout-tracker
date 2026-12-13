import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/sheets.dart';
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
  testWidgets('opened on an exercise, it starts from its last sets', (
    tester,
  ) async {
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

  testWidgets('an exercise never logged starts at 3 × 10, no weight', (
    tester,
  ) async {
    final h = gzclp();
    await sheet(tester, h, exercise: 'deadlift');
    final want = lines(
      Commands.quickLog(h.state, 'Deadlift', 3, 10, null, h.clock),
    );
    await guard(tester);
    await tapText(tester, 'Log 3 × 10');
    expect(h.batches.single, want);
  });

  testWidgets('without one, it opens on the exercise list', (tester) async {
    await sheet(tester, gzclp());
    expect(find.text('Choose', findRichText: true), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Search')), findsWidgets);
  });
}
