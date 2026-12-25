import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/stretch_coach.dart';
import 'package:repsilon/stretch/stretch_schedule.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/pickers.dart' show OnQuickLog;

/// Thursday noon, the clock every Home test reads.
final now = Stamp(Day(2030, 3, 14), 12 * 3600, -8 * 3600);

AppState fold(List<String> lines) =>
    AppState.fold([for (final l in lines) ?LogCodec.decode(l)]);

final demo = fold(demoLog(now));

/// What each Home callback was called, in order.
final taps = <String>[];

/// Records what the hold timer asks of its coach.
final class HomeCoach implements StretchCoach {
  final played = <Cue>[];
  var hushed = 0;
  var closed = 0;

  @override
  void play(Cue cue) => played.add(cue);

  @override
  void hush() => hushed++;

  @override
  void close() => closed++;
}

/// Home over [state] in [palette], [width] wide at [scale] text, in the tab
/// frame, with every callback writing its name to [taps].
Widget home(
  AppState state, {
  Palette? palette,
  double width = 360,
  double scale = 1,
  MuscleView view = MuscleView.sets,
  YearView year = YearView.lifting,
  List<Stamp>? meals = const [],
  List<Stamp>? lastMeals,
  OnQuickLog? onQuickLog,
  StretchCoach? coach,
  Widget? workoutLeft,
}) {
  final p = palette ?? Palettes.of(true, Tint.iris);
  void tap(String name) => taps.add(name);
  return WidgetsApp(
    color: p.accent,
    debugShowCheckedModeBanner: false,
    builder: (context, _) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: RepsilonTheme(
        palette: p,
        child: DefaultTextStyle(
          style: TextStyles.body.copyWith(color: p.fg),
          child: ColoredBox(
            color: p.bg,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: TabFrame(
                  tab: Tab.home,
                  onSelect: (t) => tap(t.label),
                  onTrack: () => tap('Track'),
                  child: HomeScreen(
                    key: ValueKey((view, year)),
                    state: state,
                    now: now,
                    waterGoalMl: 2500,
                    female: false,
                    muscleView: view,
                    yearView: year,
                    meals: meals,
                    lastMeals: lastMeals,
                    onStart: (_) => tap('Start'),
                    onWeighIn: () => tap('Weigh-in'),
                    onWater: () => tap('Water'),
                    onMeals: () => tap('Meals'),
                    onStretching: () => tap('Stretching'),
                    onCardio: () => tap('Cardio'),
                    onSettings: () => tap('Settings'),
                    onQuickLog: onQuickLog ?? (name, _, _, _, _) => tap(name),
                    onUpcoming: () => tap('Upcoming'),
                    onExercise: (id) => tap('How to $id'),
                    workoutLeft: workoutLeft,
                    coach: () => coach ?? HomeCoach(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pumps [widget] [width] wide on a surface as tall as Home's whole page,
/// so every row is laid out and on screen.
Future<void> pumpWhole(WidgetTester tester, Widget widget, double width) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = Size(width * 2, 1600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(widget);
  await tester.pumpAndSettle();
  final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
  final tall = scroll.position.maxScrollExtent + 800;
  tester.view.physicalSize = Size(width * 2, tall * 2);
  await tester.pumpAndSettle();
}
