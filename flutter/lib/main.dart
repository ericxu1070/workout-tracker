import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Tab, TabBar;

import 'account/account_model.dart';
import 'account/supabase.dart';
import 'app/app_model.dart';
import 'app/mirror.dart';
import 'app/pages.dart';
import 'app/startup.dart';
import 'desktop/desk_main.dart';
import 'exercises/weigh_in.dart';
import 'history/deletes.dart';
import 'home/home_screen.dart';
import 'log/streak.dart';
import 'log/app_state.dart';
import 'log/time.dart';
import 'log/water.dart';
import 'onboarding/onboarding.dart';
import 'onboarding/onboarding_screen.dart';
import 'platform/alarms.dart';
import 'platform/fake_alarms.dart';
import 'settings/prefs.dart';
import 'settings/store.dart';
import 'settings_ui/appearance.dart';
import 'ui/celebration.dart';
import 'ui/components.dart';
import 'ui/pick_time.dart';
import 'ui/theme.dart';
import 'water/water_screen.dart' show Apply;

Future<void> main(List<String> args) async {
  if (Platform.isLinux) return runDesk(args);
  WidgetsFlutterBinding.ensureInitialized();
  final android = Platform.isAndroid;
  final stores = await openStores();
  final model = await startApp(
    stores: stores,
    dir: await filesDir(),
    alarms: android || Platform.isIOS ? const ChannelAlarms() : FakeAlarms(),
    folder: android ? const ChannelSyncFolder() : null,
  );
  runApp(
    Repsilon(
      model: model,
      account: accountOf(model, stores.account, httpTransport),
      celebrations: Celebrations(CelebrationPrefs(stores.celebrations)),
    ),
  );
}

/// The account over [model]'s log, as `AppModel.kt` makes it: its backup
/// reads the log, and a restore replaces it.
AccountModel accountOf(AppModel model, PrefStore prefs, Transport send) =>
    AccountModel(
      prefs: prefs,
      api: Supabase(Project.url, Project.key, send),
      bytes: model.bytes,
      state: () => model.state,
      restoreLog: model.restoreText,
      now: model.now,
      offsetOf: model.offsetOf,
    );

/// `Network.kt`'s channel: `available` each time a default network does.
const networkChannel = MethodChannel('dev.gzclp.tracker/network');

/// The app, Home in the tab bar's first tab; the other tabs are empty for
/// now. The first-run setup shows instead while it runs. A tapped
/// notification opens what it names: the Log weight sheet over Home once
/// the log has started, the stop sheet over a running cardio session, or
/// the workout in progress. Without a [model]
/// it runs over [lines], or the demo log, at [now]; without an [account],
/// signed out over settings held in memory. Celebrations play over every
/// screen, and [coachOf] voices the stretch player.
class Repsilon extends StatefulWidget {
  const Repsilon({
    super.key,
    this.model,
    this.account,
    this.now,
    this.lines,
    this.celebrations,
    this.coachOf = deviceCoach,
  });

  final AppModel? model;
  final AccountModel? account;
  final Stamp? now;
  final List<String>? lines;
  final Celebrations? celebrations;
  final CoachOf coachOf;

  @override
  State<Repsilon> createState() => _RepsilonState();
}

class _RepsilonState extends State<Repsilon>
    with Deletes<Repsilon>, WeighIns<Repsilon> {
  late final model = widget.model ?? AppModel.memory(widget.now!, widget.lines);
  late final account =
      widget.account ??
      accountOf(
        model,
        MemoryStore(),
        (_, _, _, _) async => const Reply(503, ''),
      );
  late final celebrations = widget.celebrations ?? Celebrations();
  late final pages = Pages(model, widget.coachOf, account: account);
  late final onboarding = Onboarding(model.prefs, hasLog: model.state.started);
  late final AppLifecycleListener _lifecycle;
  var _tab = Tab.home;
  final _nav = GlobalKey<NavigatorState>();
  NoticeAction? _action;

  @override
  AppState get deleteState => model.state;

  @override
  Apply get deleteApply => model.apply;

  @override
  Stamp Function() get weighInNow => model.now;

  Future<void> _takeAction() async {
    final taken = await model.alarms.takeAction();
    if (!mounted) return;
    _action = taken ?? _action;
    _act();
  }

  void _act() {
    final action = _action;
    final nav = _nav.currentState;
    if (action == null || nav == null || onboarding.step != null) return;
    if (action == NoticeAction.logWeight && !model.state.started) return;
    _action = null;
    var onWorkout = false;
    nav.popUntil((r) {
      onWorkout =
          action == NoticeAction.openWorkout &&
          r.settings.name == Pages.workoutName;
      return onWorkout || r.isFirst;
    });
    switch (action) {
      case NoticeAction.logWeight:
        setState(() => _tab = Tab.home);
        openWeighIn();
      case NoticeAction.stopCardio when model.state.cardioActive != null:
        unawaited(pages.cardio(nav.context, stopping: true));
      case NoticeAction.openWorkout
          when !onWorkout && model.state.active != null:
        unawaited(pages.workout(nav.context));
      case _:
    }
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        model.resumed();
        account.refresh();
        pages.settings.refreshAllowed();
        _milestone();
        unawaited(_takeAction());
      },
    );
    model
      ..addListener(_milestone)
      ..addListener(_act);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeAction());
    model.appended = account.backupLater;
    networkChannel.setMethodCallHandler((call) async {
      if (call.method == 'available') account.networkReturned();
    });
    account.refresh();
    _milestone();
  }

  /// Queues the streak's milestone if it just reached one: after every
  /// write and meal, and as the app opens.
  void _milestone() =>
      celebrations.streak(streak(model.state, model.meals, model.now().date));

  @override
  void dispose() {
    networkChannel.setMethodCallHandler(null);
    model.appended = null;
    model
      ..removeListener(_milestone)
      ..removeListener(_act);
    _lifecycle.dispose();
    if (widget.account == null) account.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void later() {}
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final now = model.now();
        return MaterialApp(
          title: 'Repsilon',
          debugShowCheckedModeBanner: false,
          navigatorKey: _nav,
          builder: (context, child) => RepsilonTheme(
            palette: Palettes.resolve(
              appearanceOf(model.prefs),
              systemDark:
                  MediaQuery.platformBrightnessOf(context) == Brightness.dark,
            ),
            child: Builder(
              builder: (context) => DefaultTextStyle(
                style: TextStyles.body.copyWith(
                  color: RepsilonTheme.of(context).fg,
                ),
                child: CelebrationScope(
                  celebrations: celebrations,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Shades.window),
                      child!,
                      Positioned.fill(
                        child: CelebrationOverlay(
                          celebrations: celebrations,
                          still: !Motion.on(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          home: Builder(
            builder: (context) => ColoredBox(
              color: RepsilonTheme.of(context).bg,
              child: onboarding.step != null
                  ? OnboardingScreen(
                      flow: onboarding,
                      nav: pages.settings,
                      account: account,
                      onDone: () {
                        setState(() => _tab = Tab.home);
                        _act();
                      },
                    )
                  : Stack(
                      children: [
                        Positioned.fill(
                          child: TabFrame(
                            tab: _tab,
                            onSelect: (t) => switch (t) {
                              Tab.progress => pages.history(
                                context,
                                (at) => pickTime(context, at),
                              ),
                              Tab.exercises => pages.exercises(context),
                              _ => setState(() => _tab = t),
                            },
                            onTrack: later,
                            child: switch (_tab) {
                              Tab.home => HomeScreen(
                                state: model.state,
                                now: now,
                                meals: model.meals,
                                daysPerWeek: 3,
                                waterGoalMl: WaterLog.goalMl(
                                  model.state,
                                  now.date,
                                  model.prefs.waterGoalOverrideMl,
                                ),
                                female: model.prefs.bodyFemale,
                                onStart: () => pages.workout(context),
                                onWeighIn: later,
                                onWater: later,
                                onMeals: later,
                                onStretching: () => pages.stretching(context),
                                onCardio: later,
                                onSettings: () => pages.settings.open(context),
                              ),
                              _ => const SizedBox.expand(),
                            },
                          ),
                        ),
                        weighInLayer(context),
                        ...deleteLayers(
                          context,
                          floor: TabFrame.space(context),
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}
