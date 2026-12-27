import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/ui/pick_time.dart';

import 'harness.dart';

void main() {
  /// Opens the sheet at [from]; what it answers lands in the list.
  Future<List<LocalTime?>> ask(
    WidgetTester tester,
    LocalTime from, {
    bool to24 = false,
  }) async {
    tester.platformDispatcher.alwaysUse24HourFormatTestValue = to24;
    addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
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

  testWidgets('on a 24-hour clock every hour answers itself', (tester) async {
    final answers = await ask(tester, (hour: 0, minute: 7), to24: true);
    expect(find.text('AM'), findsNothing);
    for (var hour = 0; hour < 24; hour++) {
      await type(tester, 'Hour', '$hour');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('00'), findsOneWidget);
    }
    expect(answers, [for (var h = 0; h < 24; h++) (hour: h, minute: 7)]);
    await type(tester, 'Hour', '24');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(answers, hasLength(24));
  });

  testWidgets('Done while a number still glides answers what shows', (
    tester,
  ) async {
    final answers = await ask(tester, (hour: 9, minute: 30));
    await tester.fling(field('Minute'), const Offset(0, -60), 900);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Done'));
    await tester.pump();
    final shown = [
      for (var m = 31; m < 60; m++)
        if (find.text('$m').evaluate().isNotEmpty) m,
    ];
    await tester.pumpAndSettle();
    expect(answers.single!.hour, 9);
    expect(answers.single!.minute, greaterThan(31));
    expect(shown, contains(answers.single!.minute));
  });

  testWidgets('an emptied hour cannot be Done until it turns', (tester) async {
    final answers = await ask(tester, (hour: 9, minute: 30));
    await type(tester, 'Hour', '');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(answers, isEmpty);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await turn(tester, 'Hour', -1);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(answers, [(hour: 11, minute: 30)]);
  });

  testWidgets('a screen reader steps the hour and activates Done', (
    tester,
  ) async {
    final reader = tester.ensureSemantics();
    final answers = await ask(tester, (hour: 9, minute: 30));
    expect(find.bySemanticsLabel(':'), findsNothing);
    tester.semantics.increase(find.semantics.byLabel('Hour'));
    await tester.pumpAndSettle();
    expect(find.semantics.byValue('10'), findsOne);
    tester.semantics.tap(find.semantics.byLabel('Done'));
    await tester.pumpAndSettle();
    expect(answers, [(hour: 10, minute: 30)]);
    reader.dispose();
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

  for (final still in [false, true]) {
    testWidgets('a sheet dragged away slides out of sight before its page '
        'goes, still: $still', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final answers = await ask(tester, (hour: 9, minute: 0));
      final title = find.text('Time');
      final g = await tester.startGesture(tester.getCenter(title));
      await g.moveBy(const Offset(0, 30));
      await g.moveBy(const Offset(0, 130));
      await tester.pump(const Duration(milliseconds: 500));
      await g.up();
      var top = 0.0;
      for (var i = 0; i < 100 && answers.isEmpty; i++) {
        if (title.evaluate().isNotEmpty) top = tester.getTopLeft(title).dy;
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(answers, [null]);
      // Its title is 20 below the edge once all of it is out of sight.
      if (!still) expect(top, greaterThan(780 + 19));
      await tester.pumpAndSettle();
      expect(title, findsNothing);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
    });
  }
}
