import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Focus;

import '../form/figure.dart';
import '../form/fit.dart';
import '../form/focus.dart';
import '../form/motion.dart' as form;
import '../form/motions.dart';
import '../form/skin.dart';
import '../form/worked.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'scene.dart';
import 'stills.dart';

const _dragDegPerPx = 0.4;

/// How fast the camera circles the figure when no finger holds it: one turn
/// in 30 s.
const _spinDegPerSec = 12.0;

/// One breath at rest, in seconds.
const _breathSec = 4.2;

/// The smaller side, in dp, of the view the line's width is measured in, and
/// the thinnest a smaller view's line gets.
const _inkDp = 1.5;
const _inkView = 240.0;
const _inkMin = 0.5;

/// The orbit camera angles: pitch stays between the floor plane (0) and
/// straight down, and while no finger [held] it a playing view [spin]s it.
final class Orbit extends ChangeNotifier {
  Orbit([this._home = defaultYaw]) : yaw = _home;

  final double _home;
  double yaw;
  double pitch = defaultPitch;
  bool held = false;

  void spin(double sec) {
    if (held) return;
    yaw = (yaw + sec * _spinDegPerSec).remainder(360);
    notifyListeners();
  }

  /// Turns by a drag of [dx], [dy] pixels.
  void drag(double dx, double dy) {
    yaw = (yaw - dx * _dragDegPerPx).remainder(360);
    pitch = clampPitch(pitch + dy * _dragDegPerPx);
    notifyListeners();
  }

  void reset() {
    yaw = _home;
    pitch = defaultPitch;
    notifyListeners();
  }
}

final _loading = <String, Future<void Function()>>{};

/// Reads the body the figure wears and its skin from the bundle, once: every
/// caller shares the one read, whatever zone asked first.
Future<void> loadFigure([String? name]) {
  final n = name ?? Figure.shape;
  if (Figure.loaded(n)) return Future.value();
  return (_loading[n] ??= Figure.shared(
    () => rootBundle
        .load('assets/form/skin-$n.bin')
        .then((bytes) {
          Skin.load(n, bytes);
          return rootBundle.load('assets/form/figure-$n.bin');
        })
        .then((bytes) => Figure.load(n, bytes)),
  )).then((done) => done());
}

/// The exercise or stretch [id] as a 3D figure you can orbit: drag to turn
/// around it or look down on it, double-tap to reset; let go and the camera
/// circles it again. It loops one rep at the move's tempo; [still] freezes
/// it at one point of the rep and stops the clock and the circling. [time],
/// read every frame, sets the seconds into the rep instead of the clock.
/// [focus], asked once the figure is ready, lights where a stretch is felt
/// or the muscles an exercise works, rising with the rep while the figure is
/// [moving]; [mirror] shows the other side. The camera holds the whole body
/// and what it lifts, and stays put through the rep and any turn by hand
/// ([form.Motion.tilting]); a wall or a box may run out of view. A [still]
/// view goes in close on the far end of the rep, pads and all
/// ([form.Motion.resting]), and, as [turning] goes to 1, out to what holds
/// the rep from every side ([form.Motion.turning]).
/// It draws [waiting] until the body is read from the bundle and the move is
/// solved on it in the background, and draws plain until a stretch's [focus]
/// is weighed on it there too; a worked muscle lights at once, its edges
/// soft until [Tones.muscles] is painted. When the body changes it keeps
/// drawing the one it has until the new one is ready. A body that cannot be
/// read or a move that cannot be solved is reported to [FlutterError] and
/// leaves the figure as it was, and the view asks again once its move or
/// body changes. A [still] view that [keep]s draws once: its frame is kept
/// as an image by move, size, palette, body, pose, angle, focus and
/// [turning], once [Tones.muscles] is painted if it lights muscles, so a list
/// of them costs nothing a frame.
class FormView extends StatefulWidget {
  const FormView(
    this.id, {
    super.key,
    this.focus,
    this.mirror = false,
    this.still,
    this.time,
    this.orbit,
    this.turning = 0,
    this.moving,
    this.keep = false,
    this.waiting,
  });

  final String id;
  final Focus? Function()? focus;
  final bool mirror;
  final double? still;
  final double Function()? time;
  final Orbit? orbit;
  final double turning;
  final bool? moving;
  final bool keep;

  /// Shown until the figure can be drawn.
  final Widget? waiting;

  @override
  State<FormView> createState() => _FormViewState();
}

class _FormViewState extends State<FormView>
    with SingleTickerProviderStateMixin {
  final _scene = Scene();
  final _clock = ValueNotifier(Duration.zero);
  Ticker? _ticker;
  Duration _last = Duration.zero;
  (String, form.Motion)? _held;
  String? _asked;
  (String, String)? _failed;
  (Focus, String)? _weighing;
  Focus? _focus;
  Orbit? _own;
  (Palette, Tones)? _tones;
  final _shown = Shown();

  Orbit get _orbit =>
      widget.orbit ?? (_own ??= Orbit(Motions.of(widget.id).yaw ?? defaultYaw));

  bool _wants(String body) =>
      _held?.$1 != body && _asked != body && _failed != (widget.id, body);

  void _sync() {
    final body = Figure.shape;
    if (!_wants(body)) return;
    if (!Figure.loaded(body)) {
      _ask(body, loadFigure(body));
    } else if (Motions.ready(widget.id) case final motion?) {
      _held = (body, motion);
    } else if (!Motions.apart) {
      _held = (body, Motions.of(widget.id)..solve());
    } else {
      _ask(body, Motions.solved(widget.id));
    }
  }

  void _ask(String body, Future<Object?> work) {
    final id = widget.id;
    _asked = body;
    work.then(
      (_) {
        if (_asked == body) _asked = null;
        if (mounted) setState(_sync);
      },
      onError: (Object e, StackTrace s) {
        if (_asked == body) _asked = null;
        _failed = (id, body);
        _report(e, s, 'while drawing $id on the $body body');
      },
    );
  }

  /// [focus] once it is weighed on [body]; until then null, so the figure
  /// draws plain, while a background isolate weighs it.
  Focus? _weighed(Focus? focus, String body) {
    if (focus == null || !Motions.apart || focus.weighed(body)) return focus;
    if (_weighing != (focus, body) && Figure.loaded(body)) {
      _weighing = (focus, body);
      focus.weigh(body).then(
        (_) {
          if (mounted) setState(() {});
        },
        onError: (Object e, StackTrace s) =>
            _report(e, s, 'while lighting ${widget.id} on the $body body'),
      );
    }
    return null;
  }

  void _report(Object e, StackTrace s, String context) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: s,
          library: 'form view',
          context: ErrorDescription(context),
        ),
      );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(FormView old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _held = null;
      _asked = null;
      _focus = null;
      _own?.dispose();
      _own = null;
      _shown.dispose();
    }
    _sync();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _clock.dispose();
    _own?.dispose();
    _shown.dispose();
    super.dispose();
  }

  void _tick(Duration at) {
    if (_wants(Figure.shape)) setState(_sync);
    _orbit.spin((at - _last).inMicroseconds / 1e6);
    _last = at;
    _clock.value = at;
  }

  bool get _live => _ticker?.isActive ?? false;

  void _clockFor(bool live) {
    if (live && !_live) {
      (_ticker ??= createTicker(_tick)).start();
    } else if (!live && _live) {
      _ticker!.stop();
      _last = Duration.zero;
      _clock.value = Duration.zero;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final held = _held;
    final keeps = widget.keep && widget.still != null;
    if (held == null && !keeps) {
      _clockFor(false);
      return widget.waiting ?? const SizedBox.expand();
    }
    final (body, motion) = held ?? (Figure.shape, null);
    _focus ??= widget.focus?.call();
    final tones = switch (_tones) {
      (final q, final t) when identical(q, p) => t,
      _ => (_tones = (p, Tones(p))).$2,
    };
    _clockFor(widget.still == null && Motion.on(context));
    final orbit = _orbit;
    final painter = _FormPainter(
      kept: keeps ? (widget.id, p) : null,
      shown: _shown,
      body: body,
      scene: _scene,
      tones: tones,
      motion: motion,
      focus: _weighed(_focus, body),
      orbit: orbit,
      clock: _clock,
      still: widget.still,
      time: widget.time,
      turning: widget.turning,
      moving: widget.moving ?? (widget.still == null && _live),
      dpr: MediaQuery.devicePixelRatioOf(context),
    );
    Widget view = CustomPaint(painter: painter, size: Size.infinite);
    if (widget.still == null) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      view = RawGestureDetector(
        gestures: {
          _FirstPan: GestureRecognizerFactoryWithHandlers<_FirstPan>(
            _FirstPan.new,
            (r) => r
              ..onStart = (_) {
                orbit.held = true;
              }
              ..onUpdate = (d) {
                orbit.drag(d.delta.dx * dpr, d.delta.dy * dpr);
              }
              ..onEnd = (_) {
                orbit.held = false;
              }
              ..onCancel = () {
                orbit.held = false;
              },
          ),
          DoubleTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
                DoubleTapGestureRecognizer.new,
                (r) => r.onDoubleTap = orbit.reset,
              ),
        },
        child: view,
      );
    }
    return Semantics(
      label: '3D exercise form. Drag to look around it, double-tap to reset.',
      child: ClipRect(
        child: Transform.flip(flipX: widget.mirror, child: view),
      ),
    );
  }
}

final _tones = Expando<Tones>();

/// The still a [FormView] of [id] that [FormView.keep]s shows at [still],
/// lit by [focus] and at its move's own angle, [size] dp at [dpr] in [palette]:
/// its key in [Stills], its width and height in pixels, and how to draw it,
/// which needs the move solved on the body the figure wears.
(Object, int, int, void Function(ui.Canvas)) keptStill(
  String id,
  double still,
  Size size,
  double dpr,
  Palette palette,
  Focus? focus,
) {
  final yaw = Motions.of(id).yaw ?? defaultYaw;
  _FormPainter painter(form.Motion? motion) => _FormPainter(
    kept: (id, palette),
    shown: Shown(),
    body: Figure.shape,
    scene: Stills.scene,
    tones: _tones[palette] ??= Tones(palette),
    motion: motion,
    focus: focus,
    orbit: Orbit(yaw),
    clock: ValueNotifier(Duration.zero),
    still: still,
    time: null,
    turning: 0,
    moving: false,
    dpr: dpr,
  );
  return (
    painter(null)._key(size),
    (size.width * dpr).ceil(),
    (size.height * dpr).ceil(),
    (c) => painter(Motions.ready(id))._draw(c..scale(dpr), size, Stills.scene),
  );
}

/// A drag that claims the pointer at touch slop, before a list around the
/// figure can take a vertical one for a scroll.
class _FirstPan extends PanGestureRecognizer {
  _FirstPan();

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved.abs() >
      computeHitSlop(pointerDeviceKind, gestureSettings);
}

class _FormPainter extends CustomPainter {
  _FormPainter({
    required this.kept,
    required this.shown,
    required this.body,
    required this.scene,
    required this.tones,
    required this.motion,
    required this.focus,
    required this.orbit,
    required this.clock,
    required this.still,
    required this.time,
    required this.turning,
    required this.moving,
    required this.dpr,
  }) : super(
         repaint: Listenable.merge([
           orbit,
           clock,
           kept == null ? null : Stills.turn,
           Tones.painted,
         ]),
       );

  final (String, Palette)? kept;
  final Shown shown;
  final String body;
  final Scene scene;
  final Tones tones;
  final form.Motion? motion;
  final Focus? focus;
  final Orbit orbit;
  final ValueNotifier<Duration> clock;
  final double? still;
  final double Function()? time;
  final double turning;
  final bool moving;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (kept == null) return _draw(canvas, size, scene);
    final w = (size.width * dpr).ceil();
    final h = (size.height * dpr).ceil();
    final key = _key(size);
    final image = shown.show(
      motion == null || Stills.kept(key) == null && !_painted
          ? Stills.kept(key)
          : Stills.of(
              key,
              w,
              h,
              (c) => _draw(c..scale(dpr), size, Stills.scene),
            ),
    );
    if (image == null) return;
    canvas
      ..save()
      ..scale(1 / dpr)
      ..drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Offset.zero & Size(w.toDouble(), h.toDouble()),
        Paint(),
      )
      ..restore();
  }

  Object _key(Size size) => (
    kept!.$1,
    body,
    size.width * dpr,
    size.height * dpr,
    kept!.$2,
    still,
    orbit.yaw,
    orbit.pitch,
    focus,
    turning,
  );

  bool get _painted => !(focus?.worked ?? false) || tones.muscles != null;

  /// Where the figure sits in a view [w] by [h]: a still in the square in its
  /// middle, as in its row, so that opening the row moves nothing.
  (double, double, double) _frame(form.Motion motion, double w, double h) {
    if (still == null) return motion.tilting.fill(w, h);
    final side = math.min(w, h);
    final (f, x, y) = motion.resting.fill(side, side);
    final (f1, x1, y1) = motion.turning.fill(w, h);
    double go(double from, double to) => from + (to - from) * turning;
    return (go(f, f1), go(x + (w - side) / 2, x1), go(y + (h - side) / 2, y1));
  }

  void _draw(Canvas canvas, Size size, Scene scene) {
    final motion = this.motion!;
    final sec = clock.value.inMicroseconds / 1e6;
    final d = still ?? motion.tempo.at(time?.call() ?? sec);
    final breath = still != null
        ? 0.0
        : 0.5 - 0.5 * math.cos(2 * math.pi * sec / _breathSec);
    final ink =
        math.max(
          _inkDp * math.min(1.0, size.shortestSide / _inkView),
          _inkMin,
        ) *
        dpr;
    final f = focus;
    final lit = f != null && f.worked
        ? Worked.strength(motion.tempo, d, moving && !f.held)
        : 1.0;
    canvas
      ..save()
      ..scale(1 / dpr);
    Figure.wearing(
      body,
      () => scene.draw(
        canvas,
        size.width * dpr,
        size.height * dpr,
        motion,
        d,
        breath,
        orbit.yaw,
        orbit.pitch,
        tones,
        f,
        ink,
        frame: _frame(motion, size.width * dpr, size.height * dpr),
        glow: lit,
      ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FormPainter old) => true;
}

/// A collapsed Show form row that opens the exercise's 3D figure inline, in
/// a well about as tall as a phone's row is wide, since the figure is framed
/// to fit any angle it turns to; it loads and animates nothing until opened,
/// and is absent for an exercise with no motion of its own. It opens by itself
/// once [open] turns true, then runs [onOpened].
class FormToggle extends StatefulWidget {
  const FormToggle(this.exId, {super.key, this.open = false, this.onOpened});

  final String exId;
  final bool open;
  final VoidCallback? onOpened;

  @override
  State<FormToggle> createState() => _FormToggleState();
}

class _FormToggleState extends State<FormToggle> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _opens();
  }

  @override
  void didUpdateWidget(FormToggle old) {
    super.didUpdateWidget(old);
    if (!old.open) _opens();
  }

  void _opens() {
    if (!widget.open || Motions.resolve(widget.exId) == null) return;
    _open = true;
    if (widget.onOpened case final opened?) {
      WidgetsBinding.instance.addPostFrameCallback((_) => opened());
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = Motions.resolve(widget.exId);
    if (id == null) return const SizedBox.shrink();
    final p = RepsilonTheme.of(context);
    final label = _open ? 'Hide form' : 'Show form';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: () => setState(() => _open = !_open),
          label: label,
          scale: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
            child: Row(
              children: [
                Txt(label, TextStyles.subhead, color: p.fg2),
                const SizedBox(width: Space.xs),
                Transform.rotate(
                  angle: _open ? math.pi / 2 : 0,
                  child: GlyphIcon(Glyph.chevronRight, color: p.fg2, size: 16),
                ),
              ],
            ),
          ),
        ),
        if (_open)
          Container(
            height: 320,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.fill,
              borderRadius: BorderRadius.circular(Radii.lg),
            ),
            child: FormView(id, focus: () => Worked.of(widget.exId)),
          ),
      ],
    );
  }
}
