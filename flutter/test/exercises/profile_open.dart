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
/// 360 by 800 dp at density 3, with Exercises built hidden once its steps
/// are done and painted once nearly transparent, as the app's shell does
/// ([ExercisesTab]). At 2.5 s it logs the log's last set while Exercises is
/// hidden; at 3 s it shows Exercises, flicks to the end of the list and
/// back to the top at [_flick] dp a second, and turns the palette light. It
/// prints each phase's frame times, how many thumbnails were blank when
/// their row came into view, and the memory the process holds:
///
///     flutter build linux --profile -t test/exercises/profile_open.dart
///     build/linux/x64/profile/bundle/repsilon 150
///
/// With `cold` Exercises is built only when shown, as before; with `stale`
/// the set is logged in the frame before Exercises shows; with `first` no
/// figure is saved on disk at the start, as on a build's first launch, the
/// palette stays dark, and it waits for every figure to be solved, drawn
/// and saved ([ExercisesAhead]) before it says when.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final started = Stopwatch()..start();
  final now = Stamp(Day(2030, 3, 14), 12 * 3600, -8 * 3600);
  final weeks = int.tryParse(args.firstOrNull ?? '') ?? 8;
  final entries = [
    for (final (i, l) in demoLog(now, weeks: weeks).indexed)
      if (LogCodec.decode(l) case final e?) Entry(i + 1, e.ts, e.event),
  ];
  final set = entries.lastIndexWhere((e) => e.event is SetLogged);
  final state = ValueNotifier(AppState.fold(entries.take(set)));
  final written = state.value.apply(entries[set]);
  final timings = <FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(timings.addAll);
  final palette = ValueNotifier(Palettes.darkBlue);
  ExercisesAhead.on = true;
  final first = args.contains('first');
  final saved = ExercisesAhead.saved(Figure.shape, palette.value, 3);
  if (first && saved.existsSync()) saved.deleteSync(recursive: true);
  final moves = listedMoves(state.value);
  bool kept(Iterable<String> ms) =>
      ms.every((m) => Stills.kept(rowStill(m, palette.value, 3).$1) != null);
  var (topMs, keptMs) = (0.0, 0.0);
  Timer.periodic(const Duration(milliseconds: 20), (t) {
    final ms = started.elapsedMicroseconds / 1000;
    if (topMs == 0 && kept(moves.take(8))) topMs = ms;
    if (kept(moves)) {
      keptMs = ms;
      t.cancel();
    }
  });
  final cold = args.contains('cold');
  final shown = ValueNotifier(false);
  final built = ValueNotifier(false);
  final painting = ValueNotifier(false);
  var builtMs = 0.0;
  var (builtNo, paintNo) = (0, 0);
  ExercisesAhead.prepared.addListener(() async {
    if (cold || built.value) return;
    await ExercisesAhead.quiet();
    if (built.value) return;
    built.value = true;
    builtMs = started.elapsedMicroseconds / 1000;
    builtNo = PlatformDispatcher.instance.frameData.frameNumber + 1;
    await SchedulerBinding.instance.endOfFrame;
    await ExercisesAhead.quiet();
    if (shown.value) return;
    paintNo = PlatformDispatcher.instance.frameData.frameNumber + 1;
    painting.value = true;
    await SchedulerBinding.instance.endOfFrame;
    painting.value = false;
  });
  runApp(
    WidgetsApp(
      color: palette.value.accent,
      builder: (context, _) => ListenableBuilder(
        listenable: Listenable.merge([palette, state, shown, built, painting]),
        builder: (context, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: 3),
          child: RepsilonTheme(
            palette: palette.value,
            child: DefaultTextStyle(
              style: TextStyles.body.copyWith(color: palette.value.fg),
              child: ExercisesAhead(
                state: state.value,
                female: false,
                birthYear: null,
                today: now.date,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 360,
                    height: 800,
                    child: !built.value
                        ? const SizedBox()
                        : Offstage(
                            offstage: !shown.value && !painting.value,
                            child: Opacity(
                              opacity: painting.value ? 1 / 255 : 1,
                              child: IgnorePointer(
                                ignoring: painting.value,
                                child: TickerMode(
                                  enabled: shown.value,
                                  child: ExercisesTab(
                                    shown: shown.value,
                                    state: state.value,
                                    inputs: null,
                                    build: (s) => ExercisesScreen(
                                      state: s,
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
              ),
            ),
          ),
        ),
      ),
    ),
  );
  int frame() => PlatformDispatcher.instance.frameData.frameNumber;
  List<FrameTiming> between(int from, int to) => [
    for (final t in timings)
      if (t.frameNumber >= from && t.frameNumber <= to) t,
  ];
  await SchedulerBinding.instance.endOfFrame;
  var aheadMs = 0.0;
  ExercisesAhead.ready.whenComplete(
    () => aheadMs = started.elapsedMicroseconds / 1000,
  );
  final stale = args.contains('stale');
  await Future<void>.delayed(
    Duration(milliseconds: stale ? 3000 : 2500) - started.elapsed,
  );
  final rss = ProcessInfo.currentRss;
  final writeNo = frame() + 1;
  state.value = written;
  await SchedulerBinding.instance.endOfFrame;
  if (!stale) {
    while (ExercisesAhead.prepared.value != written) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  final refreshedNo = frame();
  await Future<void>.delayed(const Duration(seconds: 3) - started.elapsed);
  final openNo = frame() + 1;
  final opening = Stopwatch()..start();
  built.value = true;
  shown.value = true;
  await SchedulerBinding.instance.endOfFrame;
  final openMs = opening.elapsedMicroseconds / 1000;
  await Future<void>.delayed(const Duration(milliseconds: 300));
  final swappedNo = frame();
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
  if (first) {
    await ExercisesAhead.ready;
    aheadMs = started.elapsedMicroseconds / 1000;
  } else {
    palette.value = Palettes.of(false, Tint.blue);
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  final lightEnd = frame();
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  stdout.writeln(
    '$weeks weeks, ${entries.length} events; opening the tab took '
    '${openMs.toStringAsFixed(1)} ms to its first frame',
  );
  stdout.writeln(
    '${cold ? 'built when shown' : 'built hidden at ${builtMs.toStringAsFixed(0)} ms'}; '
    'memory ${rss >> 20} MB at 2.5 s',
  );
  if (!cold) {
    stdout.writeln(
      'built hidden: ${_say(between(builtNo, builtNo))}; then painted: '
      '${_say(between(paintNo, paintNo))}',
    );
  }
  stdout.writeln('set logged: ${_say(between(writeNo, writeNo))}');
  stdout.writeln(
    'frames after it until the steps had it: '
    '${_say(between(writeNo + 1, refreshedNo))}',
  );
  stdout.writeln('open: ${_say(between(openNo, openNo))}');
  stdout.writeln('next 300 ms: ${_say(between(openNo + 1, swappedNo))}');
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
  stdout.writeln(
    '${first ? 'until every figure was saved' : 'to light'}: '
    '${_say(between(lightNo + 1, lightEnd))}',
  );
  stdout.writeln(
    'ahead: when the tab opened, ${warm.$2} figures drawn, ${warm.$1} '
    'bytes kept; the first 8 rows kept '
    '${topMs == 0 ? 'not yet' : 'by ${topMs.toStringAsFixed(0)} ms'}, every row '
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
