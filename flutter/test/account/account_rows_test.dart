import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import '../social/people.dart';
import '../stretch_ui/harness.dart';

final calls = <String>[];

Future<void> show(
  WidgetTester tester,
  AccountUi ui, {
  bool started = true,
}) async {
  calls.clear();
  surface(tester, 360, 1400);
  await tester.pumpWidget(
    app(
      AccountRows(
        ui: ui,
        started: started,
        onSignIn: () => calls.add('signIn'),
        onSignOut: () => calls.add('signOut'),
        onBackUp: () => calls.add('backUp'),
        onAsk: (a) => calls.add(a.name),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Color colorOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color!;

Future<void> tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

final p = darkLook;

void main() {
  testWidgets('account.signed-out: sign in and the notice, no footer', (
    tester,
  ) async {
    await show(
      tester,
      const AccountUi(notice: 'No connection, so you are not signed in.'),
    );
    expect(
      find.text(
        'Optional: signing in backs up your log and lets you add friends. Everything else works the same without it.',
      ),
      findsNothing,
    );
    expect(
      find.text('No connection, so you are not signed in.'),
      findsOneWidget,
    );
    await tap(tester, 'Sign in with Google');
    expect(calls, ['signIn']);

    await show(tester, const AccountUi(busy: AccountBusy.signingIn));
    expect(find.text('Sign in with Google'), findsNothing);
    await tap(tester, 'Signing in…');
    expect(calls, isEmpty);
  });

  testWidgets('account.who: the name over the email, or what there is', (
    tester,
  ) async {
    await show(tester, signedIn);
    expect(find.text('Sam Lifter'), findsOneWidget);
    expect(find.text(breakable('sam@example.com')), findsOneWidget);
    await show(
      tester,
      const AccountUi(signedIn: true, email: 'sam@example.com'),
    );
    expect(find.text(breakable('sam@example.com')), findsOneWidget);
    await show(tester, const AccountUi(signedIn: true));
    expect(find.text('Signed in'), findsOneWidget);
  });

  testWidgets('account.backup: back up now, sign in again, or wait', (
    tester,
  ) async {
    await show(tester, signedIn);
    expect(find.text('Last backed up Mon, Nov 30, 6:42 PM.'), findsOneWidget);
    await tap(tester, 'Back up now');
    expect(calls, ['backUp']);

    await show(tester, const AccountUi(signedIn: true));
    expect(find.text('Not backed up yet.'), findsOneWidget);

    await show(
      tester,
      const AccountUi(signedIn: true, backup: BackupState.expired),
    );
    await tap(tester, 'Sign in again');
    expect(calls, ['signIn']);
    expect(
      colorOf(
        tester,
        backupLine(
          const AccountUi(signedIn: true, backup: BackupState.expired),
        ),
      ),
      p.red,
    );

    for (final b in [
      BackupState.offline,
      BackupState.unavailable,
      BackupState.serverBusy,
    ]) {
      await show(tester, AccountUi(signedIn: true, backup: b));
      await tap(tester, 'Back up now');
      expect(calls, isEmpty, reason: b.name);
      expect(colorOf(tester, 'Back up now'), p.fg, reason: b.name);
    }

    await show(
      tester,
      const AccountUi(signedIn: true, busy: AccountBusy.backingUp),
    );
    expect(find.text('Backing up…'), findsOneWidget);
    expect(find.text('Back up now'), findsNothing);
  });

  testWidgets('account.restore: the row asks first, and hides while off', (
    tester,
  ) async {
    await show(tester, signedIn);
    expect(
      find.text('Replaces everything logged on this phone.'),
      findsOneWidget,
    );
    await tap(tester, 'Restore from backup');
    expect(calls, ['restore']);

    await show(
      tester,
      const AccountUi(signedIn: true, busy: AccountBusy.restoring),
    );
    expect(find.text('Restoring…'), findsOneWidget);

    await show(
      tester,
      const AccountUi(signedIn: true, backup: BackupState.off),
    );
    expect(find.text('Restore from backup'), findsNothing);
  });

  testWidgets(
    'account.diverged: use the backup, or keep the phone once started',
    (tester) async {
      const ui = AccountUi(
        signedIn: true,
        backup: BackupState.diverged,
        seq: 812,
      );
      await show(tester, ui);
      expect(
        find.text(
          "This phone's log and your backup of 812 entries differ. Choose which to keep.",
        ),
        findsOneWidget,
      );
      expect(find.text('Back up now'), findsNothing);
      await tap(tester, 'Use the backup');
      await tap(tester, "Keep this phone's log");
      expect(calls, ['restore', 'usePhone']);

      await show(tester, ui, started: false);
      expect(
        find.text(
          'You have a backup of 812 entries. Restore it to use it on this phone.',
        ),
        findsOneWidget,
      );
      expect(find.text("Keep this phone's log"), findsNothing);
    },
  );

  testWidgets('account.notice: under its own group', (tester) async {
    const restored = 'Restored 812 log entries from your backup.';
    await show(
      tester,
      const AccountUi(
        signedIn: true,
        notice: restored,
        noticeFrom: AccountBusy.restoring,
      ),
    );
    expect(
      tester.getTopLeft(find.text(restored)).dy,
      lessThan(tester.getTopLeft(find.text('Sign out')).dy),
    );

    const deleted = 'No connection, so your backup was not deleted.';
    await show(
      tester,
      const AccountUi(
        signedIn: true,
        notice: deleted,
        noticeFrom: AccountBusy.deleting,
      ),
    );
    expect(
      tester.getTopLeft(find.text(deleted)).dy,
      greaterThan(tester.getTopLeft(find.text('Delete account')).dy),
    );
  });

  testWidgets('account.sign-out: the row, no footer', (tester) async {
    await show(tester, signedIn);
    expect(
      find.text('Signing out keeps your backup and your log on this phone.'),
      findsNothing,
    );
    await tap(tester, 'Sign out');
    expect(calls, ['signOut']);
  });

  testWidgets('account.deletes: both in red, each asking first', (
    tester,
  ) async {
    await show(tester, signedIn);
    expect(colorOf(tester, 'Delete backup'), p.red);
    expect(colorOf(tester, 'Delete account'), p.red);
    await tap(tester, 'Delete backup');
    await tap(tester, 'Delete account');
    expect(calls, ['deleteBackup', 'deleteAccount']);

    await show(
      tester,
      const AccountUi(signedIn: true, busy: AccountBusy.deleting),
    );
    expect(find.text('Deleting…'), findsOneWidget);
  });

  testWidgets('account.busy-fade: the other rows fade and go inert', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      const AccountUi(signedIn: true, busy: AccountBusy.backingUp),
    );
    expect(colorOf(tester, 'Sign out'), withAlpha(p.accent, 0.4));
    expect(colorOf(tester, 'Delete backup'), withAlpha(p.red, 0.4));
    expect(colorOf(tester, 'Restore from backup'), withAlpha(p.accent, 0.4));
    expect(
      tester.getSemantics(find.text('Sign out')),
      isSemantics(label: 'Sign out', isEnabled: false, hasEnabledState: true),
    );
    for (final t in [
      'Sign out',
      'Delete backup',
      'Delete account',
      'Restore from backup',
    ]) {
      await tap(tester, t);
    }
    expect(calls, isEmpty);
    handle.dispose();
  });

  testWidgets('sheets.account: each question, Cancel or its action', (
    tester,
  ) async {
    for (final ask in AccountAsk.values) {
      final said = <String>[];
      surface(tester, 360, 800);
      await tester.pumpWidget(
        app(
          AccountSheet(
            ask,
            onCancel: () => said.add('cancel'),
            onConfirm: () => said.add('confirm'),
          ),
        ),
      );
      expect(find.text(ask.title), findsOneWidget);
      expect(find.text(ask.body), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.tap(find.text(ask.action));
      expect(said, ['cancel', 'confirm'], reason: ask.name);
    }
    expect(
      [for (final a in AccountAsk.values) (a.title, a.action)],
      [
        ('Restore from backup?', 'Restore backup'),
        ("Keep this phone's log?", 'Replace backup'),
        ('Delete your backup?', 'Delete backup'),
        ('Delete your account?', 'Delete account'),
      ],
    );
  });

  group('onboarding', () {
    Future<List<String>> step(
      WidgetTester tester,
      AccountUi ui, {
      bool started = false,
      bool reading = false,
    }) async {
      final said = <String>[];
      surface(tester, 360, 800);
      await tester.pumpWidget(
        app(
          Column(
            children: [
              AccountStepRows(ui: ui, started: started),
              ...accountStepActions(
                ui: ui,
                started: started,
                reading: reading,
                onNext: () => said.add('next'),
                onSignIn: () => said.add('signIn'),
                onRestore: () => said.add('restore'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      return said;
    }

    testWidgets('onboarding.account: Start fresh and Sign in', (tester) async {
      final said = await step(tester, const AccountUi());
      expect(
        find.text(
          'Uses your Google account. You can sign in later in Settings.',
        ),
        findsNothing,
      );
      await tester.tap(find.text('Start fresh'));
      await tester.tap(find.text('Sign in'));
      expect(said, ['next', 'signIn']);

      final reading = await step(tester, const AccountUi(), reading: true);
      await tester.tap(find.text('Start fresh'));
      await tester.tap(find.text('Sign in'));
      expect(reading, isEmpty);
    });

    testWidgets('onboarding.account.signed-in: who, and Continue', (
      tester,
    ) async {
      final said = await step(tester, signedIn);
      expect(find.text('Sam Lifter'), findsOneWidget);
      expect(find.text(breakable('sam@example.com')), findsOneWidget);
      expect(find.byType(GlyphIcon), findsOneWidget);
      expect(find.text('Your log is backed up as you train.'), findsNothing);
      await tester.tap(find.text('Continue'));
      expect(said, ['next']);

      final looking = await step(
        tester,
        const AccountUi(signedIn: true, busy: AccountBusy.backingUp),
      );
      await tester.tap(find.text('Looking for a backup…'));
      expect(looking, isEmpty);
    });

    testWidgets('onboarding.account.offer-restore: Start fresh or Restore', (
      tester,
    ) async {
      const ui = AccountUi(
        signedIn: true,
        email: 'sam@example.com',
        backup: BackupState.diverged,
        seq: 40,
      );
      final said = await step(tester, ui);
      expect(
        find.text(
          'You have a backup of 40 entries. Restore it to use it on this phone.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Start fresh'));
      await tester.tap(find.text('Restore backup'));
      expect(said, ['next', 'restore']);
      expect(AccountStepRows.offers(ui, true), isFalse);
    });

    testWidgets('onboarding.account.notice: in red under the rows', (
      tester,
    ) async {
      const n = 'Could not sign in. Try again in a minute.';
      await step(tester, const AccountUi(notice: n));
      expect(colorOf(tester, n), p.red);
    });
  });
}
