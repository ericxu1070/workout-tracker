import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';

const _phones = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.iOS,
});

void main() {
  Future<void> show(WidgetTester tester, Widget child, {double text = 1}) =>
      tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(text)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: RepsilonTheme(
              palette: Palettes.of(true, Tint.iris),
              child: Center(child: SizedBox(width: 360, child: child)),
            ),
          ),
        ),
      );

  double painted(WidgetTester tester, String label) => tester
      .getSize(
        find
            .ancestor(of: find.text(label), matching: find.byType(DecoratedBox))
            .first,
      )
      .height;

  testWidgets('the main button is 52, any other 48 on Android and 44 on '
      'iPhone, a small one 36', (tester) async {
    await show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PillButton('Start', () {}, primary: true),
          PillButton('End', () {}),
          SmallPill('Swap', () {}),
        ],
      ),
    );
    expect(painted(tester, 'Start'), 52);
    final android = defaultTargetPlatform == TargetPlatform.android;
    expect(painted(tester, 'End'), android ? 48 : 44);
    expect(painted(tester, 'Swap'), 36);
    expect(tester.getSize(find.byType(SmallPill)).height, 44);
  }, variant: _phones);

  testWidgets('two buttons side by side are as high as the taller', (
    tester,
  ) async {
    await show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PillPair('Cancel', () {}, 'Save', () {}),
          BottomBar(
            children: [
              PillButton('Discard', () {}),
              PillButton('Stop', () {}, primary: true),
            ],
          ),
        ],
      ),
    );
    for (final label in ['Cancel', 'Save', 'Discard', 'Stop']) {
      expect(painted(tester, label), 52, reason: label);
    }
  });
}
