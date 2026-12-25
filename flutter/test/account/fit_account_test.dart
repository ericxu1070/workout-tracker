import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/log/app_state.dart';

import '../stretch_ui/sweep.dart';
import 'account_tab_test.dart' show friends, passes, storeOf, tab;

void main() {
  for (final (name, state, who, held) in [
    ('friends and two passes', null, friends, passes),
    (
      'no friends, no lifts, no pass',
      AppState(),
      <FriendCompare>[],
      <GymPass>[],
    ),
    ('one friend', null, friends.take(1).toList(), passes.take(1).toList()),
  ]) {
    testWidgets('Account with $name fits every width and text size', (
      tester,
    ) async {
      await sweep(
        tester,
        tab(await storeOf(held), state: state, friends: who),
        mayCut: {for (final p in passes) p.number},
      );
    });
  }
}
