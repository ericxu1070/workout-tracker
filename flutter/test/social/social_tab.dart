import 'package:flutter/widgets.dart';
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/social_model.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/social/friend_screen.dart';
import 'package:repsilon/social/social_screen.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';
import 'package:repsilon/ui/components.dart' show PageFrame;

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
