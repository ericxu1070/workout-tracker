import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';

import '../history/fixtures.dart';
import 'exercises_test.dart' show liftOf, show;

void main() {
  testWidgets('a one-sided hold\'s longest hold is its longer side', (
    tester,
  ) async {
    final r = empty();
    await r.apply(Commands.setupLight(AppState()));
    await r.apply(
      Commands.quickLog(r.state, 'Side plank', 1, 30, 0, now, right: 25),
    );
    expect(r.state.records, hasLength(1));
    await show(tester, liftOf(r, 'side_plank'));
    expect(
      find.text('longest hold last workout, at 0 lb', findRichText: true),
      findsOneWidget,
    );
    Finder held(int sec) =>
        find.textContaining(RegExp('^$sec\\W+s\$'), findRichText: true);
    expect(held(30), findsOneWidget);
    expect(held(25), findsNothing);
  });
}
