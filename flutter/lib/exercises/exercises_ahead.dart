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
/// tab's numbers while the moves solve in the background, then draws each
/// figure in the tab's order. A figure that differs from the one saved
/// replaces it, on screen and on disk, so an app that changed a move shows
/// the new one once it is solved. It does nothing unless [on], which the
/// app turns on as it starts.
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

  /// The folder the figures of [body] in [palette] at [dpr] are saved in.
  static Directory saved(String body, Palette palette, double dpr) =>
      Directory('${root.path}/$body-${palette.id}-${dpr.toStringAsFixed(3)}');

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
  final read = <String>{};
  for (final id in ids) {
    final (key, _, _, _) = rowStill(id, palette, dpr);
    if (Stills.kept(key) != null) continue;
    final bytes = await _try(File('${dir.path}/$id.png').readAsBytes());
    final image = bytes == null ? null : await _try(_decode(bytes));
    if (image == null) continue;
    if (!current() || Stills.kept(key) != null) {
      image.dispose();
      if (!current()) return;
      continue;
    }
    Stills.put(key, image);
    read.add(id);
  }
  await _try(_used(dir));
  if (await _try(loadFigure(body).then((_) => true)) == null || !current()) {
    return;
  }
  final solved = {
    for (final id in ids) id: _try(Motions.solved(id).then((_) => true)),
  };
  for (final step in steps) {
    await _quiet();
    if (!current()) return;
    step();
  }
  ExercisesAhead.prepared.value = state;
  for (final id in ids) {
    if (await solved[id]! == null) continue;
    final (key, w, h, draw) = rowStill(id, palette, dpr);
    final file = File('${dir.path}/$id.png');
    final kept = Stills.kept(key);
    if (kept != null && !read.contains(id)) {
      if (!file.existsSync()) await _try(_save(kept, file));
      continue;
    }
    await _quiet();
    if (!current()) return;
    final fresh = Stills.draw(w, h, draw);
    final same = kept != null && await _try(_alike(kept, fresh)) == true;
    if (!current() || same) {
      fresh.dispose();
      if (!current()) return;
      continue;
    }
    Stills.put(key, fresh);
    await _try(_save(fresh, file));
  }
}

/// [work]'s value, or null if it fails: a figure not read or not saved is
/// drawn again later, and a move that cannot be solved is reported by the
/// view that shows it.
Future<T?> _try<T>(Future<T> work) =>
    work.then<T?>((v) => v, onError: (Object _) => null);

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<void> _save(ui.Image image, File file) async => file.writeAsBytes(
  (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
      .asUint8List(),
);

/// Whether [a] and [b] differ by no more than one level in any channel, as
/// one figure drawn twice can.
Future<bool> _alike(ui.Image a, ui.Image b) async {
  final x = (await a.toByteData())!.buffer.asUint8List();
  final y = (await b.toByteData())!.buffer.asUint8List();
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if ((x[i] - y[i]).abs() > 1) return false;
  }
  return true;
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
