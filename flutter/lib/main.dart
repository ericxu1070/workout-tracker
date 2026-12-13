import 'dart:io';

import 'package:material_ui/material_ui.dart' hide Tab, TabBar;

import 'app/app_model.dart';
import 'app/mirror.dart';
import 'app/pages.dart';
import 'app/startup.dart';
import 'home/home_screen.dart';
import 'log/streak.dart';
import 'log/time.dart';
import 'log/water.dart';
import 'platform/alarms.dart';
import 'platform/fake_alarms.dart';
import 'settings/prefs.dart';
import 'settings/store.dart';
import 'settings_ui/appearance.dart';
import 'ui/celebration.dart';
import 'ui/components.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final android = Platform.isAndroid;
  final stores = await openStores();
  final model = await startApp(
    stores: stores,
    dir: await filesDir(),
    alarms: android ? const ChannelAlarms() : FakeAlarms(),
    folder: android ? const ChannelSyncFolder() : null,
  );
  runApp(
    Repsilon(
      model: model,
      celebrations: Celebrations(CelebrationPrefs(stores.celebrations)),
    ),
  );
}

/// The app, Home in the tab bar's first tab; the other tabs are empty for
/// now. Without a [model] it runs over [lines], or the demo log, at [now].
/// Celebrations play over every screen, and [coachOf] voices the stretch
/// player.
class Repsilon extends StatefulWidget {
  const Repsilon({
    super.key,
    this.model,
    this.now,
    this.lines,
    this.celebrations,
    this.coachOf = deviceCoach,
  });

  final AppModel? model;
  final Stamp? now;
  final List<String>? lines;
  final Celebrations? celebrations;
  final CoachOf coachOf;

  @override
  State<Repsilon> createState() => _RepsilonState();
}

class _RepsilonState extends State<Repsilon> {
  late final model = widget.model ?? AppModel.memory(widget.now!, widget.lines);
  late final celebrations = widget.celebrations ?? Celebrations();
  late final pages = Pages(model, widget.coachOf);
  late final AppLifecycleListener _lifecycle;
  var _tab = Tab.home;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        model.resumed();
        _milestone();
      },
    );
    model.addListener(_milestone);
    _milestone();
  }

  /// Queues the streak's milestone if it just reached one: after every
  /// write and meal, and as the app opens.
  void _milestone() =>
      celebrations.streak(streak(model.state, model.meals, model.now().date));

  @override
  void dispose() {
    model.removeListener(_milestone);
    _lifecycle.dispose();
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
              child: TabFrame(
                tab: _tab,
                onSelect: (t) => setState(() => _tab = t),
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
          ),
        );
      },
    );
  }
}
