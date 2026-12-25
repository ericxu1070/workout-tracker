import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import '../onboarding/harness.dart';
import 'shell_test.dart' show back, weighed;

/// A phone keyboard's height in dp, the Galaxy S21's with its toolbar.
const keyboard = 356.0;

Future<void> keyboardUp(WidgetTester tester) async {
  tester.view.viewInsets = FakeViewPadding(
    bottom: keyboard * tester.view.devicePixelRatio,
  );
  addTearDown(tester.view.resetViewInsets);
  await tester.pump();
}

Future<void> exercises(WidgetTester tester, {double width = 360}) async {
  await launch(tester, weighed(), width: width);
  await tapText(tester, 'Exercises');
}

Future<void> typeInSearch(WidgetTester tester, String text) async {
  await tester.tap(find.bySemanticsLabel('Search exercises').last);
  await tester.pump();
  await tester.enterText(find.byType(EditableText).first, text);
  await tester.pump();
  expect(tester.testTextInput.isVisible, isTrue);
}

void main() {
  for (final (width, text) in [(360.0, 1.0), (320.0, 2.0)]) {
    testWidgets('B1: the Muscle filter sheet fits above the keyboard and '
        'scrolls its list, at $width dp and ${(text * 100).round()}% text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await exercises(tester, width: width);
      await keyboardUp(tester);
      await tester.tap(find.bySemanticsLabel('Muscle: All muscles').last);
      await settle(tester);
      expect(tester.takeException(), isNull);
      final keyboardTop = 800 - keyboard;
      final title = find.text('Muscle').last;
      expect(tester.getRect(title).top, greaterThanOrEqualTo(0));
      final abs = find.text('Abs').last;
      await tester.dragUntilVisible(
        abs,
        find
            .ancestor(of: abs, matching: find.byType(SingleChildScrollView))
            .first,
        const Offset(0, -100),
      );
      await tester.pump();
      expect(tester.getRect(abs).bottom, lessThanOrEqualTo(keyboardTop));
      expect(tester.getRect(title).top, greaterThanOrEqualTo(0));
    });
  }

  testWidgets('B1: any sheet taller than the room above the keyboard '
      'scrolls, and one with a Flexible child shrinks it', (tester) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(640, 1600);
    addTearDown(tester.view.reset);
    await keyboardUp(tester);
    Widget host(List<Widget> children) => RepsilonTheme(
      palette: darkLook,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery.fromView(
          view: tester.view,
          child: Stack(
            children: [
              Sheet(visible: true, onDismiss: () {}, children: children),
            ],
          ),
        ),
      ),
    );
    final rows = [
      for (var i = 0; i < 20; i++) Txt('Row $i', TextStyles.title2),
    ];
    await tester.pumpWidget(host(rows));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.drag(find.text('Row 5'), const Offset(0, -2000));
    await settle(tester);
    expect(
      tester.getRect(find.text('Row 19')).bottom,
      lessThan(800 - keyboard),
    );

    await tester.pumpWidget(
      host([
        Txt('Title', TextStyles.title2),
        Flexible(
          child: SingleChildScrollView(child: Column(children: rows)),
        ),
      ]),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Title')).top, greaterThan(0));
  });

  testWidgets('R8: Back from a lift opened from a search leaves the '
      'keyboard down', (tester) async {
    await exercises(tester);
    await typeInSearch(tester, 'pull');
    await tapText(tester, 'Archer pull-up');
    expect(find.bySemanticsLabel('Back'), findsWidgets);
    await back(tester);
    expect(find.text('Archer pull-up'), findsWidgets);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      FocusManager.instance.primaryFocus?.context?.widget,
      isNot(isA<EditableText>()),
    );
  });

  testWidgets('R8: picking a filter while typing leaves the keyboard down, '
      'and Clear search keeps it up', (tester) async {
    await exercises(tester);
    await typeInSearch(tester, 'press');
    await tester.tap(find.bySemanticsLabel('Clear search').last);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(EditableText).first, 'press');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Muscle: All muscles').last);
    await settle(tester);
    await tapText(tester, 'Chest');
    expect(find.bySemanticsLabel('Muscle: Chest'), findsWidgets);
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
