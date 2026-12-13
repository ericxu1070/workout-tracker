import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/social/friend_screen.dart';
import 'package:repsilon/social/social_screen.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart' show FakeCoach;
import '../account/account_model_test.dart' show Server;
import 'harness.dart';

const post = 'POST rest/v1/log_lines';

List<Event> cup(int n) => [WaterLogged(id: 'c$n', at: now.format(), ml: 250)];

Future<void> networkReturns(WidgetTester tester) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      networkChannel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('available'),
      ),
      (_) {},
    );

void main() {
  testWidgets('an append backs up once logging pauses for 20 s, and a '
      'returned network flushes a backup that waits on it', (tester) async {
    final rig = Rig(log: started(), signedIn: true);
    await launch(tester, rig);
    expect(rig.server.sent, contains(post));
    rig.server.sent.clear();

    await rig.model.apply(cup(1));
    await tester.pump(const Duration(seconds: 19));
    expect(rig.server.sent, isNot(contains(post)));
    await tester.pump(const Duration(seconds: 1));
    expect(rig.server.sent, contains(post));
    expect(rig.account.ui.backup, BackupState.idle);

    rig.server
      ..offline = true
      ..sent.clear();
    await rig.model.apply(cup(2));
    await tester.pump(const Duration(seconds: 20));
    expect(rig.account.ui.backup, BackupState.offline);

    rig.server
      ..offline = false
      ..sent.clear();
    await networkReturns(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(rig.server.sent, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(rig.server.sent, contains(post));
    expect(rig.account.ui.backup, BackupState.idle);
  });

  testWidgets('a returned network leaves a backup that does not wait alone', (
    tester,
  ) async {
    final rig = Rig(log: started(), signedIn: true);
    await launch(tester, rig);
    rig.server.sent.clear();
    await networkReturns(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(rig.server.sent, isEmpty);
  });

  testWidgets('settings.account: a carried-over session shows signed in, and '
      'its page leads to Social and Strength', (tester) async {
    final rig = Rig(log: started(), signedIn: true);
    await launch(tester, rig);
    await tapLabel(tester, 'Settings');
    expect(find.text('sam@example.com'), findsOneWidget);

    await tapText(tester, 'Account');
    expect(find.byType(AccountRows), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);

    await tapText(tester, 'Social');
    expect(find.byType(SocialScreen), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(find.byType(SocialScreen), findsNothing);

    await tapText(tester, 'Strength');
    expect(find.byType(StrengthScreen), findsOneWidget);
  });

  testWidgets('settings.account: a sign-in notice clears as the page goes', (
    tester,
  ) async {
    final rig = Rig(log: started(), server: Server()..offline = true);
    await launch(tester, rig);
    await tapLabel(tester, 'Settings');
    await tapText(tester, 'Account');
    await tapText(tester, 'Sign in with Google');
    expect(rig.account.ui.notice, isNotNull);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(rig.account.ui.notice, isNull);
  });

  testWidgets('settings.account: Delete backup asks first, then deletes', (
    tester,
  ) async {
    final rig = Rig(log: started(), signedIn: true);
    await launch(tester, rig);
    await tapLabel(tester, 'Settings');
    await tapText(tester, 'Account');
    await tapText(tester, 'Delete backup');
    expect(find.text(AccountAsk.deleteBackup.title), findsOneWidget);
    rig.server.sent.clear();
    await tapText(tester, AccountAsk.deleteBackup.action);
    expect(rig.server.sent, contains('POST rest/v1/rpc/delete_backup'));
    expect(rig.account.ui.backup, BackupState.off);
  });

  testWidgets('friend: a row on Social opens the friend page, Back returns', (
    tester,
  ) async {
    final rig = Rig(log: started(), signedIn: true);
    final pages = Pages(rig.model, (_) => FakeCoach(), account: rig.account);
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WidgetsApp(
        color: Palettes.darkBlue.accent,
        pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) =>
            PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        home: const SizedBox.expand(),
      ),
    );
    pages.friend(tester.element(find.byType(SizedBox).last), 'f1');
    await settle(tester);
    expect(find.byType(FriendScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(FriendScreen), findsNothing);
  });
}
