import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/account/social_model.dart';
import 'package:repsilon/social/social_screen.dart';
import 'package:repsilon/social/social_sheets.dart';
import 'package:repsilon/social/social_text.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart';
import 'people.dart';

final calls = <String>[];

Widget screen(SocialUi ui, {AccountUi account = signedIn, bool shown = true}) =>
    SocialScreen(
      account: account,
      ui: ui,
      shown: shown,
      onShow: () => calls.add('show'),
      onSignIn: () => calls.add('signIn'),
      onSetName: (n) => calls.add('name $n'),
      onAsk: (a) => calls.add(switch (a) {
        AddFriend() => 'add',
        Rename(:final name) => 'rename $name',
        AcceptRequest(:final person) => 'accept ${person.id}',
        RemoveFriend(:final person) => 'remove ${person.id}',
        DeclineRequest(:final person) => 'decline ${person.id}',
      }),
      onCancel: (id) => calls.add('cancel $id'),
      onOpen: (id) => calls.add('open $id'),
      onShare: (c) => calls.add('share $c'),
    );

Future<void> show(
  WidgetTester tester,
  SocialUi ui, {
  AccountUi account = signedIn,
  bool shown = true,
  double width = 360,
  double scale = 1,
}) async {
  calls.clear();
  surface(tester, width, 800);
  await tester.pumpWidget(
    app(
      screen(ui, account: account, shown: shown),
      width: width,
      scale: scale,
    ),
  );
  await whole(tester);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Color colorOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color!;

final p = Palettes.darkBlue;

void main() {
  testWidgets('social.signed-out: one line and Sign in', (tester) async {
    await show(
      tester,
      const SocialUi(),
      account: const AccountUi(
        notice: 'No connection, so you are not signed in.',
      ),
    );
    expect(find.text('Social'), findsOneWidget);
    expect(
      find.text(
        "Add friends by code to see each other's lifts and compare your best sets.",
      ),
      findsOneWidget,
    );
    expect(
      find.text('No connection, so you are not signed in.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Sign in with Google'));
    expect(calls, ['signIn']);

    await show(
      tester,
      const SocialUi(),
      account: const AccountUi(busy: AccountBusy.signingIn),
    );
    await tap(tester, find.text('Signing in…'));
    expect(calls, isEmpty);
  });

  testWidgets('social.reads-when-shown: only on screen and signed in', (
    tester,
  ) async {
    await show(tester, social, shown: false);
    expect(calls, isEmpty);
    await tester.pumpWidget(app(screen(social)));
    await tester.pump();
    expect(calls, ['show']);
    await tester.pumpWidget(app(screen(social)));
    await tester.pump();
    expect(calls, ['show']);

    await show(tester, const SocialUi(), account: const AccountUi());
    expect(calls, isEmpty);
  });

  testWidgets('social.loading: never an empty list before the first read', (
    tester,
  ) async {
    await show(tester, const SocialUi(loading: true));
    expect(find.text('Loading friends…'), findsOneWidget);
    expect(find.text('Friends'), findsNothing);
    expect(find.text('Add a friend'), findsNothing);
  });

  testWidgets('social.problem: Try again, or Sign in again, over why', (
    tester,
  ) async {
    await show(tester, const SocialUi(problem: SocialProblem.offline));
    expect(
      find.text('No connection, so friends could not load.'),
      findsOneWidget,
    );
    calls.clear();
    await tap(tester, find.text('Try again'));
    expect(calls, ['show']);

    await show(
      tester,
      const SocialUi(circle: circle, problem: SocialProblem.unavailable),
    );
    expect(
      find.text('The server did not answer, so this may be out of date.'),
      findsOneWidget,
    );
    expect(find.text('Alex'), findsOneWidget);

    await show(tester, const SocialUi(problem: SocialProblem.expired));
    expect(
      find.text('Signed out on the server. Sign in again to see friends.'),
      findsOneWidget,
    );
    calls.clear();
    await tap(tester, find.text('Sign in again'));
    expect(calls, ['signIn']);
  });

  testWidgets('social.name-step: prefilled, saved once clean', (tester) async {
    await show(
      tester,
      const SocialUi(
        circle: Circle(),
        notice: 'No connection, so your name was not saved.',
      ),
    );
    expect(
      find.text(
        'Choose the name friends see beside your lifts. Saving it gives you a friend code to share.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sam Lifter'), findsOneWidget);
    expect(
      colorOf(tester, 'No connection, so your name was not saved.'),
      p.red,
    );
    calls.clear();
    await tap(tester, find.text('Save name'));
    expect(calls, ['name Sam Lifter']);

    await tester.enterText(find.byType(EditableText), '   ');
    await tester.pumpAndSettle();
    calls.clear();
    await tap(tester, find.text('Save name'));
    expect(calls, isEmpty);

    await show(
      tester,
      const SocialUi(circle: Circle(), busy: SocialBusy.saving),
    );
    expect(find.text('Saving…'), findsOneWidget);
  });

  testWidgets('social.notice: in red over the groups', (tester) async {
    const n = 'No one has that code. Check it with your friend.';
    await show(tester, const SocialUi(circle: circle, notice: n));
    expect(colorOf(tester, n), p.red);
    expect(
      tester.getTopLeft(find.text(n)).dy,
      lessThan(tester.getTopLeft(find.text('Requests')).dy),
    );
  });

  testWidgets('social.requests: Decline and Accept, busy on its row only', (
    tester,
  ) async {
    await show(tester, social);
    expect(
      find.text('A name is what its sender typed, not proof of who they are.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Decline'));
    await tap(tester, find.text('Accept'));
    expect(calls, ['show', 'decline r1', 'accept r1']);

    await show(
      tester,
      const SocialUi(circle: circle, about: 'r1', busy: SocialBusy.accepting),
    );
    expect(find.text('Accepting…'), findsOneWidget);
    expect(find.text('Decline'), findsNothing);

    await show(tester, const SocialUi(circle: Circle(name: 'Sam')));
    expect(find.text('Requests'), findsNothing);
  });

  testWidgets('social.friends: rows open, 50 at a time, then Add a friend', (
    tester,
  ) async {
    await show(tester, social);
    expect(find.text(wrapping(jo.name)), findsOneWidget);
    await tap(tester, find.text('Alex'));
    await tap(tester, find.text('Add a friend'));
    expect(calls, ['show', 'open f1', 'add']);

    await show(
      tester,
      const SocialUi(circle: circle, about: 'f1', busy: SocialBusy.removing),
    );
    expect(find.text('Removing…'), findsOneWidget);

    final many = Circle(
      name: 'Sam',
      code: '7K3M9QAZ',
      friends: [for (var i = 0; i < 120; i++) (id: 'm$i', name: 'Friend $i')],
    );
    await show(tester, SocialUi(circle: many));
    expect(find.text('Friend 49'), findsOneWidget);
    expect(find.text('Friend 50'), findsNothing);
    await tap(tester, find.text('Show more'));
    await whole(tester);
    expect(find.text('Friend 99'), findsOneWidget);
    await tap(tester, find.text('Show more'));
    await whole(tester);
    expect(find.text('Friend 119'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('social.friends-empty: only Add a friend, and what is shared', (
    tester,
  ) async {
    await show(
      tester,
      const SocialUi(
        circle: Circle(name: 'Sam', code: '7K3M9QAZ'),
      ),
    );
    expect(find.text('Add a friend'), findsOneWidget);
    expect(
      find.text(
        'Friends see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM. Never your food, water or body weight.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('social.sent: codes sent from here, else another phone', (
    tester,
  ) async {
    await show(tester, social);
    expect(find.text('Q4RT-8WXY'), findsOneWidget);
    expect(find.text('Sent from another phone'), findsOneWidget);
    expect(find.text('Nothing is shared until they accept.'), findsOneWidget);
    await tap(tester, find.text('Cancel').first);
    expect(calls, ['show', 'cancel o1']);

    await show(tester, const SocialUi(circle: Circle(name: 'Sam')));
    expect(find.text('Sent requests'), findsNothing);
  });

  testWidgets('social.you: the code with Share, and the name', (tester) async {
    await show(tester, social);
    expect(find.text('Friend code'), findsOneWidget);
    expect(find.text('7K3M-9QAZ'), findsOneWidget);
    expect(
      find.text('Give your code to a friend so they can send you a request.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Share'));
    await tap(tester, find.text('Name'));
    expect(calls, ['show', 'share 7K3M9QAZ', 'rename Sam']);
    expect(
      shareText('7K3M9QAZ'),
      'Add me as a friend in Repsilon with my friend code 7K3M-9QAZ.',
    );

    await show(tester, const SocialUi(circle: Circle(name: 'Sam')));
    expect(find.text('No code yet'), findsOneWidget);
    expect(find.text('Share'), findsNothing);
  });

  testWidgets('social.sharing-line: one footer, or none', (tester) async {
    await show(tester, social);
    expect(sharingLine(signedIn), isNull);
    const off = AccountUi(signedIn: true, backup: BackupState.off);
    await show(tester, social, account: off);
    expect(find.text(sharingLine(off)!), findsOneWidget);
  });

  testWidgets('social.beside-wrap: pills move under a name that will not fit', (
    tester,
  ) async {
    const long = Circle(
      name: 'Sam',
      code: '7K3M9QAZ',
      incoming: [(id: 'r1', name: 'Maximiliana-Bartholomew')],
    );
    await show(tester, social);
    final name = tester.getRect(find.text('Riley'));
    final accept = tester.getRect(find.text('Accept'));
    expect(accept.top, lessThan(name.bottom));

    await show(tester, const SocialUi(circle: long), width: 320, scale: 2);
    final under = tester.getRect(
      find.text(wrapping('Maximiliana-Bartholomew')),
    );
    final pill = tester.getRect(find.text('Accept'));
    expect(pill.top, greaterThanOrEqualTo(under.bottom));
  });

  group('sheets', () {
    Future<List<String>> sheet(
      WidgetTester tester,
      SocialAsk ask, {
      SocialUi ui = social,
    }) async {
      final said = <String>[];
      surface(tester, 360, 800);
      await tester.pumpWidget(
        app(
          SocialSheetContent(
            ask: ask,
            ui: ui,
            onClose: () => said.add('close'),
            onSend: (c) => said.add('send $c'),
            onRename: (n) => said.add('rename $n'),
            onAccept: (x) => said.add('accept ${x.id}'),
            onRemove: (x) => said.add('remove ${x.id}'),
            onDecline: (x) => said.add('decline ${x.id}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return said;
    }

    testWidgets('social.sheet.add: a code field and Send request', (
      tester,
    ) async {
      final said = await sheet(tester, const AddFriend());
      expect(find.text('Add a friend'), findsOneWidget);
      expect(find.text(sendConsent), findsOneWidget);
      await tester.tap(find.text('Send request'));
      expect(said, isEmpty);
      await tester.enterText(find.byType(EditableText), '7k3m 9qaz');
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.controller.text, '7k3m 9qaz');
      expect(
        field.controller
            .buildTextSpan(
              context: tester.element(find.byType(EditableText)),
              withComposing: false,
            )
            .toPlainText(),
        '7K3M 9QAZ',
      );
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      await tester.tap(find.text('Send request'));
      await tester.tap(find.text('Cancel'));
      expect(said, ['send 7K3M9QAZ', 'close']);

      await sheet(
        tester,
        const AddFriend(),
        ui: const SocialUi(
          circle: circle,
          busy: SocialBusy.sending,
          notice: 'That is your own code.',
        ),
      );
      expect(find.text('Sending…'), findsOneWidget);
      expect(colorOf(tester, 'That is your own code.'), p.red);
    });

    testWidgets('social.sheet.rename: the name field and Save name', (
      tester,
    ) async {
      final said = await sheet(tester, const Rename('Sam'));
      expect(find.text('Change your name'), findsOneWidget);
      expect(
        find.text('Friends see this name beside your lifts.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(EditableText), '  Samantha ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save name'));
      expect(said, ['rename Samantha']);
    });

    testWidgets('social.sheet.accept: the consent naming them', (tester) async {
      final said = await sheet(tester, const AcceptRequest(riley));
      expect(
        find.text('Accept the request from ${iso('Riley')}?'),
        findsOneWidget,
      );
      expect(find.text(acceptConsent('Riley')), findsOneWidget);
      await tester.tap(find.text('Accept'));
      expect(said, ['accept r1']);
    });

    testWidgets('social.sheet.remove: Remove friend, destructive', (
      tester,
    ) async {
      final said = await sheet(tester, const RemoveFriend(alex));
      expect(find.text('Remove ${iso('Alex')}?'), findsOneWidget);
      expect(
        find.text(
          "You stop seeing each other's lifts at once. ${iso('Alex')} can send you a request again with your code.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Remove friend'));
      expect(said, ['remove f1']);
    });

    testWidgets('social.sheet.decline: Decline, destructive', (tester) async {
      final said = await sheet(tester, const DeclineRequest(riley));
      expect(find.text("Decline ${iso('Riley')}'s request?"), findsOneWidget);
      expect(
        find.text(
          'Nothing is shared. ${iso('Riley')} can send you a request again with your code.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.tap(find.text('Decline'));
      expect(said, ['close', 'decline r1']);
    });
  });
}
