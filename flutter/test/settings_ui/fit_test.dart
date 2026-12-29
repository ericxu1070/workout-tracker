import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/plan_file.dart';
import 'package:repsilon/settings_ui/program_builder.dart';
import 'package:repsilon/settings_ui/program_screens.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/sheets.dart';

import '../stretch_ui/sweep.dart' show eachFit;
import 'harness.dart';

const scales = [1.0, 1.15, 1.3, 1.5, 1.8, 2.0];

/// Every Settings page, the Days, split and split day pages, Starting
/// weights, and each step of the guided builder, over the fixture log.
Map<String, WidgetBuilder> screens(Host host) {
  final split = host.model.state.customPrograms.values.single;
  return {
    'Settings': (_) => SettingsScreen(nav: host.nav),
    for (final p in SettingsPage.values)
      if (p != SettingsPage.account)
        p.title: (_) => SettingsScreen(nav: host.nav, page: p),
    'Days': (_) => DaysScreen(nav: host.nav),
    'Days, editing': (_) => DaysScreen(nav: host.nav, editing: true),
    'Split': (_) => SplitScreen(nav: host.nav, split: split),
    'Split, editing': (_) =>
        SplitScreen(nav: host.nav, split: split, editing: true),
    'Split day': (_) =>
        SplitDayScreen(nav: host.nav, split: split, day: split.days.first),
    'Split day, editing': (_) => SplitDayScreen(
      nav: host.nav,
      split: split,
      day: split.days.first,
      editing: true,
    ),
    for (final step in BuildStep.values)
      'Build ${step.name}': (_) => ProgramBuilder(
        nav: host.nav,
        draft: builtDraft(host.model.state),
        start: step,
      ),
  };
}

/// Upper, lower rebuilt in the guide, each exercise at its suggestion.
Program builtDraft(AppState state) {
  final preset = Programs.of('upper_lower');
  return Program('', 'My upper, lower', [
    for (final d in preset.days)
      ProgramDay(d.id, d.title, [
        for (final s in state.slots(preset, d))
          Commands.suggestedSlot(state, s.ex),
      ]),
  ], 'upper_lower');
}

/// Lays [page] out at every width from 320 to 440 dp at each text scale and
/// density, on a surface tall enough for the whole page, and fails on any
/// overflow, any text cut short, any word broken inside itself, or any text
/// past the screen's edges outside a row that scrolls sideways.
Future<void> sweep(WidgetTester tester, Host host, WidgetBuilder page) async {
  await eachFit(
    tester,
    (scale) => app(host, width: double.infinity, scale: scale, page: page),
    (at, width) {
      for (final e in find.byType(RichText).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        if (!p.attached || !p.hasSize) continue;
        final text = p.text.toPlainText();
        final why = '"$text" at $at';
        expect(p.didExceedMaxLines, isFalse, reason: 'cut: $why');
        expect(
          p.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(p.size.width + 0.01),
          reason: 'word broken: $why',
        );
        final scroll = e.findAncestorWidgetOfExactType<Scrollable>();
        if (scroll != null &&
            axisDirectionToAxis(scroll.axisDirection) == Axis.horizontal) {
          continue;
        }
        final box = MatrixUtils.transformRect(
          p.getTransformTo(null),
          Offset.zero & p.size,
        );
        expect(box.left, greaterThanOrEqualTo(-0.5), reason: 'left: $why');
        expect(
          box.right,
          lessThanOrEqualTo(width + 0.5),
          reason: 'right: $why',
        );
      }
    },
    sizes: scales,
    height: () => 4000,
  );
  await tester.pumpWidget(const SizedBox());
}

const _refused = PlanProblem(
  'Day 2 (Back and rear delts, heavy), exercise 3 (Single-arm cable rear delt '
  'fly) needs a progression with "top", a whole number from 10 (its reps) to '
  '50.',
);

void main() {
  testWidgets('New program, a plan refused, fits every width and text size', (
    tester,
  ) async {
    final host = Host();
    Widget page(BuildContext _) => SingleChildScrollView(
      child: NewSplitSheet(
        presets: Programs.all,
        onPick: (_) {},
        onCancel: () {},
        onScratch: () {},
        onImport: () async => throw _refused,
      ),
    );
    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(
        app(host, width: double.infinity, scale: scale, page: page),
      );
      if (scale == 1) await tapText(tester, 'Import a plan');
      expect(find.text(_refused.text, findRichText: true), findsOneWidget);
    }
    await sweep(tester, host, page);
  });
  testWidgets('Too long to save fits every width and text size', (
    tester,
  ) async {
    await sweep(
      tester,
      Host(),
      (_) => TooLongSheet(
        'This program has too many exercises to save. '
        'Take out about 173 of its 332.',
        () {},
        onDiscard: () {},
      ),
    );
  });
  for (final name in screens(Host()).keys) {
    testWidgets('$name fits every width and text size', (tester) async {
      final host = Host();
      await sweep(tester, host, screens(host)[name]!);
    });
  }
}
