import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';

import '../cardio/fixtures.dart' as cardio;
import '../exercises/exercises_test.dart' show exercisesOf, liftOf;
import '../history/fixtures.dart';
import '../home/harness.dart' as home;
import '../settings_ui/fit_test.dart' show screens;
import '../settings_ui/harness.dart' as settings;
import '../strength_ui/strength_screen_test.dart' show marked, strength;
import '../stretch_ui/harness.dart' as plain;
import '../workout/harness.dart' as workout;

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

/// Fails when a text in [at] is cut, breaks a word or leaves the screen.
void expectLabel(Finder at, double width, String why) {
  expectWords(at, why);
  final texts = find.descendant(
    of: at,
    matching: find.byType(RichText),
    matchRoot: true,
  );
  for (final e in texts.evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    final reason = '"${p.text.toPlainText()}" on $why';
    expect(p.didExceedMaxLines, isFalse, reason: reason);
    final x = p.localToGlobal(Offset.zero).dx;
    expect(x, greaterThanOrEqualTo(0), reason: reason);
    expect(x + p.size.width, lessThanOrEqualTo(width), reason: reason);
  }
}

void main() {
  for (final scale in [2.0, largest]) {
    testWidgets('row labels, search and plates are whole at $scale', (
      tester,
    ) async {
      for (final w in widths) {
        surface(tester, w, 12000, density: 2);
        Future<void> show(
          String name,
          Widget page,
          List<Pattern> labels, {
          String? tap,
          bool mayOverflow = false,
        }) async {
          await tester.pumpWidget(page);
          await tester.pump(const Duration(seconds: 1));
          if (tap != null) {
            await tester.tap(find.text(tap).last, warnIfMissed: false);
            await tester.pump(const Duration(seconds: 1));
          }
          final error = tester.takeException();
          if (!mayOverflow) expect(error, isNull, reason: '$name at $w');
          for (final l in labels) {
            expectLabel(find.textContaining(l), w, '$name at $w');
          }
          await tester.pumpWidget(const SizedBox());
          expect(tester.takeException(), isNull, reason: '$name at $w, closed');
        }

        Future<void> setting(String name, List<Pattern> labels) {
          final host = settings.Host();
          host.model.prefs
            ..workoutReminder = true
            ..weighInReminder = true
            ..mealReminder = true
            ..stretchReminder = true
            ..waterReminder = true;
          return show(
            name,
            settings.app(
              host,
              width: w,
              scale: scale,
              page: screens(host)[name]!,
            ),
            labels,
          );
        }

        await setting('Settings', ['Haptics']);
        await setting('Goals', [RegExp('.')]);
        await setting('Reminders', [RegExp('.')]);
        await setting('Advanced', ['Folder', 'Choose']);
        await setting('Split', ['Every exercise', 'Set all']);
        await show(
          'Home',
          home.home(home.demo, width: w, scale: scale, view: MuscleView.sets),
          ['Upcoming', 'Weigh-in', RegExp('^Then ')],
        );
        await show(
          'Exercises',
          plain.app(exercisesOf(recorder()), width: w, scale: scale),
          ['Search exercises', 'Lifts', 'Estimated 1RM'],
        );
        await show(
          'a lift',
          plain.app(liftOf(recorder(), 'squat'), width: w, scale: scale),
          [RegExp(r'^\d+\w\w percentile$')],
          tap: 'Percentile',
        );
        await show(
          'Strength',
          plain.app(strength(marked), width: w, scale: scale),
          [RegExp(r'^\d+\w\w percentile$')],
        );
        await show(
          'the cardio sheet',
          plain.app(
            cardio.cardio(cardio.Recorder(() => cardio.now, cardio.cardioSeed)),
            width: w,
            scale: scale,
          ),
          ['Trail ride'],
          tap: 'Trail ride',
        );
        final h = workout.gzclp();
        h.seed(Commands.start(h.state, h.clock));
        await show('a workout', workout.flow(h, width: w, scale: scale), [
          'a side',
        ], mayOverflow: scale == largest && w <= 360);
        await tester.pump(const Duration(seconds: 9));
      }
    });
  }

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
