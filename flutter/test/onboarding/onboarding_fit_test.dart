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
}
