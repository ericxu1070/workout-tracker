import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/pages.dart' show AccountKit, FoodKit;
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/celebration.dart';

import '../account/account_model_test.dart' show Server, me;
import '../stretch_ui/harness.dart' show FakeCoach;

/// Monday morning, where every onboarding test's clock stands.
final now = Stamp(Day(2030, 3, 11), 9 * 3600, -7 * 3600);

/// A synthetic started log: GZCLP from four 5RMs, three days back.
List<int> started() {
  final s = Store();
  s.dispatch(
    now.minusDays(3),
    (_) => Commands.setup({
      Lift.squat: 225,
      Lift.bench: 155,
      Lift.deadlift: 275,
      Lift.ohp: 105,
    }, Programs.gzclp),
  );
  return s.bytes;
}

/// The app's side of a test: the log in memory, settings over [prefStore],
/// fake alarms, and an account against a fake [server], signed in when
/// [signedIn].
final class Rig {
  Rig({
    List<int> log = const [],
    PrefStore? prefStore,
    PrefStore? accountStore,
    Server? server,
    bool signedIn = false,
    bool allowed = true,
  }) : prefStore = prefStore ?? MemoryStore(),
       accountStore = accountStore ?? MemoryStore(),
       server = server ?? Server(),
       alarms = FakeAlarms(allowed: allowed) {
    store = Store(log);
    final api = Supabase(
      'https://example.supabase.co',
      'key',
      this.server.call,
    );
    if (signedIn) {
      Account(api, this.accountStore, now: () => now.epochSecond).adopt(
        const Session(
          'a',
          'r',
          1796503600,
          me,
          email: 'sam@example.com',
          name: 'Sam Lifter',
        ),
      );
    }
    model = AppModel(
      store,
      prefs: Prefs(this.prefStore),
      alarms: alarms,
      clock: () => now,
      offsetOf: (_) => now.offset,
    );
    account = AccountModel(
      prefs: this.accountStore,
      api: api,
      bytes: model.bytes,
      state: () => model.state,
      restoreLog: model.restoreText,
      now: model.now,
      offsetOf: model.offsetOf,
      google: () async => (idToken: 'id.token', nonce: 'nonce'),
      forget: () async {},
    );
  }

  final PrefStore prefStore;
  final PrefStore accountStore;
  final Server server;
  final FakeAlarms alarms;
  late final Store store;
  late final AppModel model;
  late final AccountModel account;

  Prefs get prefs => model.prefs;

  List<String> get lines => logLines(store.bytes);
}

/// [rig]'s app as `main` runs it, with [account] in place of its own when
/// given, [width] wide on an 800 dp tall surface.
Future<void> launch(
  WidgetTester tester,
  Rig rig, {
  double width = 360,
  AccountModel? account,
  AccountKit? kept,
  FoodKit? foods,
}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = Size(width * 2, 1600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Repsilon(
      key: ObjectKey(rig),
      model: rig.model,
      account: account ?? rig.account,
      coachOf: (_) => FakeCoach(),
      celebrations: Celebrations(CelebrationPrefs(MemoryStore())),
      kept: kept,
      foods: foods,
    ),
  );
  await settle(tester);
}

/// Lets slides, sheets and requests finish.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// Taps the text [text], the last one shown when several are, scrolling it
/// on screen first, built or not.
Future<void> tapText(WidgetTester tester, String text) async {
  final all = find.text(text, findRichText: true);
  if (all.evaluate().isEmpty) {
    await tester.dragUntilVisible(
      all,
      find.byType(Scrollable).last,
      const Offset(0, -200),
    );
  }
  final f = all.last;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f, warnIfMissed: false);
  await settle(tester);
}

/// Taps the control labeled [label].
Future<void> tapLabel(WidgetTester tester, String label) async {
  final f = find.bySemanticsLabel(label).last;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f, warnIfMissed: false);
  await settle(tester);
}

/// Waits out the 400 ms write guard on a real clock.
Future<void> guard(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 410)),
);

/// The step's large title.
Finder title(String text) => find.text(text, findRichText: true);
