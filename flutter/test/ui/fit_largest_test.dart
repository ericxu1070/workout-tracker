import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/ui/components.dart';

import '../exercises/exercises_test.dart' show exercisesOf, liftOf;
import '../history/fixtures.dart';
import '../home/harness.dart' as home;
import '../settings_ui/fit_test.dart' show screens;
import '../settings_ui/harness.dart' as settings;
import '../stretch_ui/harness.dart' as plain;

/// The iPhone's largest text.
const largest = 3.1;

const widths = [320.0, 360.0, 390.0, 440.0];

/// Fails when a word of a text in [at] breaks inside itself.
void expectWords(Finder at, String why) {
  final texts = find.descendant(
    of: at,
    matching: find.byType(RichText),
    matchRoot: true,
  );
  expect(texts, findsWidgets, reason: why);
  for (final e in texts.evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    expect(
      p.getMinIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(p.size.width + 0.01),
      reason: '"${p.text.toPlainText()}" on $why',
    );
  }
}

void main() {
  testWidgets('page headings, the Appearance row and the date on Home keep '
      'their words whole at the largest text', (tester) async {
    for (final w in widths) {
      surface(tester, w, 6000, density: 2);
      for (final name in screens(settings.Host()).keys) {
        final host = settings.Host();
        await tester.pumpWidget(
          settings.app(
            host,
            width: w,
            scale: largest,
            page: screens(host)[name]!,
          ),
        );
        tester.takeException();
        expectWords(find.byType(PageTitle), '$name at $w');
        if (name == 'Settings') {
          expectWords(find.text('Appearance'), '$name at $w');
        }
        await tester.pumpWidget(const SizedBox());
      }
      await tester.pumpWidget(
        plain.app(exercisesOf(recorder()), width: w, scale: largest),
      );
      await tester.pump();
      tester.takeException();
      expectWords(find.text('Exercises').first, 'Exercises at $w');
      await tester.pumpWidget(
        home.home(home.demo, width: w, scale: largest, view: MuscleView.sets),
      );
      tester.takeException();
      expectWords(find.textContaining(RegExp(r'^March \d+$')), 'Home at $w');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('no gap under Record a max at large text', (tester) async {
    for (final (w, scale) in [(320.0, 2.0), (390.0, largest)]) {
      surface(tester, w, 6000, density: 2);
      await tester.pumpWidget(
        plain.app(liftOf(recorder(), 'squat'), width: w, scale: scale),
      );
      await tester.pump(const Duration(seconds: 1));
      tester.takeException();
      final button = tester.getRect(
        find.widgetWithText(PillButton, 'Record a max'),
      );
      final next = tester.getRect(
        find.textContaining(RegExp('Next time|Last workout')).first,
      );
      expect(next.top - button.bottom, lessThan(60), reason: '$w at $scale');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
