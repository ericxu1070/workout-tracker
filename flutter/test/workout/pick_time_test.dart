import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/ui/pick_time.dart';

import 'harness.dart';

void main() {
  /// Opens the sheet at [from]; what it answers lands in the list.
  Future<List<LocalTime?>> ask(WidgetTester tester, LocalTime from) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 1560);
    addTearDown(tester.view.reset);
    final answers = <LocalTime?>[];
    await tester.pumpWidget(
      page(
        gzclp(),
        (context) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async => answers.add(await pickTime(context, from)),
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    return answers;
  }

  testWidgets('hour and minute turn, and Done answers them', (tester) async {
    final answers = await ask(tester, (hour: 13, minute: 5));
    expect(find.text('05'), findsOneWidget);
    await turn(tester, 'Hour', 2);
    await turn(tester, 'Minute', -2);
    expect(find.text('03'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(answers, [(hour: 15, minute: 3)]);
  });

  testWidgets('12 AM is midnight and 12 PM is noon', (tester) async {
    final answers = await ask(tester, (hour: 0, minute: 0));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PM').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(answers, [(hour: 0, minute: 0), (hour: 12, minute: 0)]);
  });

  testWidgets('Cancel answers nothing, and a typed 13 cannot be Done', (
    tester,
  ) async {
    final answers = await ask(tester, (hour: 9, minute: 30));
    await type(tester, 'Hour', '13');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(answers, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answers, [null]);
  });
}
