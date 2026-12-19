import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/onboarding/onboarding.dart';

import '../settings_ui/harness.dart';
import 'steps.dart';

void main() {
  for (final (width, scale, lines) in [(360.0, 1.0, 1), (320.0, 2.0, 2)]) {
    testWidgets('Your plan\'s Start first workout takes at most $lines '
        '${lines == 1 ? 'line' : 'lines'} and Later one line at $width dp and ${scale * 100}% '
        'text, whole', (tester) async {
      final host = Host(build: []);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          host,
          width: width,
          scale: scale,
          page: stepPage(host, OnboardingStep.program),
        ),
      );
      await settle(tester);
      for (final (name, most) in [
        ('Start first workout', lines),
        ('Later', 1),
      ]) {
        final label = find.text(name);
        expect(label, findsOneWidget);
        final text = tester.renderObject<RenderParagraph>(label);
        expect(text.didExceedMaxLines, isFalse);
        expect(
          text
              .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: name.length),
              )
              .map((b) => b.top)
              .toSet()
              .length,
          lessThanOrEqualTo(most),
          reason: name,
        );
        final box = tester.getRect(label);
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(width));
      }
    });
  }
}
