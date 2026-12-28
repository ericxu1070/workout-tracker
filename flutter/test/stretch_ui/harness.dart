import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/stretch_coach.dart';
import 'package:repsilon/stretch/stretch_schedule.dart';
import 'package:repsilon/ui/theme.dart';

final today = Day(2030, 3, 14);
final now = Stamp(today, 19 * 3600, -7 * 3600);

/// A synthetic log with two custom routines, one of them empty.
final state = AppState.fold([
  Entry(
    1,
    now,
    const StretchRoutineDefine(
      routine: 'evening',
      name: 'Evening',
      moves: [
        StretchRoutineMove(move: 'hips_pigeon', holdSec: 10),
        StretchRoutineMove(move: 'chest_doorway', holdSec: 5),
        StretchRoutineMove(move: 'hips_pigeon', holdSec: 30),
      ],
    ),
  ),
  Entry(
    2,
    now,
    const StretchRoutineDefine(routine: 'empty', name: 'Empty', moves: []),
  ),
]);

/// Records what the player asks of the coach.
final class FakeCoach implements StretchCoach {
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

/// [child] in [palette], [width] wide at [scale] text.
Widget app(
  Widget child, {
  Palette? palette,
  double width = 360,
  double scale = 1,
}) {
  final p = palette ?? Palettes.of(true, Tint.iris);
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
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Sets the surface [width] by [height] dp at [density].
void surface(
  WidgetTester tester,
  double width,
  double height, {
  double density = 2,
}) {
  tester.view
    ..devicePixelRatio = density
    ..physicalSize = Size(width * density, height * density);
  addTearDown(tester.view.reset);
}

/// Runs the frame clock [ms] on, a frame at most every 250 ms.
Future<void> run(WidgetTester tester, int ms) async {
  for (var left = ms; left > 0; left -= 250) {
    await tester.pump(Duration(milliseconds: left < 250 ? left : 250));
  }
}

/// Grows the surface until no vertical list scrolls further, so every row is
/// laid out and on screen. A lazy list's first guess at its length can be
/// short, so a length that grows is grown into twice before it counts as a
/// list that grows with the screen. Returns how far a list still scrolls.
/// Each taller frame runs to [phase].
Future<double> whole(
  WidgetTester tester, [
  EnginePhase phase = EnginePhase.sendSemanticsUpdate,
]) async {
  var last = double.infinity;
  var rises = 0;
  while (true) {
    final extent = [
      for (final s in tester.stateList<ScrollableState>(
        find.byType(Scrollable),
      ))
        if (s.position.axis == Axis.vertical) s.position.maxScrollExtent,
    ].fold(0.0, max);
    if (extent <= 0 || (extent >= last && ++rises > 2)) return extent;
    last = extent;
    tester.view.physicalSize += Offset(
      0,
      extent * tester.view.devicePixelRatio,
    );
    await tester.pump(null, phase);
  }
}
