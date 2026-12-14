import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/social_model.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/social/friend_screen.dart';
import 'package:repsilon/social/social_screen.dart';
import 'package:repsilon/social/social_text.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';
import 'package:repsilon/ui/components.dart' show PageFrame;
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart';
import 'people.dart';

Widget account() => PageFrame(
  children: [
    AccountRows(
      ui: signedIn,
      started: true,
      onSignIn: () {},
      onSignOut: () {},
      onBackUp: () {},
      onAsk: (_) {},
    ),
  ],
);

Widget socialTab(SocialUi ui) => SocialScreen(
  account: signedIn,
  ui: ui,
  shown: false,
  onShow: () {},
  onSignIn: () {},
  onSetName: (_) {},
  onAsk: (_) {},
  onCancel: (_) {},
  onOpen: (_) {},
  onShare: (_) {},
);

Widget friend() => FriendScreen(
  account: signedIn,
  ui: withAlex,
  id: alex.id,
  mine: mine,
  offsetOf: (_) => -8 * 3600,
  onBack: () {},
  onLoad: () {},
  onAsk: (_) {},
  onSignIn: () {},
);

Widget strength({int? birthYear = 1990, AppState? state}) => StrengthScreen(
  state: state ?? lifting,
  female: false,
  birthYear: birthYear,
  today: const Day(2026, 11, 30),
  onBack: () {},
  onBirthYear: (_) {},
  onOpen: (_) {},
);

void main() {
  final shots = [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  final screens =
      <(String, Widget Function(), Future<void> Function(WidgetTester)?)>[
        ('account', account, null),
        ('social', () => socialTab(social), null),
        (
          'compare',
          friend,
          (tester) async {
            final first = matchups(mine, alexLifts).first.name;
            await tester.tap(find.text(first).first);
          },
        ),
        ('strength', () => strength(), null),
        (
          'strength-no-body-weight',
          () => strength(state: AppState.fold(const [])),
          null,
        ),
      ];
  for (final (screen, build, prepare) in screens) {
    for (final (name, palette, width, scale) in shots) {
      testWidgets('$screen $name', (tester) async {
        surface(tester, width, 800);
        await tester.pumpWidget(
          app(build(), palette: palette, width: width, scale: scale),
        );
        await tester.pumpAndSettle();
        await prepare?.call(tester);
        await whole(tester);
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/$screen-$name.png'),
        );
      });
    }
  }
}
