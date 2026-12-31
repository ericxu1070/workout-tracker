import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/celebration.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../account/account_model_test.dart' show Server;
import '../onboarding/harness.dart' show now, settle;
import '../stretch_ui/harness.dart' show FakeCoach;

/// The app over a log with a weigh-in and a quick log, at a clock that moves.
final class _App {
  _App() {
    final store = Store()
      ..dispatch(
        now.minusDays(3),
        (_) => Commands.setup({
          for (final l in Lift.values) l: 135,
        }, Programs.gzclp),
      );
    store.dispatch(
      now,
      (s) => Commands.quickLog(s, 'Bench press', 3, 8, 100, now),
    );
    store.dispatch(now, (s) => Commands.logBodyWeight(s, 'w1', now, 180));
    model = AppModel(
      store,
      prefs: Prefs(MemoryStore()),
      alarms: FakeAlarms(),
      clock: () => clock,
      offsetOf: (_) => now.offset,
    );
    model.prefs.theme = Appearance(Mode.system, model.prefs.theme.tint);
    account = AccountModel(
      prefs: MemoryStore(),
      api: Supabase('https://example.supabase.co', 'key', Server().call),
      bytes: model.bytes,
      state: () => model.state,
      restoreLog: model.restoreText,
      now: model.now,
      offsetOf: model.offsetOf,
      google: () async => (idToken: 'id.token', nonce: 'nonce'),
      forget: () async {},
    );
  }

  Stamp clock = now;
  late final AppModel model;
  late final AccountModel account;

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      Repsilon(
        key: UniqueKey(),
        model: model,
        account: account,
        coachOf: (_) => FakeCoach(),
        celebrations: Celebrations(CelebrationPrefs(MemoryStore())),
      ),
    );
    await settle(tester);
  }
}

Future<void> _select(WidgetTester tester, Tab t) async {
  tester.widget<TabFrame>(find.byType(TabFrame)).onSelect(t);
  await settle(tester);
}

/// Every text on screen, with its color and size.
List<String> _shown(WidgetTester tester) => [
  for (final t in tester.widgetList<RichText>(find.byType(RichText)))
    '${t.text.toPlainText()} ${t.text.style?.color} ${t.textScaler.scale(10)}',
];

NavigatorState _nav(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first);

void _cover(WidgetTester tester) => _nav(tester).push(
  PushRoute<void>(
    forward: const Duration(milliseconds: 300),
    reverse: const Duration(milliseconds: 250),
    pageBuilder: (_, _, _) => const SizedBox.expand(),
  ),
);

typedef _Change = Future<void> Function(WidgetTester tester, _App app);

_Change _write(Future<void> Function(AppModel m) write) =>
    (_, app) => write(app.model);

Future<void> _resume(WidgetTester tester) async {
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
}

final _changes = <String, _Change>{
  'water logged': _write((m) => m.apply(WaterLog.logWater(m.state, 700, now))),
  'a set logged': _write(
    (m) =>
        m.apply(Commands.quickLog(m.state, 'Bench press', 2, 5, 150, m.now())),
  ),
  'a weigh-in edited': _write(
    (m) => m.apply(Commands.logBodyWeight(m.state, 'w1', now, 191)),
  ),
  'a weigh-in undone': _write((m) async {
    await m.apply(Commands.logBodyWeight(m.state, 'w2', now, 191));
    await m.apply(Commands.undoBodyWeight(m.state, 'w2', null));
    await m.apply(Commands.undoBodyWeight(m.state, 'w1', null));
  }),
  'a workout deleted': _write(
    (m) => m.apply(
      Commands.delete(m.state, WorkoutDeletion(m.state.oneOffs.keys.first)),
    ),
  ),
  'a new day': (_, app) async => app.clock = now.minusDays(-1),
  'a new day in the background': (tester, app) async {
    app.clock = now.minusDays(-1);
    await _resume(tester);
  },
  'the theme': _write(
    (m) async => m.changeSettings(
      (p) => p.theme = Appearance(
        p.theme.mode,
        Tint.values.firstWhere((t) => t != p.theme.tint),
      ),
    ),
  ),
  'light or dark': (tester, _) async =>
      tester.platformDispatcher.platformBrightnessTestValue =
          tester.platformDispatcher.platformBrightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
  'text size': (tester, _) async =>
      tester.platformDispatcher.textScaleFactorTestValue = 1.5,
  'a setting': _write(
    (m) async => m.changeSettings((p) => p.firstMonth = '${now.date}'),
  ),
  'sign-in': (_, app) => app.account.signIn(),
  'a restored log': _write(
    (m) => m.restoreText(
      String.fromCharCodes(
        (Store()..dispatch(
              now.minusDays(9),
              (_) => Commands.setup({
                for (final l in Lift.values) l: 95,
              }, Programs.gzclp),
            ))
            .bytes,
      ),
    ),
  ),
  'meal photos arriving': _write((m) async => m.meals = [now, now]),
};

void main() {
  void size(WidgetTester tester) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 3000);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  for (final MapEntry(key: name, value: change) in _changes.entries) {
    for (final covered in [false, true]) {
      testWidgets(
        '$name shows on every tab ${covered ? 'a page covered' : 'hidden'}',
        (tester) async {
          size(tester);
          var changed = 0;
          for (final t in Tab.values) {
            tester.platformDispatcher.clearAllTestValues();
            final app = _App();
            await app.open(tester);
            await _select(tester, t);
            final before = _shown(tester);
            if (covered) {
              _cover(tester);
            } else {
              await _select(tester, t == Tab.home ? Tab.progress : Tab.home);
            }
            await settle(tester);
            await change(tester, app);
            await settle(tester);
            if (covered) {
              _nav(tester).pop();
              await settle(tester);
            } else {
              await _select(tester, t);
            }
            final after = _shown(tester);
            await app.open(tester);
            await _select(tester, t);
            expect(after, _shown(tester), reason: '$t is as the app opens it');
            if ('$after' != '$before') changed++;
          }
          expect(changed, greaterThan(0));
        },
      );
    }
  }

  testWidgets('an edge swipe shows a change on the page below while it is '
      'still held', (tester) async {
    size(tester);
    final app = _App();
    await app.open(tester);
    _cover(tester);
    await settle(tester);
    await app.model.apply(
      Commands.logBodyWeight(app.model.state, 'w1', now, 191),
    );
    await settle(tester);
    final drag = await tester.startGesture(const Offset(5, 400));
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(76, 0));
    await tester.pump();
    expect(find.textContaining('191', findRichText: true), findsWidgets);
    await drag.up();
    await settle(tester);
    expect(_nav(tester).canPop(), isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a tab change, a sheet and a write under a page build no tab '
      'whose content stayed or is out of sight', (tester) async {
    size(tester);
    final app = _App();
    await app.open(tester);
    for (final t in Tab.values) {
      await _select(tester, t);
    }
    await _select(tester, Tab.home);
    final built = <Type>[];
    List<Type> taken() {
      final all = [...built];
      built.clear();
      return all;
    }

    debugOnRebuildDirtyWidget = (e, _) {
      if (e.widget case HomeScreen() || HistoryScreen() || AccountTab()) {
        built.add(e.widget.runtimeType);
      }
    };
    try {
      for (final t in [...Tab.values, Tab.home]) {
        await _select(tester, t);
      }
      expect(taken(), isEmpty);
      tester.widget<HomeScreen>(find.byType(HomeScreen)).onWeighIn();
      await settle(tester);
      expect(taken(), isEmpty);
      await _nav(tester).maybePop();
      await settle(tester);

      _cover(tester);
      await settle(tester);
      expect(taken(), isEmpty);
      await app.model.apply(WaterLog.logWater(app.model.state, 700, now));
      await settle(tester);
      expect(taken(), isNot(contains(HomeScreen)));
      _nav(tester).pop();
      await settle(tester);
      expect(taken(), [HomeScreen]);
      await _select(tester, Tab.progress);
      expect(taken(), [HistoryScreen]);
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
  });
}
