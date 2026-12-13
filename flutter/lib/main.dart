import 'package:material_ui/material_ui.dart' hide Tab, TabBar;

import 'demo/demo_log.dart';
import 'home/home_screen.dart';
import 'log/app_state.dart';
import 'log/events.dart';
import 'log/time.dart';
import 'ui/components.dart';
import 'ui/theme.dart';

void main() => runApp(Repsilon(now: _now()));

Stamp _now() {
  final t = DateTime.now();
  return Stamp(
    Day(t.year, t.month, t.day),
    t.hour * 3600 + t.minute * 60 + t.second,
    t.timeZoneOffset.inSeconds,
  );
}

/// The app over the demo log, Home in the tab bar's first tab; the other
/// tabs are empty for now.
class Repsilon extends StatefulWidget {
  const Repsilon({super.key, required this.now, this.lines});

  final Stamp now;
  final List<String>? lines;

  @override
  State<Repsilon> createState() => _RepsilonState();
}

class _RepsilonState extends State<Repsilon> {
  late final state = AppState.fold([
    for (final l in widget.lines ?? demoLog(widget.now)) ?LogCodec.decode(l),
  ]);
  var _tab = Tab.home;

  @override
  Widget build(BuildContext context) {
    void later() {}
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
                state: state,
                now: widget.now,
                daysPerWeek: 3,
                waterGoalMl: 2500,
                female: false,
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
  }
}
