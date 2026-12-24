part of '../components.dart';

/// A row that slides left to show a red trash action on its trailing edge.
/// Tapping the action, or dragging past half the row and letting go, calls
/// [onDelete], which asks first. While [confirming] the row stays open; when
/// the question goes away it springs closed. A rightward drag on a closed
/// row is left to the pages around it, which hold still while it is open.
class SwipeToDelete extends StatefulWidget {
  const SwipeToDelete({
    super.key,
    required this.label,
    required this.confirming,
    required this.onDelete,
    required this.child,
    this.radius = 0,
  });

  final String label;
  final bool confirming;
  final VoidCallback onDelete;
  final Widget child;
  final double radius;

  static const action = 76.0;
  static const full = 0.5;
  static final spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
  );

  @override
  State<SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<SwipeToDelete>
    with SingleTickerProviderStateMixin {
  late final _x = AnimationController.unbounded(vsync: this, value: 0);
  double _width = 0;
  double _raw = 0;
  bool _past = false;
  bool _asked = false;
  ValueNotifier<int>? _holds;
  bool _holding = false;

  bool get _open => _x.value < 0;

  @override
  void initState() {
    super.initState();
    _x.addListener(_hold);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final holds = PageHolds.of(context);
    if (holds != _holds) {
      _release();
      _holds = holds;
      _hold();
    }
  }

  @override
  void didUpdateWidget(SwipeToDelete old) {
    super.didUpdateWidget(old);
    if (widget.confirming) {
      _asked = true;
    } else if (_asked) {
      _asked = false;
      _settle(0, 0);
    }
    _hold();
  }

  void _hold() {
    final on = _open || widget.confirming;
    if (on == _holding || _holds == null) return;
    _holding = on;
    final holds = _holds!;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => holds.value += on ? 1 : -1,
    );
  }

  void _release() {
    if (!_holding || _holds == null) return;
    _holding = false;
    final holds = _holds!;
    WidgetsBinding.instance.addPostFrameCallback((_) => holds.value -= 1);
  }

  @override
  void dispose() {
    _release();
    _x.dispose();
    super.dispose();
  }

  void _settle(double to, double velocity) {
    if (!Motion.on(context)) {
      _x.value = to;
      return;
    }
    _x
        .animateWith(
          SpringSimulation(SwipeToDelete.spring, _x.value, to, velocity),
        )
        .then((_) => _x.value = to);
  }

  void _ask() {
    Haptics.mediumImpact();
    widget.onDelete();
  }

  void _start(DragStartDetails _) {
    _x.stop();
    _raw = _x.value;
    _past = -_raw > _width * SwipeToDelete.full;
  }

  void _update(DragUpdateDetails d) {
    _raw = math.max(_raw + d.delta.dx, -_width);
    _x.value = _raw > 0 ? _raw / 3 : _raw;
    final now = -_raw > _width * SwipeToDelete.full;
    if (now != _past) {
      _past = now;
      Haptics.selectionClick();
    }
  }

  void _end(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond.dx;
    final projected = _x.value + v * 0.499;
    if (-_x.value > _width * SwipeToDelete.full) {
      _settle(-_width, v);
      _ask();
    } else if (-projected > SwipeToDelete.action / 2) {
      _settle(-SwipeToDelete.action, v);
    } else {
      _settle(0, v);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: widget.label): widget.onDelete,
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: LayoutBuilder(
          builder: (context, box) {
            _width = box.maxWidth;
            return RawGestureDetector(
              gestures: {
                _LeftDrag: GestureRecognizerFactoryWithHandlers<_LeftDrag>(
                  () => _LeftDrag(() => _open),
                  (r) => r
                    ..gestureSettings = MediaQuery.maybeGestureSettingsOf(
                      context,
                    )
                    ..onStart = _start
                    ..onUpdate = _update
                    ..onEnd = _end,
                ),
              },
              child: AnimatedBuilder(
                animation: _x,
                child: widget.child,
                builder: (context, child) {
                  final shown = -_x.value;
                  return Stack(
                    children: [
                      if (shown > 0)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) {
                              if (d.localPosition.dx >= _width - shown) _ask();
                            },
                            child: CustomPaint(
                              painter: _Reveal(p.red, shown),
                              child: Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: Transform.translate(
                                  offset: Offset(
                                    (Sizes.buttonGlyph -
                                            math.min(
                                              shown,
                                              SwipeToDelete.action,
                                            )) /
                                        2,
                                    0,
                                  ),
                                  child: GlyphIcon(
                                    Glyph.trash,
                                    color: p.onRed,
                                    size: Sizes.buttonGlyph,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(_x.value, 0),
                        child: Stack(
                          children: [
                            child!,
                            if (shown > 0 && !widget.confirming)
                              Positioned.fill(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _settle(0, 0),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Reveal extends CustomPainter {
  _Reveal(this.color, this.shown);

  final Color color;
  final double shown;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Rect.fromLTWH(size.width - shown, 0, shown, size.height),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_Reveal old) => old.color != color || old.shown != shown;
}
