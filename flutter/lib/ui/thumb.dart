import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/widgets.dart';

import 'theme.dart';

const maxStretch = 0.18;
const liftGrowX = 0.06;
const liftGrowY = 0.6;

double _tanh(double x) {
  final e = math.exp(2 * x);
  return e.isInfinite ? 1 : (e - 1) / (e + 1);
}

/// The stretch a thumb moving at [velocity] segments a second wants.
double stretchFor(double velocity) => maxStretch * _tanh(velocity.abs() / 5);

/// Width and height scale for [stretch], keeping the thumb's area.
(double, double) thumbScale(double stretch) {
  final s = 1 + stretch.clamp(-0.4, maxStretch);
  return (s, 1 / s);
}

/// The thumb centered at [cx], [cy] in a [w] by [h] segment, a pill where
/// [corner] is null.
RRect thumbPill(
  double cx,
  double cy,
  double w,
  double h,
  double lift,
  double stretch, [
  double? corner,
]) {
  final (sx, sy) = thumbScale(stretch);
  final pw = w * (1 + liftGrowX * lift) * sx;
  final ph = h * (1 + liftGrowY * lift) * sy;
  return RRect.fromLTRBR(
    cx - pw / 2,
    cy - ph / 2,
    cx + pw / 2,
    cy + ph / 2,
    Radius.circular(corner ?? ph / 2),
  );
}

/// One step of a damped spring pulling [x], moving at [v], toward [to] over
/// [dt] seconds.
(double, double) springStep(
  double x,
  double v,
  double to,
  double dt,
  double stiffness,
  double damping,
) {
  var nx = x, nv = v;
  final c = 2 * damping * math.sqrt(stiffness);
  final h = dt / 4;
  for (var i = 0; i < 4; i++) {
    nv += (-stiffness * (nx - to) - c * nv) * h;
    nx += nv * h;
  }
  return (nx, nv);
}

/// A segmented thumb's motion: moved by a drag, [x] follows on the
/// lightly underdamped [Motion.follow] spring and [stretch] chases its speed;
/// moved by a tap, it glides on the critically damped [Motion.highlight]
/// spring with no squash.
class ThumbMotion {
  ThumbMotion(this.x);

  double x;
  double stretch = 0;
  double _v = 0, _sv = 0;
  bool momentum = false;

  bool step(double to, double dt) {
    final (k, d) = momentum
        ? (Motion.follow.stiffness, 0.7)
        : (Motion.highlight.stiffness, 1.0);
    final (nx, nv) = springStep(x, _v, to, dt, k, d);
    x = nx;
    _v = nv;
    final (ns, nsv) = springStep(
      stretch,
      _sv,
      momentum ? stretchFor(_v) : 0,
      dt,
      Motion.squashStiffness,
      momentum ? Motion.squashDamping : 1,
    );
    stretch = ns;
    _sv = nsv;
    final rest =
        (x - to).abs() < 1e-3 &&
        _v.abs() < 1e-2 &&
        stretch.abs() < 1e-3 &&
        _sv.abs() < 1e-2;
    if (rest) land(to);
    return rest;
  }

  void land(double to) {
    x = to;
    _v = 0;
    stretch = 0;
    _sv = 0;
  }
}

/// What holding segment [at] for [Motion.longPress] does, and the name a
/// screen reader offers it by.
typedef SegmentHold = ({int at, String label, VoidCallback onHold});

/// [count] equal segments on a [frame] with one [thumb] pill sliding under
/// them: tap a segment, or drag the thumb and let go over one. Given the
/// [pager] that shows the segments' pages, the thumb follows a swipe of the
/// pages as it goes, stretching with its speed. With [onDown]
/// a segment is chosen as the finger lands. Only a finger landing on the
/// thumb drags it; held, the bar swells and the thumb lifts. [segment] draws
/// segment i on the bar, and again on the thumb when its second argument is
/// true. Each segment is a selectable tab named by [labels]; one with an
/// empty label is a gap with no tab. A held segment that has a [hold] runs it.
class ThumbRow extends StatefulWidget {
  const ThumbRow({
    super.key,
    required this.count,
    required this.selected,
    required this.onSelect,
    required this.thumb,
    required this.frame,
    required this.cellHeight,
    required this.labels,
    required this.segment,
    this.onDown = false,
    this.ring,
    this.pager,
    this.corner,
    this.hold,
  });

  final int count;
  final int selected;
  final ValueChanged<int> onSelect;
  final Color thumb;
  final Widget frame;
  final double cellHeight;
  final List<String> labels;
  final Widget Function(int i, bool onThumb) segment;
  final bool onDown;
  final Color? ring;
  final PageController? pager;
  final double? corner;
  final SegmentHold? hold;

  @override
  State<ThumbRow> createState() => _ThumbRowState();
}

class _ThumbRowState extends State<ThumbRow> with TickerProviderStateMixin {
  late final motion = ThumbMotion(widget.selected.toDouble());
  late final Ticker _ticker = createTicker(_tick);
  late final _lift = AnimationController.unbounded(vsync: this)
    ..addListener(_redraw);
  late final _swell = AnimationController.unbounded(vsync: this, value: 1)
    ..addListener(_redraw);
  Duration? _last;
  double? _drag;
  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _far = false;
  bool _dragging = false;
  bool _held = false;
  double _from = 0;
  double _spot = 0;
  Timer? _hold;
  double _width = 0;
  late final _gestures = <Type, GestureRecognizerFactory>{
    TapGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          () => TapGestureRecognizer(debugOwner: this),
          (r) => r.onTapUp = _tapUp,
        ),
    _GrabRecognizer: GestureRecognizerFactoryWithHandlers<_GrabRecognizer>(
      () => _GrabRecognizer(_grabs, this),
      (r) => r
        ..onStart = _dragStart
        ..onUpdate = _dragUpdate
        ..onEnd = _dragEnd
        ..onCancel = _dragCancel,
    ),
    _HoldRecognizer: GestureRecognizerFactoryWithHandlers<_HoldRecognizer>(
      () => _HoldRecognizer(
        (at) => widget.hold != null && _index(at.dx) == widget.hold!.at,
        this,
      ),
      (r) => r.onLongPress = () => widget.hold?.onHold(),
    ),
  };

  double get _target => _drag ?? _swipe ?? widget.selected.toDouble();

  double? get _swipe {
    final pager = widget.pager;
    if (pager == null || !pager.hasClients) return null;
    final at = pager.position;
    if (at.userScrollDirection == ScrollDirection.idle ||
        !at.hasContentDimensions) {
      return null;
    }
    return pager.page?.clamp(0, widget.count - 1.0);
  }

  void _paged() {
    if (_swipe != null) motion.momentum = true;
    _chase();
  }

  @override
  void initState() {
    super.initState();
    widget.pager?.addListener(_paged);
  }

  double get _segmentWidth => (_width - 2 * Space.xs) / widget.count;
  double _offThumb(double x) =>
      (x -
              Space.xs -
              (motion.x.clamp(0, widget.count - 1) + 0.5) * _segmentWidth)
          .abs();
  bool _grabs(Offset at) =>
      _offThumb(at.dx) <= _segmentWidth / 2 + Sizes.thumbGrab;

  void _redraw() => setState(() {});

  @override
  void didUpdateWidget(ThumbRow old) {
    super.didUpdateWidget(old);
    if (old.pager != widget.pager) {
      old.pager?.removeListener(_paged);
      widget.pager?.addListener(_paged);
    }
    if (old.selected != widget.selected) _chase();
  }

  void _chase() {
    if (!Motion.on(context)) {
      motion.land(_target);
      _ticker.stop();
      setState(() {});
      return;
    }
    if (!_ticker.isActive && motion.x != _target) {
      _last = null;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final dt = _last == null
        ? 1 / 60
        : math.min((now - _last!).inMicroseconds / 1e6, 1 / 20);
    _last = now;
    setState(() {
      if (motion.step(_target, dt)) _ticker.stop();
    });
  }

  void _setHeld(bool held) {
    if (_held == held) return;
    _held = held;
    _springTo(_lift, held ? 1 : 0, Motion.lift);
    _springTo(_swell, held ? Motion.swellScale : 1, Motion.swell);
  }

  void _springTo(AnimationController c, double to, SpringDescription s) {
    if (!Motion.on(context)) {
      c.value = to;
      return;
    }
    c.animateWith(SpringSimulation(s, c.value, to, c.velocity));
  }

  void _pick(int i) {
    motion.momentum = false;
    widget.onSelect(i);
  }

  int _index(double x) =>
      ((x - Space.xs) / _segmentWidth).floor().clamp(0, widget.count - 1);

  void _down(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    final off = _offThumb(_downAt.dx);
    _far = !_grabs(_downAt);
    if (_far && widget.onDown) _pick(_index(_downAt.dx));
    if (off <= _segmentWidth / 2) {
      _hold = Timer(Motion.longPress, () => _setHeld(true));
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if ((e.localPosition - _downAt).distance > Motion.touchSlop) {
      _hold?.cancel();
    }
  }

  void _release(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _hold?.cancel();
    if (!_dragging) _setHeld(false);
  }

  void _tapUp(TapUpDetails d) {
    if (!(_far && widget.onDown)) _pick(_index(d.localPosition.dx));
  }

  void _dragStart(DragStartDetails d) {
    _hold?.cancel();
    _dragging = true;
    _setHeld(true);
    motion.momentum = true;
    _from = _target;
    _spot = _from;
    _downAt = d.localPosition;
  }

  void _dragUpdate(DragUpdateDetails d) {
    _spot = (_from + (d.localPosition.dx - _downAt.dx) / _segmentWidth).clamp(
      0,
      widget.count - 1.0,
    );
    _drag = _spot;
    _chase();
  }

  void _dragEnd(DragEndDetails d) {
    _drag = null;
    widget.onSelect(_spot.round());
    _chase();
    _dragCancel();
  }

  void _dragCancel() {
    _drag = null;
    _dragging = false;
    _setHeld(false);
    _chase();
  }

  @override
  void dispose() {
    widget.pager?.removeListener(_paged);
    _hold?.cancel();
    _ticker.dispose();
    _lift.dispose();
    _swell.dispose();
    super.dispose();
  }

  RRect _pill(Size inner) {
    final w = inner.width / widget.count;
    return thumbPill(
      (motion.x.clamp(0, widget.count - 1) + 0.5) * w,
      inner.height / 2,
      w,
      inner.height,
      _lift.value,
      motion.stretch,
      widget.corner,
    );
  }

  Widget _cells(bool onThumb) => Row(
    children: [
      for (var i = 0; i < widget.count; i++)
        Expanded(
          child: SizedBox(
            height: widget.cellHeight,
            child: Center(child: widget.segment(i, onThumb)),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final on = motion.x.round();
    return LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth;
        return Transform.scale(
          scale: _swell.value,
          child: Listener(
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _release,
            onPointerCancel: _release,
            child: RawGestureDetector(
              gestures: _gestures,
              excludeFromSemantics: true,
              child: Stack(
                children: [
                  Positioned.fill(child: widget.frame),
                  Padding(
                    padding: const EdgeInsets.all(Space.xs),
                    child: ExcludeSemantics(
                      child: Stack(
                        children: [
                          ClipPath(
                            clipper: _PillClip(_pill, outside: true),
                            child: _cells(false),
                          ),
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _ThumbPainter(
                                _pill,
                                widget.thumb,
                                p.separator,
                                widget.ring,
                                _lift.value.clamp(0, 1),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: ClipPath(
                              clipper: _PillClip(_pill),
                              child: _cells(true),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Row(
                      children: [
                        for (var i = 0; i < widget.count; i++)
                          Expanded(
                            child: widget.labels[i].isEmpty
                                ? const SizedBox.expand()
                                : Semantics(
                                    container: true,
                                    role: SemanticsRole.tab,
                                    selected: i == on,
                                    label: widget.labels[i],
                                    onTap: () => _pick(i),
                                    customSemanticsActions: switch (widget
                                        .hold) {
                                      final h? when h.at == i => {
                                        CustomSemanticsAction(label: h.label):
                                            h.onHold,
                                      },
                                      _ => null,
                                    },
                                    child: const SizedBox.expand(),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GrabRecognizer extends HorizontalDragGestureRecognizer {
  _GrabRecognizer(this.grabs, Object owner)
    : super(debugOwner: owner, supportedDevices: null) {
    dragStartBehavior = DragStartBehavior.down;
    gestureSettings = const DeviceGestureSettings(touchSlop: Motion.touchSlop);
  }

  final bool Function(Offset at) grabs;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      grabs(event.localPosition) && super.isPointerAllowed(event);
}

class _HoldRecognizer extends LongPressGestureRecognizer {
  _HoldRecognizer(this.holds, Object owner)
    : super(debugOwner: owner, duration: Motion.longPress);

  final bool Function(Offset at) holds;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      holds(event.localPosition) && super.isPointerAllowed(event);
}

class _PillClip extends CustomClipper<Path> {
  _PillClip(this.pill, {this.outside = false});
  final RRect Function(Size) pill;
  final bool outside;

  @override
  Path getClip(Size size) {
    final inside = Path()..addRRect(pill(size));
    if (!outside) return inside;
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      inside,
    );
  }

  @override
  bool shouldReclip(_PillClip old) => true;
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.pill, this.color, this.edge, this.ring, this.lift);
  final RRect Function(Size) pill;
  final Color color;
  final Color edge;
  final Color? ring;
  final double lift;

  @override
  bool hitTest(Offset position) => false;

  @override
  void paint(Canvas canvas, Size size) {
    final r = pill(size);
    canvas.drawRRect(r, Paint()..color = color);
    if (lift > 0 && color.a == 1) {
      canvas.drawRRect(
        r,
        Paint()
          ..color = edge.withValues(alpha: edge.a * lift)
          ..style = PaintingStyle.stroke
          ..strokeWidth = Sizes.hairline,
      );
    }
    if (ring case final ring?) {
      canvas.drawRRect(
        r,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = Sizes.hairline,
      );
    }
  }

  @override
  bool shouldRepaint(_ThumbPainter old) => true;
}
