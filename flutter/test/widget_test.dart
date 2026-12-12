import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/main.dart';

void main() {
  testWidgets('shows the app name', (tester) async {
    await tester.pumpWidget(const Repsilon());
    expect(find.text('Repsilon'), findsOneWidget);
  });
}
