import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/platform/share.dart';
import 'package:repsilon/social/friend_screen.dart';
import 'package:repsilon/social/social_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import '../stretch_ui/harness.dart' show FakeCoach;
import '../account/account_model_test.dart' show Server;
import 'harness.dart';

const post = 'POST rest/v1/log_lines';

final day = Programs.of(Programs.gzclp).days.first.id;

List<Event> squat() => [
  SessionStart(sessionId: 's1', program: Programs.gzclp, day: day),
  SetLogged(
    sessionId: 's1',
    exercise: 'squat',
    tier: 't1',
    stage: '5x3',
    setIndex: 1,
    targetReps: 3,
    actualReps: 3,
    targetWeight: 225,
    weight: 225,
    amrap: false,
  ),
  SessionEnd(
    sessionId: 's1',
    program: Programs.gzclp,
    day: day,
    startedAt: now.format(),
    durationSec: 600,
  ),
];

List<Event> cup(int n) => [WaterLogged(id: 'c$n', at: now.format(), ml: 250)];

Future<void> networkReturns(WidgetTester tester) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      networkChannel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('available'),
      ),
      (_) {},
    );

/// Scrolls the Account tab until "Compare with friends" is built.
Future<void> friendsInView(WidgetTester tester) => tester.scrollUntilVisible(
  find.text('Compare with friends'),
  200,
  scrollable: find
      .descendant(
        of: find.byType(AccountTab),
        matching: find.byType(Scrollable),
      )
      .first,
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
      'the Account tab leads to Social and Strength, whose rows open a lift '
      'and the weigh-in sheet', (tester) async {
    final rig = Rig(log: started(), signedIn: true);
    await launch(tester, rig);
    await rig.model.apply(squat());
    await tapLabel(tester, 'Settings');
    expect(find.text('sam@example.com'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tapText(tester, 'Account');
    expect(find.byType(AccountRows), findsNothing);
    await tapLabel(tester, 'Account and backup');
    expect(find.byType(AccountRows), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    await tapLabel(tester, 'Back');

    await friendsInView(tester);
    await tapText(tester, 'Compare with friends');
    expect(find.byType(SocialScreen), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(find.byType(SocialScreen), findsNothing);

    await tapText(tester, 'No total yet');
    expect(find.byType(StrengthScreen), findsOneWidget);
    expect(
      find.text(
        'Log your body weight with the + in the tab bar to see percentiles.',
      ),
      findsNothing,
    );
    expect(find.text('Log weight'), findsNothing);
    await rig.model.apply(
      Commands.logBodyWeight(rig.model.state, null, rig.model.now(), 180),
    );
    await settle(tester);
    expect(rig.model.state.bodyWeights, hasLength(1));
    await tapText(tester, 'Squat');
    expect(find.byType(LiftScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('the Progress and Exercises tabs show History and Exercises, '
      'and a row there opens its lift', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await rig.model.apply(squat());
    await tapText(tester, 'Progress');
    expect(find.byType(HistoryScreen).hitTestable(), findsOneWidget);

    await tapText(tester, 'Exercises');
    expect(find.byType(HistoryScreen).hitTestable(), findsNothing);
    expect(find.byType(ExercisesScreen).hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Squat'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ExercisesScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapText(tester, 'Squat');
    expect(find.byType(LiftScreen), findsOneWidget);
  });

  testWidgets('social.share-code: Share sends the invite to the share sheet', (
    tester,
  ) async {
    final shared = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shareChannel,
      (call) async => shared.add('${call.method} ${call.arguments}'),
    );
    final rig = Rig(
      log: started(),
      signedIn: true,
      server: Server(
        rows: {
          'profiles': '[{"display_name":"Sam"}]',
          'friend_codes': '[{"code":"7K3M9QAZ"}]',
        },
      ),
    );
    await launch(tester, rig);
    await tapText(tester, 'Account');
    await friendsInView(tester);
    await tapText(tester, 'Compare with friends');
    await tapText(tester, 'Share');
    expect(shared, [
      'text Add me as a friend in Repsilon with my friend code 7K3M-9QAZ.',
    ]);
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
        color: darkLook.accent,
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

  testWidgets('bg.resume: coming back re-reads notification permission, '
      'resets reminders and backs up what waits', (tester) async {
    final rig = Rig(log: started(), signedIn: true, allowed: false);
    await launch(tester, rig);
    await tapLabel(tester, 'Settings');
    expect(find.text('Allow notifications'), findsOneWidget);
    await rig.model.apply(cup(1));
    rig.server.sent.clear();
    rig.alarms.reminders.clear();
    rig.alarms.allowed = true;
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump(const Duration(seconds: 1));
    expect(rig.server.sent, contains(post));
    expect(rig.alarms.reminders, isNotEmpty);
    expect(find.text('Allow notifications'), findsNothing);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('shell.push: the window color lies under every page, as '
      'the Kotlin window background does', (tester) async {
    await launch(tester, Rig(log: started()));
    final under = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == Shades.window,
    );
    expect(under, findsOneWidget);
    expect(tester.getSize(under), tester.view.physicalSize / 2);
  });
}
