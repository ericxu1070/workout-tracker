import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart';

void main() {
  testWidgets('opens on Home over the demo log', (tester) async {
    await tester.pumpWidget(
      Repsilon(now: Stamp(Day(2030, 3, 14), 12 * 3600, -8 * 3600)),
    );
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('March 14'), findsOneWidget);
    final title = tester.widget<RichText>(
      find.descendant(
        of: find.text('March 14'),
        matching: find.byType(RichText),
      ),
    );
    expect(
      title.text.style?.decoration ?? TextDecoration.none,
      TextDecoration.none,
    );
  });
}
