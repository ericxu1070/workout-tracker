import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/onboarding/onboarding.dart';

import '../settings_ui/fit_test.dart' show sweep;
import '../settings_ui/harness.dart';
import 'steps.dart';

void main() {
  for (final step in OnboardingStep.values) {
    testWidgets('${step.saved} fits every width and text size', (tester) async {
      final host = Host(build: []);
      await sweep(tester, host, stepPage(host, step));
    });
  }

  testWidgets('the first weigh-in shows its weight whole at 320 dp at every '
      'text size, scaled linearly as iOS scales it', (tester) async {
    final host = Host(build: []);
    final page = stepPage(host, OnboardingStep.bodyWeight);
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 3
      ..physicalSize = const Size(960, 4000 * 3);
    for (final s in [1.0, 1.2, 1.4, 1.6, 1.8, 2.0]) {
      await tester.pumpWidget(
        app(
          host,
          width: 320,
          page: (c) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(s)),
            child: Builder(builder: page),
          ),
        ),
      );
      final p = tester.renderObject<RenderParagraph>(
        find.textContaining(RegExp(r'^\d+\.\d$')),
      );
      expect(p.didExceedMaxLines, isFalse, reason: '${s}x');
      expect(
        p.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(p.size.width + 0.5),
        reason: '${s}x',
      );
    }
  });
}
