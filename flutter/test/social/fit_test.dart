import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/account/social_model.dart';

import 'package:repsilon/stretch_ui/parts.dart' show PageFrame;

import '../stretch_ui/sweep.dart';
import 'account_golden_test.dart';
import 'people.dart';

void main() {
  testWidgets('Account fits every width and text size', (tester) async {
    await sweep(tester, account());
    await sweep(
      tester,
      PageFrame(
        children: [
          AccountRows(
            ui: const AccountUi(
              signedIn: true,
              email: 'sam@example.com',
              name: 'Samantha Alexandra Okonkwo-Bartholomew',
              backup: BackupState.diverged,
              seq: 123456,
              notice: 'No connection, so your backup was not deleted.',
            ),
            started: true,
            onSignIn: () {},
            onSignOut: () {},
            onBackUp: () {},
            onAsk: (_) {},
          ),
        ],
      ),
    );
  });

  testWidgets('Social fits every width and text size', (tester) async {
    await sweep(tester, socialTab(social));
    await sweep(
      tester,
      socialTab(
        const SocialUi(
          circle: Circle(
            name: 'Maximiliana Bartholomew Okonkwo',
            code: '7K3M9QAZ',
            friends: [jo],
            incoming: [(id: 'r2', name: 'Maximiliana Bartholomew')],
            outgoing: ['o1'],
          ),
          sentTo: {'o1': 'Q4RT8WXY'},
          about: 'f2',
          busy: SocialBusy.removing,
        ),
      ),
    );
  });

  testWidgets('the compare chart fits every width and text size', (
    tester,
  ) async {
    await sweep(
      tester,
      friend(),
      prepare: () async {
        await tester.tap(find.text('Squat').first);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('Strength fits every width and text size', (tester) async {
    await sweep(tester, strength());
    await sweep(tester, strength(birthYear: null));
  });
}
