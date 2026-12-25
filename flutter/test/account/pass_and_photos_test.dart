import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/log/app_state.dart';

import '../history/fixtures.dart' show app, now;
import 'account_tab_test.dart' show storeOf;
import 'keep_fixtures.dart' as keep;

final class _Taps {
  final said = <String>[];
}

Future<Widget> _page(
  _Taps taps, {
  List<GymPass> passes = const [],
  int photos = 0,
  int hidden = 0,
}) async {
  final store = await storeOf(passes);
  return app(
    AccountTab(
      key: UniqueKey(),
      ui: null,
      onAccount: () {},
      state: AppState(),
      female: false,
      birthYear: null,
      today: now.date,
      onLift: (_) {},
      onStrength: () {},
      friends: null,
      onFriend: (_) {},
      onCompare: () {},
      passes: store.passes,
      lastPass: store.lastId,
      onPassShown: store.shown,
      onPass: (p) => taps.said.add('pass ${p.gym}'),
      onPasses: () => taps.said.add('passes'),
      onAddPass: () => taps.said.add('add'),
      photos: photos,
      hiddenPhotos: hidden,
      onPhotos: () => taps.said.add('photos'),
    ),
  );
}

void main() {
  testWidgets('with one pass and photos: the pass shows under its gym\'s name '
      'without a count, a tap opens it, Gym passes opens the list, and the '
      'photos row opens Progress photos', (tester) async {
    final taps = _Taps();
    await tester.pumpWidget(await _page(taps, passes: [keep.pass], photos: 3));
    await tester.pumpAndSettle();
    expect(find.byType(PassPager), findsOneWidget);
    expect(find.text('Northside Barbell Club'), findsOneWidget);
    expect(find.text('1 of 1'), findsNothing);
    expect(find.text('Add gym pass'), findsNothing);
    expect(find.text('3 photos'), findsOneWidget);
    await tester.tap(find.byType(PageView));
    await tester.tap(find.text('Gym passes'));
    await tester.ensureVisible(find.text('Progress photos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progress photos'));
    expect(taps.said, ['pass Northside Barbell Club', 'passes', 'photos']);
  });

  testWidgets('with several passes the one shown says which of how many it '
      'is', (tester) async {
    await tester.pumpWidget(
      await _page(_Taps(), passes: [keep.climbing, keep.pass, keep.pool]),
    );
    await tester.pumpAndSettle();
    expect(find.text(keep.climbing.gym), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
  });

  testWidgets('without a pass or photos: the title is Account, one row adds a '
      'pass, and the photos row has no count', (tester) async {
    final taps = _Taps();
    await tester.pumpWidget(await _page(taps));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    expect(find.byType(PassPager), findsNothing);
    expect(find.text('Gym passes'), findsNothing);
    expect(find.textContaining(RegExp(r'\d')), findsNothing);
    await tester.tap(find.text('Add gym pass'));
    await tester.tap(find.text('Progress photos'));
    expect(taps.said, ['add', 'photos']);
  });

  test('the photos row counts what shows and what needs access', () {
    expect(photoCount(0, 0), isNull);
    expect(photoCount(1, 0), '1 photo');
    expect(photoCount(12, 0), '12 photos');
    expect(photoCount(0, 1), '1 needs access');
    expect(photoCount(12, 3), '12 photos, 3 need access');
  });
}
