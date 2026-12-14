import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// One way to start or log from the Track button, and the page it opens.
typedef TrackOption = ({String label, Glyph glyph, VoidCallback open});

typedef _Span = ({int at, int ms});

/// When each part of the menu moves, in ms from the press that opens it.
/// [lines] and [pills] go by option: Start workout, Log weight, Log food.
final class _Plan {
  const _Plan({
    required this.held,
    required this.stem,
    required this.node,
    required this.lines,
    required this.pills,
  });

  final bool held;
  final _Span stem;
  final _Span node;
  final List<_Span> lines;
  final List<_Span> pills;

  int get ms => [
    _scrim,
    stem,
    node,
    ...lines,
    ...pills,
  ].map((s) => s.at + s.ms).reduce(math.max);
}

const _scrim = (at: 0, ms: 220);

const _tap = _Plan(
  held: false,
  stem: (at: 40, ms: 100),
  node: (at: 130, ms: 140),
  lines: [(at: 270, ms: 190), (at: 210, ms: 180), (at: 150, ms: 180)],
  pills: [(at: 430, ms: 320), (at: 360, ms: 300), (at: 300, ms: 300)],
);

const _bloom = _Plan(
  held: true,
  stem: (at: 20, ms: 200),
  node: (at: 40, ms: 120),
  lines: [(at: 20, ms: 260), (at: 20, ms: 240), (at: 20, ms: 220)],
  pills: [(at: 140, ms: 400), (at: 90, ms: 380), (at: 60, ms: 380)],
);

const _draw = Cubic(0.2, 0.8, 0.2, 1);
const _swollen = 1.08;
const _stem = 26.0;
const _sideRise = 26.0;
const _startRise = 104.0;
const _sideOut = 84.0;
const _bend = 20.0;
const _under = 18.0;
const _node = 8.0;
const _line = 2.0;
const _lineAlpha = 0.6;
const _startHeight = 54.0;
const _sideHeight = 48.0;
const _blur = 2.0;

/// The Track button's menu: a line rises from the button to a node and
/// branches to [options], Start workout straight above it in the accent and
/// the other two either side under it. A tap on the button opens it line by
/// line, each pill unfolding from its line's end; a hold opens it all at once
/// in a quick bloom, a finger dragged onto a pill swells it with a tick and
/// thickens its line, and lifting it there opens that page, while lifting it
/// anywhere else closes the menu. [open] is the menu's state, which the shell
/// also closes on Back, on a tab change and on a tap outside.
class TrackMenu extends StatefulWidget {
  const TrackMenu({
    super.key,
    required this.open,
    required this.options,
    required this.builder,
    this.lift = 0,
  });

  final ValueNotifier<bool> open;

  /// How much longer the stem grows, to clear an undo bar.
  final double lift;
  final List<TrackOption> options;
  final Widget Function(BuildContext context, TrackHold hold) builder;

  @override
  State<TrackMenu> createState() => _TrackMenuState();
}

class _TrackMenuState extends State<TrackMenu> with TickerProviderStateMixin {
  late final _t = AnimationController(vsync: this);
  late final _out = AnimationController(
    vsync: this,
    duration: Motion.trackClose,
  )..addStatusListener(_gone);
  late final _hovers = [
    for (final _ in widget.options)
      AnimationController(vsync: this, duration: Motion.pressOut),
  ];
  late final _motion = TrackMotion._(_t, _out, _hovers);
  late final _keys = [for (final _ in widget.options) GlobalKey()];
  final _geometry = _Geometry();
  final _shown = ValueNotifier(false);
  final _page = GlobalKey();
  final _blurred = ValueNotifier<ui.Image?>(null);
  var _held = false;
  var _snapping = false;
  int? _over;

  @override
  void initState() {
    super.initState();
    widget.open.addListener(_moved);
  }

  @override
  void didUpdateWidget(TrackMenu old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) {
      old.open.removeListener(_moved);
      widget.open.addListener(_moved);
    }
    if (old.lift != widget.lift && _shown.value) _snapNext();
  }

  @override
  void dispose() {
    widget.open.removeListener(_moved);
    for (final c in [_t, _out, ..._hovers]) {
      c.dispose();
    }
    _geometry.dispose();
    _shown.dispose();
    _blurred.value?.dispose();
    _blurred.dispose();
    super.dispose();
  }

  void _moved() {
    final on = Motion.on(context);
    if (widget.open.value) {
      _motion._plan = _held ? _bloom : _tap;
      _t.duration = Duration(milliseconds: _motion._plan.ms);
      _out.value = 1;
      if (_blurred.value == null) _snapNext();
      _shown.value = true;
      if (on) {
        _t.forward(from: 0);
      } else {
        _t.value = 1;
      }
      return;
    }
    _held = false;
    _hover(null);
    _t.stop();
    if (on && _out.value > 0) {
      _out.reverse();
    } else {
      _out.value = 0;
    }
  }

  void _gone(AnimationStatus s) {
    if (!s.isDismissed || widget.open.value || _out.value > 0) return;
    _shown.value = false;
    _drop();
  }

  void _drop() {
    _blurred.value?.dispose();
    _blurred.value = null;
  }

  void _snapNext() {
    if (_snapping) return;
    _snapping = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _snapping = false;
      _snap();
    });
  }

  void _snap() {
    final page = _page.currentContext?.findRenderObject();
    if (!mounted || page is! RenderRepaintBoundary) return;
    final scale = MediaQuery.devicePixelRatioOf(context) / 4;
    final sharp = page.toImageSync(pixelRatio: scale);
    final r = ui.PictureRecorder();
    Canvas(r).drawImage(
      sharp,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: _blur * scale,
          sigmaY: _blur * scale,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = r.endRecording();
    _blurred.value?.dispose();
    _blurred.value = picture.toImageSync(sharp.width, sharp.height);
    picture.dispose();
    sharp.dispose();
  }

  void _close() => widget.open.value = false;

  void _pick(int i) {
    _close();
    widget.options[i].open();
  }

  int? _at(Offset global) {
    for (final (i, k) in _keys.indexed) {
      final box = k.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      if ((box.localToGlobal(Offset.zero) & box.size).contains(global)) {
        return i;
      }
    }
    return null;
  }

  void _hover(int? over) {
    _over = over;
    final on = Motion.on(context);
    for (final (i, h) in _hovers.indexed) {
      final to = i == over ? 1.0 : 0.0;
      if (on) {
        h.animateTo(to, curve: Motion.standard);
      } else {
        h.value = to;
      }
    }
  }

  void _hold() {
    _held = true;
    widget.open.value = true;
  }

  void _pointer(PointerEvent e) {
    if (e is PointerDownEvent && !_shown.value) {
      _shown.value = true;
      _snapNext();
    }
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.open.value) _gone(AnimationStatus.dismissed);
      });
    }
    if (!_held) return;
    switch (e) {
      case PointerMoveEvent():
        final over = _at(e.position);
        if (over == _over) return;
        if (over != null) HapticFeedback.selectionClick();
        _hover(over);
      case PointerUpEvent():
        final over = _at(e.position);
        _held = false;
        _hover(null);
        if (over != null) {
          _pick(over);
        } else {
          _close();
        }
      case PointerCancelEvent():
        _held = false;
        _hover(null);
        _close();
      case _:
    }
  }

  Widget _layer(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final base =
        TabFrame.space(context) -
        Sizes.tabBar / 2 +
        Sizes.trackRise +
        Sizes.trackButton / 2;
    final scaler = MediaQuery.textScalerOf(context);
    final width = MediaQuery.sizeOf(context).width;
    bool fits(String label, double room) =>
        Sizes.icon + Space.sm + _longestWord(label, scaler) <= room;
    final sideStacked = !widget.options
        .skip(1)
        .every((o) => fits(o.label, width / 2 - Space.sm * 2 - Space.lg * 2));
    return ListenableBuilder(
      listenable: Listenable.merge([_shown, widget.open]),
      builder: (context, menu) => Offstage(
        offstage: !_shown.value,
        child: ExcludeFocus(
          excluding: !_shown.value,
          child: IgnorePointer(ignoring: !widget.open.value, child: menu),
        ),
      ),
      child: RepaintBoundary(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _close,
                child: CustomPaint(painter: _Scrim(_motion, _blurred, p.scrim)),
              ),
            ),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomMultiChildLayout(
                  delegate: _Place(_geometry, base: base, lift: widget.lift),
                  children: [
                    LayoutId(
                      id: _geometry,
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: TrackLines(_motion, _geometry, p.accent),
                        ),
                      ),
                    ),
                    for (final (i, o) in widget.options.indexed)
                      LayoutId(
                        id: i,
                        child: _Unfold(
                          motion: _motion,
                          index: i,
                          child: _Pill(
                            key: _keys[i],
                            option: o,
                            primary: i == 0,
                            stacked: i == 0
                                ? !fits(
                                    o.label,
                                    width - Space.sm * 2 - Space.lg * 2,
                                  )
                                : sideStacked,
                            motion: _motion,
                            index: i,
                            onTap: () => _pick(i),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, (
    onHold: _hold,
    onPointer: _pointer,
    open: widget.open,
    page: _page,
    layer: Builder(builder: _layer),
  ));
}

/// Where the Track menu's opening or closing stands: each part's progress
/// from 0 to 1, read by its painter and pills on every frame.
final class TrackMotion {
  TrackMotion._(this._t, this._out, this._hovers)
    : tick = Listenable.merge([_t, _out, ..._hovers]);

  final AnimationController _t;
  final AnimationController _out;
  final List<AnimationController> _hovers;
  final Listenable tick;
  _Plan _plan = _tap;

  /// Whether the menu opened on a hold, as a quick bloom.
  bool get held => _plan.held;

  double get _ms => _t.value * _plan.ms;
  double get _o => Motion.standard.transform(_out.value);
  double _at(_Span s) => ((_ms - s.at) / s.ms).clamp(0.0, 1.0);

  double get scrim => Motion.standard.transform(_at(_scrim)) * _o;
  double get stem => _draw.transform(_at(_plan.stem)) * _o;

  /// The node's size, or with a hold its opacity, as a share of full.
  double get node {
    final r = _at(_plan.node);
    return (held ? Motion.standard.transform(r) : _spring(r)) * _o;
  }

  /// How much of option [i]'s line is drawn.
  double line(int i) => _draw.transform(_at(_plan.lines[i])) * _o;

  /// Option [i]'s pill, from 0 (not yet shown) to 1 (in place), on a
  /// straight clock; [grow] is the same on its spring.
  double pill(int i) => _at(_plan.pills[i]) * _o;
  double grow(int i) => _spring(_at(_plan.pills[i])) * _o;

  /// A held finger over option [i], from 0 to 1.
  double hover(int i) => _hovers[i].value;

  static double _spring(double r) => r <= 0
      ? 0
      : r >= 1
      ? 1
      : Motion.overshoot.transform(r);
}

final class _Geometry extends ChangeNotifier {
  List<Path> paths = const [];
  List<ui.PathMetric> metrics = const [];
  Offset node = Offset.zero;

  void set(Offset node, List<Path> paths) {
    this.node = node;
    this.paths = paths;
    metrics = [for (final p in paths) p.computeMetrics().first];
    notifyListeners();
  }
}

/// Lays the pills out around the node, the line's end [base] above the
/// screen's bottom plus [lift]: side pills shrink their gap to the centre
/// line before their text wraps, and Start workout rises over them when they
/// grow taller.
class _Place extends MultiChildLayoutDelegate {
  _Place(this.geometry, {required this.base, required this.lift});

  final _Geometry geometry;
  final double base;
  final double lift;

  @override
  void performLayout(Size size) {
    final s = size.width / 360;
    final cx = size.width / 2;
    final from = Offset(cx, size.height - base);
    final node = from.translate(0, -(_stem * s + lift));
    final side = BoxConstraints(maxWidth: cx - Space.sm * 2);
    final start = layoutChild(
      0,
      BoxConstraints(maxWidth: size.width - Space.sm * 2),
    );
    final right = layoutChild(1, side);
    final left = layoutChild(2, side);
    final sideBottom = node.dy - _sideRise * s;
    final sideTop = sideBottom - math.max(right.height, left.height);
    final startBottom = math.min(node.dy - _startRise * s, sideTop - Space.sm);
    double x(Size z, double sign) {
      final lo = Space.sm + z.width / 2;
      final hi = cx - Space.sm - z.width / 2;
      return cx + sign * (_sideOut * s).clamp(lo, math.max(lo, hi));
    }

    final ends = [
      Offset(cx, startBottom),
      Offset(x(right, 1), sideBottom),
      Offset(x(left, -1), sideBottom),
    ];
    for (final (i, z) in [start, right, left].indexed) {
      positionChild(i, ends[i] - Offset(z.width / 2, z.height));
    }
    layoutChild(geometry, BoxConstraints.tight(size));
    positionChild(geometry, Offset.zero);
    geometry.set(node, [
      Path()
        ..moveTo(from.dx, from.dy)
        ..lineTo(node.dx, node.dy),
      Path()
        ..moveTo(node.dx, node.dy)
        ..lineTo(ends[0].dx, ends[0].dy),
      for (final e in ends.skip(1))
        Path()
          ..moveTo(node.dx, node.dy)
          ..cubicTo(
            node.dx,
            node.dy - _bend * s,
            e.dx,
            e.dy + _under * s,
            e.dx,
            e.dy,
          ),
    ]);
  }

  @override
  bool shouldRelayout(_Place old) =>
      old.geometry != geometry || old.base != base || old.lift != lift;
}

/// The Track menu's stem, node and the line to each pill, each drawn from
/// the button outward as far as [motion] has it.
class TrackLines extends CustomPainter {
  TrackLines(this.motion, this.geometry, this.color)
    : super(repaint: Listenable.merge([motion.tick, geometry]));

  final TrackMotion motion;
  final ChangeNotifier geometry;
  final Color color;

  _Geometry get _g => geometry as _Geometry;

  /// The stem, then the line to each option, at rest.
  List<Path> get paths => _g.paths;

  /// How wide option [i]'s line is drawn, in dp.
  double width(int i) => _line + motion.hover(i);

  @override
  void paint(Canvas canvas, Size size) {
    final g = _g;
    if (g.metrics.isEmpty) return;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void draw(ui.PathMetric m, double drawn, double width, double alpha) {
      if (drawn <= 0) return;
      canvas.drawPath(
        m.extractPath(0, m.length * drawn),
        pen
          ..strokeWidth = width
          ..color = withAlpha(color, alpha),
      );
    }

    draw(g.metrics[0], motion.stem, _line, _lineAlpha);
    for (var i = 0; i < g.metrics.length - 1; i++) {
      final h = motion.hover(i);
      draw(
        g.metrics[i + 1],
        motion.line(i),
        width(i),
        ui.lerpDouble(_lineAlpha, 1, h)!,
      );
    }
    final n = motion.node;
    if (n <= 0) return;
    canvas.drawCircle(
      g.node,
      _node / 2 * (motion.held ? 1 : n),
      Paint()..color = withAlpha(color, motion.held ? n.clamp(0.0, 1.0) : 1),
    );
  }

  @override
  bool shouldRepaint(TrackLines old) =>
      old.motion != motion || old.geometry != geometry || old.color != color;
}

/// The page dimmed and slightly blurred behind the menu, as far as [motion]
/// has its scrim: the blur is [blurred], a still of the page blurred once as
/// the menu opens at a quarter of the screen's pixels (ADR 19), so no frame
/// blurs the page again.
class _Scrim extends CustomPainter {
  _Scrim(this.motion, this.blurred, this.color)
    : super(repaint: Listenable.merge([motion.tick, blurred]));

  final TrackMotion motion;
  final ValueNotifier<ui.Image?> blurred;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = motion.scrim;
    if (shown <= 0) return;
    final rect = Offset.zero & size;
    if (blurred.value case final b?) {
      canvas.drawImageRect(
        b,
        Offset.zero & Size(b.width.toDouble(), b.height.toDouble()),
        rect,
        Paint()
          ..color = withAlpha(Shades.black, shown)
          ..filterQuality = FilterQuality.low,
      );
    }
    canvas.drawRect(rect, Paint()..color = withAlpha(color, color.a * shown));
  }

  @override
  bool shouldRepaint(_Scrim old) =>
      old.motion != motion || old.blurred != blurred || old.color != color;
}

double _longestWord(String label, TextScaler scaler) {
  var widest = 0.0;
  for (final word in label.split(' ')) {
    final t = TextPainter(
      text: TextSpan(text: word, style: TextStyles.headline),
      textScaler: scaler,
      textDirection: TextDirection.ltr,
    )..layout();
    widest = math.max(widest, t.width);
    t.dispose();
  }
  return widest;
}

/// Option [index]'s pill as the menu opens: unfolding from its line's end
/// after a tap, rising from under it after a hold, and swelling while a held
/// finger is over it.
class _Unfold extends StatelessWidget {
  const _Unfold({
    required this.motion,
    required this.index,
    required this.child,
  });

  final TrackMotion motion;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: motion.tick,
    builder: (context, child) {
      final shown = motion.pill(index);
      final v = motion.grow(index);
      final swell = ui.lerpDouble(1, _swollen, motion.hover(index))!;
      final (sx, sy, dy) = motion.held
          ? (
              ui.lerpDouble(0.3, 1, v)!,
              ui.lerpDouble(0.3, 1, v)!,
              (1 - v) * (index == 0 ? 140.0 : 60.0),
            )
          : (ui.lerpDouble(0.15, 1, v)!, ui.lerpDouble(0.6, 1, v)!, 0.0);
      return Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.translationValues(0, dy, 0)
          ..scaleByDouble(sx * swell, sy * swell, 1, 1),
        child: Opacity(opacity: (shown / 0.15).clamp(0.0, 1.0), child: child),
      );
    },
    child: child,
  );
}

/// One option: a raised capsule with its glyph and label, in the accent when
/// [primary], stepped while a held finger is over it; its label fades in over
/// the last 55% of its unfolding.
class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.option,
    required this.primary,
    required this.stacked,
    required this.motion,
    required this.index,
    required this.onTap,
  });

  final TrackOption option;
  final bool primary;

  /// Whether the glyph sits over the label, which then wraps between words.
  final bool stacked;
  final TrackMotion motion;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fill = primary ? p.accent : p.elevated;
    final pressed = primary ? Shades.pressedTint : p.fillPressed;
    final label = Txt(
      option.label,
      TextStyles.headline,
      color: primary ? p.onAccent : p.fg,
      align: TextAlign.center,
    );
    return PhysicalShape(
      clipper: const ShapeBorderClipper(shape: StadiumBorder()),
      elevation: Elevation.bar,
      color: fill,
      shadowColor: Shades.black,
      child: ListenableBuilder(
        listenable: motion._hovers[index],
        builder: (context, child) => Pressable(
          onTap: onTap,
          shape: const StadiumBorder(),
          fill: motion.hover(index) > 0.5 ? over(pressed, fill) : fill,
          pressedFill: pressed,
          label: option.label,
          child: child!,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: primary ? _startHeight : _sideHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.lg,
              vertical: Space.sm,
            ),
            child: ListenableBuilder(
              listenable: motion.tick,
              builder: (context, child) => Opacity(
                opacity: ((motion.pill(index) - 0.45) / 0.55).clamp(0.0, 1.0),
                child: child,
              ),
              child: ExcludeSemantics(
                child: Flex(
                  direction: stacked ? Axis.vertical : Axis.horizontal,
                  mainAxisSize: MainAxisSize.min,
                  spacing: stacked ? Space.xs : Space.sm,
                  children: [
                    GlyphIcon(
                      option.glyph,
                      color: primary ? p.onAccent : p.accent,
                    ),
                    if (stacked) label else Flexible(child: label),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
