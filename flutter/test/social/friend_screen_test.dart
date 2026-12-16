import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/account/social_model.dart';
import 'package:repsilon/social/friend_screen.dart';
import 'package:repsilon/social/social_screen.dart';
import 'package:repsilon/social/social_text.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart';
import 'people.dart';

final calls = <String>[];

Widget page(SocialUi ui, {AccountUi account = signedIn, String id = 'f1'}) =>
    FriendScreen(
      account: account,
      ui: ui,
      id: id,
      mine: mine,
      offsetOf: (_) => -8 * 3600,
      onBack: () => calls.add('back'),
      onLoad: () => calls.add('load'),
      onAsk: (a) => calls.add(switch (a) {
        RemoveFriend(:final person) => 'remove ${person.id}',
        _ => 'other',
      }),
      onSignIn: () => calls.add('signIn'),
    );

Future<void> show(
  WidgetTester tester,
  SocialUi ui, {
  AccountUi account = signedIn,
  String id = 'f1',
}) async {
  calls.clear();
  surface(tester, 360, 800);
  await tester.pumpWidget(app(page(ui, account: account, id: id)));
  await whole(tester);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('friend.screen: the score, who leads, and Remove friend', (
    tester,
  ) async {
    await show(tester, withAlex);
    final ms = matchups(mine, alexLifts);
    expect(ms, isNotEmpty);
    expect(find.text('Alex'), findsWidgets);
    expect(find.text(score(ms)), findsOneWidget);
    expect(find.text(leadSentence(ms, 'Alex')), findsOneWidget);
    expect(find.text(closest(ms)!), findsOneWidget);
    expect(find.text('Best estimated 1RM, lb'), findsOneWidget);
    expect(
      find.text("You stop seeing each other's lifts at once."),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.text('Remove friend')).style!.color,
      Palettes.darkBlue.red,
    );
    await tap(tester, find.text('Remove friend'));
    expect(calls, ['load', 'remove f1']);
  });

  testWidgets('friend.loading: loading, then the problem row', (tester) async {
    await show(tester, social);
    expect(calls, ['load']);
    expect(find.text('Loading lifts…'), findsOneWidget);

    await show(
      tester,
      const SocialUi(
        circle: circle,
        friendId: 'f1',
        friendProblem: SocialProblem.offline,
      ),
    );
    expect(
      find.text(
        problemLine(SocialProblem.offline, expired: false, stale: false),
      ),
      findsOneWidget,
    );
    await tap(tester, find.text('Try again'));
    expect(calls, ['load']);
  });

  testWidgets('friend.not-friends: signed out or no longer friends', (
    tester,
  ) async {
    for (final (ui, account, id) in [
      (withAlex, const AccountUi(), 'f1'),
      (social, signedIn, 'gone'),
    ]) {
      await show(tester, ui, account: account, id: id);
      expect(find.text('Not friends'), findsOneWidget);
      expect(
        find.text('You no longer share lifts with this person.'),
        findsOneWidget,
      );
      calls.clear();
      await tap(tester, find.text('Back to Social'));
      expect(calls, ['back']);
    }
  });

  testWidgets('friend.no-common: no lifts in common yet', (tester) async {
    await show(
      tester,
      SocialUi(
        circle: circle,
        friendId: 'f1',
        friendLifts: [FriendLift('f1', 'x', 'yoga', 'Yoga', liftsNow, 10)],
      ),
    );
    expect(
      find.text(
        'You and ${iso('Alex')} have no lifts in common yet. Lifts pair up when you both log the same exercise.',
      ),
      findsOneWidget,
    );
    expect(find.byType(LeadBars), findsNothing);
  });

  testWidgets('friend.lead-bars.a11y: each bar says who leads', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, withAlex);
    final ms = matchups(mine, alexLifts);
    for (final m in ms) {
      final says = m.margin > 0
          ? 'You lead by ${m.margin} lb'
          : m.margin < 0
          ? '${iso('Alex')} leads by ${-m.margin} lb'
          : 'Even';
      expect(
        tester
            .getSemantics(
              find.byWidgetPredicate(
                (w) => w is SplitBar && w.m.exercise == m.exercise,
              ),
            )
            .label
            .split('\n'),
        contains(says),
        reason: m.exercise,
      );
    }
    expect({for (final m in ms) m.margin.sign}, {1, 0, -1});
    handle.dispose();
  });

  testWidgets('friend.trend: a tapped lift opens its weekly chart', (
    tester,
  ) async {
    await show(tester, withAlex);
    const foot =
        'Each point is the best of a week, over the last 52 weeks at most.';
    expect(find.byType(TrendChart).hitTestable(), findsNothing);
    final first = matchups(mine, alexLifts).first;
    await tap(tester, find.text(first.name).first);
    expect(find.byType(TrendChart).hitTestable(), findsOneWidget);
    expect(find.text(foot).hitTestable(), findsOneWidget);
    final chart = tester.widget<TrendChart>(find.byType(TrendChart).first);
    expect(chart.them, short('Alex'));
    expect(chart.title, first.name);
    await tap(tester, find.text(first.name).first);
    expect(find.byType(TrendChart).hitTestable(), findsNothing);
  });

  testWidgets('friend.lead-bars: a name that fits at 100% text shows whole at '
      '200%, and a longer one ends in an ellipsis on one line', (tester) async {
    for (final (name, fits) in [
      ('Alexandra', true),
      ('Jo Smith-Delacroix-Hernandez', false),
    ]) {
      final ui = SocialUi(
        circle: Circle(
          name: 'Sam',
          code: '7K3M9QAZ',
          friends: [(id: 'f1', name: name)],
        ),
        friendId: 'f1',
        friendLifts: alexLifts,
      );
      for (final scale in [1.0, 2.0]) {
        surface(tester, 320, 3000);
        await tester.pumpWidget(app(page(ui), width: 320, scale: scale));
        await whole(tester);
        await tester.pumpAndSettle();
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byWidgetPredicate((w) => w is SizedBox && w.width == 64),
            matching: find.text(name),
          ),
        );
        expect(p.didExceedMaxLines, !fits, reason: '$name at $scale');
        final lines = {
          for (final b in p.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: name.length),
          ))
            b.top,
        };
        expect(lines, hasLength(1), reason: '$name at $scale');
      }
    }
  });
}
