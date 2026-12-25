import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../form/figure.dart';
import '../form/motions.dart';
import '../form_ui/form_view.dart' show loadFigure;
import '../form_ui/stills.dart';
import '../log/app_state.dart';
import '../ui/theme.dart';
import '../log/time.dart';
import 'exercises_screen.dart' show listedMoves, tabSteps;
import 'library.dart' show rowStill;

/// Has the Exercises tab ready before it opens, from the app's start and
/// again when the log, palette, density, body or day changes: what its
/// first build works out ([tabSteps]), and the figure of each row it lists.
/// Each step, and each figure, waits until a frame's time has passed with
/// no frame drawn or asked for and no finger or button down
/// ([ExercisesAhead.quiet]), so it waits out every touch, animation, scroll
/// and drag. First it reads the figures saved on disk last time
/// ([ExercisesAhead.saved]), which needs no move solved, then works out the
/// tab's numbers, then solves, draws and saves in the tab's order only the
/// figures the disk did not have whole, or one if it had them all, so a
/// page's first figure is not the app's first. It does nothing unless [on], which
/// the app turns on as it starts.
class ExercisesAhead extends StatefulWidget {
  const ExercisesAhead({
    super.key,
    required this.state,
    required this.female,
    required this.birthYear,
    required this.today,
    required this.child,
  });

  final AppState state;
  final bool female;
  final int? birthYear;
  final Day today;
  final Widget child;

  static var on = false;

  /// The latest run; it ends once every figure is drawn, or a newer run has
  /// begun.
  static var ready = Future<void>.value();

  /// The latest log state the tab's steps are done for; null until the
  /// first run gets there.
  static final prepared = ValueNotifier<AppState?>(null);

  /// Whether the tab shows a state older than the log's, so the steps run a
  /// frame apart rather than waiting for the app to be still.
  static var hurry = false;

  /// Waits until a frame's time passes with no frame drawn or asked for and
  /// no finger or button down, so what follows lands on no touch, scroll,
  /// drag, transition or animation.
  static Future<void> quiet() => _quiet();

  /// Where the sets of saved figures are.
  static var root = Directory('${Directory.systemTemp.path}/repsilon-figures');

  /// Which install of the app draws the figures. An update changes it, so
  /// it draws its own rather than show those of the app before it.
  static var install = '';

  /// The folder this [install] saves the figures of [body] in [palette] at
  /// [dpr] in.
  static Directory saved(String body, Palette palette, double dpr) => Directory(
    '${root.path}/$body-${palette.id}-${dpr.toStringAsFixed(3)}-$install',
  );

  @override
  State<ExercisesAhead> createState() => _ExercisesAheadState();
}

class _ExercisesAheadState extends State<ExercisesAhead> {
  Object? _for;
  Day? _today;

  void _ahead() {
    if (!ExercisesAhead.on) return;
    final palette = RepsilonTheme.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final w = widget;
    final want = (w.state, palette, dpr, Figure.shape, w.female, w.birthYear);
    if (want == _for && w.today == _today) return;
    _for = want;
    _today = w.today;
    ExercisesAhead.ready = _ready(
      w.state,
      palette,
      dpr,
      tabSteps(
        w.state,
        female: w.female,
        birthYear: w.birthYear,
        today: w.today,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ahead();
  }

  @override
  void didUpdateWidget(ExercisesAhead old) {
    super.didUpdateWidget(old);
    _ahead();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

var _run = 0;
var _frames = 0;
final _down = <int>{};
var _counting = false;

/// How many sets of saved figures stay on disk, the most recently used.
const _sets = 4;

Future<void> _ready(
  AppState state,
  Palette palette,
  double dpr,
  List<void Function()> steps,
) async {
  final run = ++_run;
  final body = Figure.shape;
  bool current() => run == _run && Figure.shape == body;
  await _quiet();
  if (!current()) return;
  final ids = listedMoves(state);
  final dir = ExercisesAhead.saved(body, palette, dpr);
  for (final id in ids) {
    final (key, w, h, _) = rowStill(id, palette, dpr);
    if (Stills.kept(key) != null) continue;
    final bytes = await _try(File('${dir.path}/$id.png').readAsBytes());
    final image = bytes == null ? null : await _try(_decode(bytes, w, h));
    if (image == null) continue;
    if (!current() || Stills.kept(key) != null) {
      image.dispose();
      if (!current()) return;
      continue;
    }
    Stills.put(key, image);
  }
  await _try(_used(dir));
  if (await _try(loadFigure(body).then((_) => true)) == null || !current()) {
    return;
  }
  for (final id in ids) {
    if (Stills.kept(rowStill(id, palette, dpr).$1) == null) {
      unawaited(_try(Motions.solved(id)));
    }
  }
  for (final step in steps) {
    await _quiet();
    if (!current()) return;
    step();
  }
  ExercisesAhead.prepared.value = state;
  var drew = false;
  for (final id in ids) {
    final (key, w, h, draw) = rowStill(id, palette, dpr);
    final file = File('${dir.path}/$id.png');
    if (Stills.kept(key) == null) {
      if (await _try(Motions.solved(id)) == null) continue;
      await _quiet();
      if (!current()) return;
      if (Stills.kept(key) == null) Stills.put(key, Stills.draw(w, h, draw));
      drew = true;
      await _try(_save(Stills.kept(key)!, file));
    } else if (!file.existsSync()) {
      await _try(_save(Stills.kept(key)!, file));
    }
  }
  if (drew || await _try(Motions.solved(ids.first)) == null) return;
  await _quiet();
  if (!current()) return;
  // The first figure drawn is the slowest: not the one a tap opens.
  final (_, w, h, draw) = rowStill(ids.first, palette, dpr);
  final first = Stills.draw(w, h, draw);
  await _try(first.toByteData());
  first.dispose();
}

/// [work]'s value, or null if it fails: a figure not read or not saved is
/// drawn again later, and a move that cannot be solved is reported by the
/// view that shows it.
Future<T?> _try<T>(Future<T> work) =>
    work.then<T?>((v) => v, onError: (Object _) => null);

/// The figure in [bytes], or null if it is not [w] by [h] pixels.
Future<ui.Image?> _decode(Uint8List bytes, int w, int h) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  if (image.width == w && image.height == h) return image;
  image.dispose();
  return null;
}

/// Saves [image] as [file], whole or not at all.
Future<void> _save(ui.Image image, File file) async {
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  final part = await File('${file.path}.part')
      .writeAsBytes(png.buffer.asUint8List(), flush: true);
  await part.rename(file.path);
}

/// Marks [dir]'s set of figures used now, and deletes all but the [_sets]
/// sets used most recently.
Future<void> _used(Directory dir) async {
  await dir.create(recursive: true);
  await File('${dir.path}/used').writeAsString('${DateTime.now()}');
  final sets = [
    for (final d in await dir.parent.list().toList())
      if (d is Directory)
        (
          await File('${d.path}/used').exists()
              ? await File('${d.path}/used').lastModified()
              : DateTime(0),
          d,
        ),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  for (final (_, d) in sets.skip(_sets)) {
    await d.delete(recursive: true);
  }
}

/// Counts frames drawn and fingers or buttons down from now on; the shell
/// starts it as it is built, before anything can be touched.
void _watch() {
  if (_counting) return;
  _counting = true;
  SchedulerBinding.instance.addPersistentFrameCallback((_) => _frames++);
  GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
    if (e is PointerDownEvent) _down.add(e.pointer);
    if (e is PointerUpEvent || e is PointerCancelEvent) _down.remove(e.pointer);
  });
}

Future<void> _quiet() async {
  final s = SchedulerBinding.instance;
  if (ExercisesAhead.hurry) return s.endOfFrame;
  _watch();
  while (true) {
    if (s.hasScheduledFrame) await s.endOfFrame;
    final seen = _frames;
    await Future<void>.delayed(const Duration(milliseconds: 17));
    if (_frames == seen && !s.hasScheduledFrame && _down.isEmpty) return;
  }
}

/// The Exercises tab that [build] makes over a log state. [shown], it
/// follows the log's [state]. Hidden, it keeps the state the steps were
/// last done for ([ExercisesAhead.prepared]), so a write while it is hidden
/// rebuilds nothing until those steps have the new state ready in idle
/// time. Shown again over an older state, it shows that one, hurries the
/// steps, and swaps in the new state once they are done. It builds again
/// only for a new state or new [inputs], the other things [build] reads.
class ExercisesTab extends StatefulWidget {
  const ExercisesTab({
    super.key,
    required this.shown,
    required this.state,
    required this.inputs,
    required this.build,
  });

  final bool shown;
  final AppState state;
  final Object? inputs;
  final Widget Function(AppState state) build;

  @override
  State<ExercisesTab> createState() => _ExercisesTabState();
}

class _ExercisesTabState extends State<ExercisesTab> {
  AppState? _built;
  Object? _inputs;
  Widget? _child;
  var _live = false;

  void _ready() => setState(() {});

  @override
  void initState() {
    super.initState();
    ExercisesAhead.prepared.addListener(_ready);
  }

  @override
  void dispose() {
    ExercisesAhead.prepared.removeListener(_ready);
    ExercisesAhead.hurry = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final ready = ExercisesAhead.prepared.value;
    final use = ready == null || ready == w.state || (w.shown && _live)
        ? w.state
        : ready;
    _live = w.shown && identical(use, w.state);
    ExercisesAhead.hurry = w.shown && !_live;
    if (_child == null || !identical(use, _built) || w.inputs != _inputs) {
      _built = use;
      _inputs = w.inputs;
      _child = w.build(use);
    }
    return _child!;
  }
}
