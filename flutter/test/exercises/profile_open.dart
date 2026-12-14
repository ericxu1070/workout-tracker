import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/exercises_ahead.dart';
import 'package:repsilon/exercises/library.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/stills.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/theme.dart';

/// Opens the app cold, as a desktop app in profile mode, over the made-up
/// lifter's log of the weeks given (8 unless an argument says otherwise),
/// 360 by 800 dp at density 3: once the app has been open 3 s, opens
/// Exercises, flicks to the end of the list and back to the top at [_flick] dp a second, turns the palette light, and
/// prints each phase's frame times and how many thumbnails were blank when
/// their row came into view:
///
///     flutter build linux --profile -t test/exercises/profile_open.dart
///     build/linux/x64/profile/bundle/repsilon 150
///
/// With `first` it only waits for every figure to be solved, drawn and
/// saved ([ExercisesAhead]), as on the app's first launch, and says when.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final started = Stopwatch()..start();
  final now = Stamp(Day(2030, 3, 14), 12 * 3600, -8 * 3600);
  final weeks = int.tryParse(args.firstOrNull ?? '') ?? 8;
  final entries = [
    for (final (i, l) in demoLog(now, weeks: weeks).indexed)
      if (LogCodec.decode(l) case final e?) Entry(i + 1, e.ts, e.event),
  ];
  final state = AppState.fold(entries);
  final timings = <FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(timings.addAll);
  final palette = ValueNotifier(Palettes.darkBlue);
  ExercisesAhead.on = true;
  final moves = listedMoves(state);
  var keptMs = 0.0;
  Timer.periodic(const Duration(milliseconds: 20), (t) {
    final p = palette.value;
    if (moves.every((m) => Stills.kept(rowStill(m, p, 3).$1) != null)) {
      keptMs = started.elapsedMicroseconds / 1000;
      t.cancel();
    }
  });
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
              child: ExercisesAhead(
                state: state,
                female: false,
                birthYear: null,
                today: now.date,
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
    ),
  );
  int frame() => PlatformDispatcher.instance.frameData.frameNumber;
  await SchedulerBinding.instance.endOfFrame;
  var aheadMs = 0.0;
  ExercisesAhead.ready.whenComplete(
    () => aheadMs = started.elapsedMicroseconds / 1000,
  );
  final saved = ExercisesAhead.saved(Figure.shape, palette.value, 3);
  if (args.contains('first')) {
    await ExercisesAhead.ready;
    stdout.writeln(
      'first launch: every move solved, drawn and saved by '
      '${started.elapsedMilliseconds} ms; ${_files(saved)}',
    );
    exit(0);
  }
  await Future<void>.delayed(const Duration(seconds: 3) - started.elapsed);
  final openNo = frame() + 1;
  final opening = Stopwatch()..start();
  open.value = true;
  await SchedulerBinding.instance.endOfFrame;
  final openMs = opening.elapsedMicroseconds / 1000;
  final warm = (Stills.bytes, Stills.drawn, keptMs);
  final list = _scrollable(WidgetsBinding.instance.rootElement!)!;
  final rows = <String>{};
  final blank = <String>[];
  var looking = true;
  SchedulerBinding.instance.addPersistentFrameCallback((_) {
    if (looking) _look(list, palette.value, rows, blank);
  });
  final downNo = frame();
  await _flickTo(list.position, list.position.maxScrollExtent);
  final (downRows, downBlank) = (rows.length, [...blank]);
  rows.clear();
  blank.clear();
  final upNo = frame();
  await _flickTo(list.position, 0);
  final (upRows, upBlank) = (rows.length, [...blank]);
  final upEnd = frame();
  looking = false;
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
    '${openMs.toStringAsFixed(1)} ms to its first frame',
  );
  stdout.writeln('open: ${_say(between(openNo, openNo))}');
  stdout.writeln(
    'flick down: ${_say(between(downNo + 1, upNo))}; '
    '${downBlank.length} of $downRows thumbnails blank as they came in '
    '${downBlank.take(8)}',
  );
  stdout.writeln(
    'flick up: ${_say(between(upNo + 1, upEnd))}; '
    '${upBlank.length} of $upRows thumbnails blank as they came in '
    '${upBlank.take(8)}',
  );
  stdout.writeln('to light: ${_say(between(lightNo + 1, lightEnd))}');
  stdout.writeln(
    'ahead: when the tab opened, ${warm.$2} figures drawn, ${warm.$1} '
    'bytes kept; every row kept '
    '${warm.$3 == 0 ? 'not yet' : 'by ${warm.$3.toStringAsFixed(0)} ms'}; '
    'every move solved and checked '
    '${aheadMs == 0 ? 'not yet' : 'by ${aheadMs.toStringAsFixed(0)} ms'}; '
    '${_files(saved)}',
  );
  exit(0);
}

/// How many figures are saved in [dir], in how many bytes.
String _files(Directory dir) {
  final sizes = [
    for (final f in dir.listSync())
      if (f is File && f.path.endsWith('.png')) f.lengthSync(),
  ];
  return '${sizes.length} figures saved on disk in '
      '${sizes.fold(0, (a, b) => a + b)} bytes';
}

/// A fast flick's speed, in dp a second.
const _flick = 5000.0;

/// Scrolls [list] to [to] at [_flick] dp a second, a frame at a time.
Future<void> _flickTo(ScrollPosition list, double to) {
  final done = Completer<void>();
  final from = list.pixels;
  final way = to > from ? 1 : -1;
  Duration? first;
  void step(Duration at) {
    final sec = (at - (first ??= at)).inMicroseconds / 1e6;
    final next = from + way * _flick * sec;
    list.jumpTo(way > 0 ? math.min(next, to) : math.max(next, to));
    if (list.pixels == to) return done.complete();
    SchedulerBinding.instance.scheduleFrameCallback(step);
  }

  SchedulerBinding.instance.scheduleFrameCallback(step);
  SchedulerBinding.instance.scheduleFrame();
  return done.future;
}

/// After each frame's paint, adds each thumbnail in [list]'s view not seen
/// yet to [rows], and to [blank] if it showed no figure in that frame.
void _look(
  ScrollableState list,
  Palette palette,
  Set<String> rows,
  List<String> blank,
) {
  final box = list.context.findRenderObject()! as RenderBox;
  final view = box.localToGlobal(Offset.zero) & box.size;
  void visit(Element e) {
    if (e.widget case FigureWell(:final id)) {
      final well = e.findRenderObject()! as RenderBox;
      if (!well.hasSize ||
          !view.overlaps(well.localToGlobal(Offset.zero) & well.size) ||
          !rows.add(id)) {
        return;
      }
      if (Motions.resolve(id) case final m?) {
        if (Stills.kept(rowStill(m, palette, 3).$1) == null) blank.add(id);
      }
      return;
    }
    e.visitChildElements(visit);
  }

  list.context.visitChildElements(visit);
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
