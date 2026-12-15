import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../social/people.dart';

final _looks = [
  ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
  ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
  ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
  ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
];

Widget _tab(Palette palette, double scale, List<FriendCompare> friends) =>
    WidgetsApp(
      color: const Color(0xFF000000),
      builder: (context, _) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: RepsilonTheme(
          palette: palette,
          child: AccountTab(
            account: const [],
            state: lifting,
            female: false,
            birthYear: 1990,
            today: const Day(2026, 11, 30),
            onLift: (_) {},
            onStrength: () {},
            friends: friends,
            onFriend: (_) {},
            onCompare: () {},
            onPass: () {},
            onEditPass: () {},
            onPhotos: () {},
          ),
        ),
      ),
    );

Finder _group(String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(Group)).first;

Future<void> _show(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(
    find.text(text),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

void main() {
  final cases = [
    ('account-links', const <FriendCompare>[], 'Compare with friends'),
    (
      'account-friends',
      const <FriendCompare>[(id: 'f1', name: 'Alex', list: [])],
      'Add a friend',
    ),
  ];
  for (final (name, friends, shown) in cases) {
    for (final (look, palette, width, scale) in _looks) {
      testWidgets('$name $look', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 900);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_tab(palette, scale, friends));
        await tester.pump();
        await _show(tester, shown);
        expect(tester.takeException(), isNull);
        await expectLater(
          _group(shown),
          matchesGoldenFile('goldens/$name-$look.png'),
        );
      });
    }
  }
}
