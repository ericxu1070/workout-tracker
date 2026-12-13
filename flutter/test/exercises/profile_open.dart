import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/form_ui/stills.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/theme.dart';

/// Opens Exercises cold, as a desktop app in profile mode, over the made-up
/// lifter's log of the weeks given (8 unless an argument says otherwise),
/// 360 by 800 dp at density 3: shows nothing for a second, opens the tab,
/// holds still three seconds while its figures fill in, scrolls to the end
/// 24 dp a frame, flings back to the top in 0.8 s, turns the palette light, and
/// prints each phase's frame times:
///
///     flutter build linux --profile -t test/exercises/profile_open.dart
///     build/linux/x64/profile/bundle/repsilon 150
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final now = Stamp(Day(2030, 3, 14), 12 * 3600, -8 * 3600);
  final weeks = args.isEmpty ? 8 : int.parse(args.first);
  final entries = [
    for (final (i, l) in demoLog(now, weeks: weeks).indexed)
      if (LogCodec.decode(l) case final e?) Entry(i + 1, e.ts, e.event),
  ];
  final state = AppState.fold(entries);
  final timings = <FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(timings.addAll);
  final palette = ValueNotifier(Palettes.darkBlue);
  final open = ValueNotifier(false);
  runApp(
    WidgetsApp(
      color: palette.value.accent,
      builder: (context, _) => ListenableBuilder(
        listenable: Listenable.merge([palette, open]),
        builder: (context, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: 3),
          child: RepsilonTheme(
            palette: palette.value,
            child: DefaultTextStyle(
              style: TextStyles.body.copyWith(color: palette.value.fg),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 360,
                  height: 800,
                  child: open.value
                      ? ExercisesScreen(
                          state: state,
                          now: () => now,
                          apply: (events, {at}) async => const [],
                          onOpen: (_) {},
                          onBodyWeight: () {},
                        )
                      : const SizedBox(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  int frame() => PlatformDispatcher.instance.frameData.frameNumber;
  await Future<void>.delayed(const Duration(seconds: 1));
  final openNo = frame() + 1;
  final opening = Stopwatch()..start();
  open.value = true;
  await SchedulerBinding.instance.endOfFrame;
  final openMs = opening.elapsedMicroseconds / 1000;
  var drawn = Stills.drawn;
  var filledAt = 0.0;
  void watch(Duration _) {
    if (Stills.drawn != drawn) {
      drawn = Stills.drawn;
      filledAt = opening.elapsedMicroseconds / 1000;
    }
    SchedulerBinding.instance.addPostFrameCallback(watch);
  }

  SchedulerBinding.instance.addPostFrameCallback(watch);
  await Future<void>.delayed(const Duration(seconds: 3));
  final filled = (filledAt, drawn);
  final scrollNo = frame();
  final list = _scrollable(WidgetsBinding.instance.rootElement!)!.position;
  final done = Completer<void>();
  void step(Duration _) {
    if (list.pixels >= list.maxScrollExtent) return done.complete();
    list.jumpTo(list.pixels + 24);
    SchedulerBinding.instance.scheduleFrameCallback(step);
  }

  SchedulerBinding.instance.scheduleFrameCallback(step);
  SchedulerBinding.instance.scheduleFrame();
  await done.future;
  final endNo = frame();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  final topNo = frame();
  await list.animateTo(
    0,
    duration: const Duration(milliseconds: 800),
    curve: Curves.easeOut,
  );
  await Future<void>.delayed(const Duration(seconds: 1));
  final lightNo = frame();
  palette.value = Palettes.of(false, Tint.blue);
  await Future<void>.delayed(const Duration(seconds: 2));
  final lightEnd = frame();
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  List<FrameTiming> between(int from, int to) => [
    for (final t in timings)
      if (t.frameNumber >= from && t.frameNumber <= to) t,
  ];
  stdout.writeln(
    '$weeks weeks, ${entries.length} events; opening the tab took '
    '${openMs.toStringAsFixed(1)} ms to its first frame; its '
    '${filled.$2} figures all drawn ${filled.$1.toStringAsFixed(0)} ms after '
    'it opened',
  );
  stdout.writeln('open: ${_say(between(openNo, openNo))}');
  stdout.writeln('filling: ${_say(between(openNo + 1, scrollNo))}');
  stdout.writeln('scrolling: ${_say(between(scrollNo + 1, endNo))}');
  stdout.writeln('back to the top: ${_say(between(topNo + 1, lightNo))}');
  stdout.writeln('to light: ${_say(between(lightNo + 1, lightEnd))}');
  exit(0);
}

/// Each frame's UI time, from its vsync (so time the UI thread spent before
/// it could start counts) to its build's end, and its raster time.
String _say(List<FrameTiming> ts) {
  if (ts.isEmpty) return 'no frames';
  double ms(Duration d) => d.inMicroseconds / 1000;
  final ui = [for (final t in ts) ms(t.vsyncOverhead) + ms(t.buildDuration)]
    ..sort();
  final raster = [for (final t in ts) ms(t.rasterDuration)]..sort();
  final over = ts
      .where(
        (t) =>
            ms(t.vsyncOverhead) + ms(t.buildDuration) > 16 ||
            ms(t.rasterDuration) > 16,
      )
      .length;
  String f(double v) => v.toStringAsFixed(2);
  return '${ts.length} frames, UI median ${f(ui[ui.length ~/ 2])} '
      'worst ${f(ui.last)} ms, raster median '
      '${f(raster[raster.length ~/ 2])} worst ${f(raster.last)} ms, '
      '$over over 16 ms';
}

ScrollableState? _scrollable(Element e) {
  if (e is StatefulElement && e.state is ScrollableState) {
    return e.state as ScrollableState;
  }
  ScrollableState? found;
  e.visitChildElements((c) => found ??= _scrollable(c));
  return found;
}
