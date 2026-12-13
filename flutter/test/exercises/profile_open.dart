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

/// Opens Exercises cold over the made-up lifter's log, as a desktop app in
/// profile mode, holds still three seconds while its figures fill in, then
/// scrolls to the end 24 dp a frame, then back at the top turns the palette
/// light, and prints each phase's frame times:
///
///     flutter build linux --profile -t test/exercises/profile_open.dart
///     build/linux/x64/profile/bundle/repsilon
Future<void> main() async {
  final opened = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  final now = Stamp(Day(2030, 3, 14), 12 * 3600, -8 * 3600);
  final entries = [
    for (final (i, l) in demoLog(now, weeks: 8).indexed)
      if (LogCodec.decode(l) case final e?) Entry(i + 1, e.ts, e.event),
  ];
  final state = AppState.fold(entries);
  final timings = <FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(timings.addAll);
  final palette = ValueNotifier(Palettes.darkBlue);
  runApp(
    WidgetsApp(
      color: palette.value.accent,
      builder: (context, _) => ValueListenableBuilder(
        valueListenable: palette,
        builder: (context, p, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: 3),
          child: RepsilonTheme(
            palette: p,
            child: DefaultTextStyle(
              style: TextStyles.body.copyWith(color: p.fg),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 360,
                  child: ExercisesScreen(
                    state: state,
                    now: () => now,
                    apply: (events, {at}) async => const [],
                    onOpen: (_) {},
                    onBodyWeight: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await SchedulerBinding.instance.endOfFrame;
  final firstAt = opened.elapsedMicroseconds / 1000;
  var drawn = Stills.drawn;
  var filledAt = firstAt;
  void watch(Duration _) {
    if (Stills.drawn != drawn) {
      drawn = Stills.drawn;
      filledAt = opened.elapsedMicroseconds / 1000;
    }
    SchedulerBinding.instance.addPostFrameCallback(watch);
  }

  SchedulerBinding.instance.addPostFrameCallback(watch);
  await Future<void>.delayed(const Duration(seconds: 3));
  final filled = (filledAt - firstAt, drawn);
  int frame() => PlatformDispatcher.instance.frameData.frameNumber;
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
  list.jumpTo(0);
  await Future<void>.delayed(const Duration(seconds: 1));
  final lightNo = frame();
  palette.value = Palettes.of(false, Tint.blue);
  await Future<void>.delayed(const Duration(seconds: 2));
  final lightEnd = frame();
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  timings.sort((a, b) => a.frameNumber.compareTo(b.frameNumber));
  final firstNo = timings.first.frameNumber;
  List<FrameTiming> between(int from, int to) => [
    for (final t in timings)
      if (t.frameNumber >= from && t.frameNumber <= to) t,
  ];
  stdout.writeln(
    'first frame built ${firstAt.toStringAsFixed(1)} ms after main, '
    'rasterized in ${_ms(timings.first.rasterDuration)} ms; its '
    '${filled.$2} figures all drawn ${filled.$1.toStringAsFixed(0)} ms later',
  );
  stdout.writeln('filling: ${_say(between(firstNo + 1, scrollNo))}');
  stdout.writeln('scrolling: ${_say(between(scrollNo + 1, endNo))}');
  stdout.writeln('to light: ${_say(between(lightNo + 1, lightEnd))}');
  exit(0);
}

String _ms(Duration d) => (d.inMicroseconds / 1000).toStringAsFixed(2);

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
