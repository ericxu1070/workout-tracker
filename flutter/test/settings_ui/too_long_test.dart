import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/backup.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/plan_file.dart';
import 'package:repsilon/settings_ui/program_builder.dart';
import 'package:repsilon/ui/components.dart';

import '../log/full_program.dart';
import 'harness.dart';

Finder text(String s) => find.text(s, findRichText: true).hitTestable();

final refused = text('Too long to save');

void main() {
  Host hostWith(Program p) => Host(
    build: [
      ...fixture(split: false),
      (_) => [p.toDefine()],
    ],
  );

  Future<Host> onProgram(WidgetTester tester, {int over = 0}) async {
    final host = hostWith(fullProgram(over: over));
    await open(tester, host, (c, nav) => nav.split(c, 'full'), height: 1200);
    return host;
  }

  Future<Host> onDay(
    WidgetTester tester, {
    int over = 0,
    double height = 3000,
  }) async {
    final host = hostWith(fullProgram(over: over));
    await open(
      tester,
      host,
      (c, nav) => nav.splitDay(c, 'full', 'd0'),
      height: height,
    );
    return host;
  }

  void nothingWritten(Host host) {
    expect(refused, findsOneWidget);
    expect(find.textContaining('to save. Take out about '), findsOneWidget);
    expect(host.written(), isEmpty);
  }

  testWidgets('Rename and Add day keep the name typed when refused', (
    tester,
  ) async {
    final host = await onProgram(tester);
    for (final (row, action, name) in [
      ('Name', 'Save name', 'Fuller'),
      ('Add day', 'Add day', 'Arms'),
    ]) {
      await tapText(tester, row);
      await tester.enterText(find.byType(EditableText), name);
      await tester.pump();
      await guard(tester);
      await tapText(tester, action);
      nothingWritten(host);
      await tapText(tester, 'Keep editing');
      expect(refused, findsNothing);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        name,
      );
      await tester.tapAt(const Offset(180, 20));
      await settle(tester);
    }
  });

  testWidgets('Every exercise keeps the sets chosen when refused', (
    tester,
  ) async {
    final host = await onProgram(tester);
    await tapText(tester, 'Every exercise');
    for (var i = 0; i < 7; i++) {
      await tapLabel(tester, 'More sets');
    }
    await guard(tester);
    await tapText(tester, 'Apply to all exercises');
    nothingWritten(host);
    await tapText(tester, 'Keep editing');
    expect(text('10'), findsOneWidget);
  });

  testWidgets('Rename day and an exercise\'s reps are refused', (tester) async {
    final host = await onDay(tester);
    await tapText(tester, host.model.state.name('squat'));
    for (var i = 0; i < 2; i++) {
      await tapLabel(tester, 'More week 1 reps');
    }
    await guard(tester);
    await tapText(tester, 'Save reps');
    nothingWritten(host);
    await tester.tapAt(const Offset(180, 20));
    await settle(tester);
    await tapText(tester, 'Edit');
    await tapText(tester, 'Rename day');
    await tester.enterText(find.byType(EditableText), 'y' * 40);
    await tester.pump();
    await guard(tester);
    await tapText(tester, 'Save name');
    nothingWritten(host);
  });

  testWidgets('Add exercise, picked or new, is refused and keeps the search', (
    tester,
  ) async {
    final host = await onDay(tester);
    await tapText(tester, 'Add exercise');
    await tester.enterText(find.byType(EditableText), 'Zercher squat');
    await tester.pump();
    await tapText(tester, 'Add “Zercher squat”');
    nothingWritten(host);
    await tapText(tester, 'Keep editing');
    expect(text('Add “Zercher squat”'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'calf');
    await tester.pump();
    await tapText(tester, host.model.state.name('calf_raise'));
    nothingWritten(host);
  });

  testWidgets('Add to program on an exercise page is refused', (tester) async {
    final host = hostWith(fullProgram());
    await open(
      tester,
      host,
      (c, _) => host.pages.lift(c, 'calf_raise'),
      height: 3000,
    );
    await tapText(tester, 'Add to program');
    await tester.tap(find.text('x').hitTestable().first);
    await settle(tester);
    nothingWritten(host);
    expect(find.textContaining('Added to'), findsNothing);
    await tapText(tester, 'Close');
    expect(refused, findsNothing);
    await tapText(tester, 'Add to program');
    expect(refused, findsNothing);
    expect(text('Full'), findsOneWidget);
  });

  testWidgets('a program already too long can be made shorter, not moved '
      'about', (tester) async {
    final host = await onDay(tester, over: 900);
    await tapText(tester, 'Edit');
    final rows = tester.widget<EditRows>(find.byType(EditRows));
    rows.onMove!(0, 1);
    await settle(tester);
    nothingWritten(host);
    await tapText(tester, 'Keep editing');
    rows.onRemove(0);
    await settle(tester);
    expect(refused, findsNothing);
    expect(host.written(), hasLength(1));
    final left = host.model.state.customPrograms['full']!;
    expect(lineSize(left), greaterThan(Backup.maxLine));
  });

  testWidgets('Save in the builder takes a too long program made shorter', (
    tester,
  ) async {
    final host = hostWith(fullProgram(over: 900));
    await open(tester, host, (c, nav) => nav.editProgram(c, 'full'));
    await tester.enterText(find.byType(EditableText).first, 'Fuller');
    await tester.pump();
    await tapText(tester, 'Save program');
    nothingWritten(host);
    await tapText(tester, 'Keep editing');
    await tester.enterText(find.byType(EditableText).first, 'F');
    await tester.pump();
    await guard(tester);
    await tapText(tester, 'Save program');
    expect(host.written(), hasLength(1));
    expect(host.model.state.customPrograms['full']!.name, 'F');
  });

  testWidgets('the builder stays when the setup cannot take its program', (
    tester,
  ) async {
    final host = Host();
    await open(
      tester,
      host,
      (c, nav) => nav.push(
        c,
        (_) => ProgramBuilder(
          nav: nav,
          draft: fullProgram(),
          start: BuildStep.review,
          onBuilt: (_) => throw const PlanProblem('Why.'),
        ),
      ),
    );
    await tapText(tester, 'Save program');
    expect(text('Why.'), findsOneWidget);
    await tapText(tester, 'Keep editing');
    expect(text('Your program'), findsOneWidget);
  });

  testWidgets('Save in the builder closes the keyboard, which would hide the '
      'reason and its button', (tester) async {
    final host = hostWith(fullProgram(over: 900));
    await open(tester, host, (c, nav) => nav.editProgram(c, 'full'));
    await tester.enterText(find.byType(EditableText).first, 'Fuller');
    await settle(tester);
    expect(tester.testTextInput.isVisible, isTrue);
    await tapText(tester, 'Save program');
    nothingWritten(host);
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
