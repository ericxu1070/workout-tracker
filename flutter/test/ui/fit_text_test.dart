import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

/// Enlarges small text more than large, as Android does.
class _Curve extends TextScaler {
  const _Curve();

  @override
  double scale(double size) => size + math.min(size, 13);

  @override
  double get textScaleFactor => 2;
}

void main() {
  testWidgets('shrunk labels fit where Android enlarges small text more', (
    tester,
  ) async {
    const room = 100.0;
    late BuildContext at;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: _Curve()),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: room,
              child: Builder(
                builder: (context) {
                  at = context;
                  return RepsilonTheme(
                    palette: Palettes.of(true, Tint.blue),
                    child: FitTxt('Compare', TextStyles.title2),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    final shown = tester.widget<Txt>(find.byType(Txt)).style;
    expect(shown.fontSize, lessThan(TextStyles.title2.fontSize!));
    expect(widestWord(at, 'Compare', shown), lessThanOrEqualTo(room));
    final label = fitLabels(at, ['Compare'], TextStyles.title2, room);
    expect(widestWord(at, 'Compare', label), lessThanOrEqualTo(room));
  });
}
