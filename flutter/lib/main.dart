import 'dart:io';

import 'package:material_ui/material_ui.dart' hide Tab, TabBar;

import 'app/app_model.dart';
import 'app/mirror.dart';
import 'app/startup.dart';
import 'home/home_screen.dart';
import 'log/time.dart';
import 'log/water.dart';
import 'platform/alarms.dart';
import 'platform/fake_alarms.dart';
import 'settings/store.dart';
import 'ui/components.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final android = Platform.isAndroid;
  final model = await startApp(
    stores: await openStores(),
    dir: await filesDir(),
    alarms: android ? const ChannelAlarms() : FakeAlarms(),
    folder: android ? const ChannelSyncFolder() : null,
  );
  runApp(Repsilon(model: model));
}

/// The app, Home in the tab bar's first tab; the other tabs are empty for
/// now. Without a [model] it runs over [lines], or the demo log, at [now].
class Repsilon extends StatefulWidget {
  const Repsilon({super.key, this.model, this.now, this.lines});

  final AppModel? model;
  final Stamp? now;
  final List<String>? lines;

  @override
  State<Repsilon> createState() => _RepsilonState();
}

class _RepsilonState extends State<Repsilon> {
  late final model = widget.model ?? AppModel.memory(widget.now!, widget.lines);
  late final AppLifecycleListener _lifecycle;
  var _tab = Tab.home;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: model.resumed);
  }

  @override
  void dispose() {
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
              Appearance.fallback,
              systemDark:
                  MediaQuery.platformBrightnessOf(context) == Brightness.dark,
            ),
            child: Builder(
              builder: (context) => DefaultTextStyle(
                style: TextStyles.body.copyWith(
                  color: RepsilonTheme.of(context).fg,
                ),
                child: child!,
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
                    onStart: later,
                    onWeighIn: later,
                    onWater: later,
                    onMeals: later,
                    onStretching: later,
                    onCardio: later,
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
