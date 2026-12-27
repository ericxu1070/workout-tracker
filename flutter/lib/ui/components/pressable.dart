part of '../components.dart';

/// What a [Pressable] is to a screen reader.
enum PressRole { button, toggle, tab, menuItem, plain }

/// The one press surface (DESIGN rule 6, no ripple): gives to [scale] within
/// 80 ms and steps its fill, eases back over 200 ms, shows a 2 dp accent ring
/// on keyboard focus, and fades to 40% when disabled. Its hit and
/// screen-reader area is at least [hit] square, centered on what it paints.
/// [writes] drops a second tap within [Motion.once], for controls that write
/// to the log; [repeat] fires again every [Motion.repeatEvery] once held,
/// and every [Motion.repeatFast] after [Motion.repeatFaster] repeats.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.shape = Radii.control,
    this.fill = Shades.clear,
    this.pressedFill,
    this.border,
    this.borderWidth = Sizes.focusRing,
    this.enabled = true,
    this.onLongPress,
    this.label,
    this.repeat = false,
    this.writes = false,
    this.role = PressRole.button,
    this.toggled,
    this.selected,
    this.scale = Motion.pressScale,
    this.hit = Sizes.tapTarget,
    this.actions,
  });

  final VoidCallback onTap;
  final Widget child;
  final OutlinedBorder shape;
  final Color fill;
  final Color? pressedFill;
  final Color? border;
  final double borderWidth;
  final bool enabled;
  final VoidCallback? onLongPress;
  final String? label;
  final bool repeat;
  final bool writes;
  final PressRole role;
  final bool? toggled;
  final bool? selected;
  final double scale;
  final double hit;

  /// More actions a screen reader offers, by their spoken names.
  final Map<CustomSemanticsAction, VoidCallback>? actions;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(vsync: this, value: 0)
    ..addStatusListener((_) => _easeOut());
  bool _down = false;
  bool _lifted = false;
  bool _focused = false;
  Timer? _repeat;
  final _since = Stopwatch();

  void _setDown(bool down) {
    if (_down == down || !mounted) return;
    setState(() => _down = down);
    final d = Motion.of(context, down ? Motion.pressIn : Motion.pressOut);
    _press.animateTo(down ? 1 : 0, duration: d, curve: Motion.standard);
  }

  void _tap() {
    if (!widget.enabled) return;
    if (widget.writes) {
      if (_since.isRunning && _since.elapsed < Motion.once) return;
      _since
        ..reset()
        ..start();
    }
    widget.onTap();
  }

  void _tapDown(Object _) {
    _lifted = false;
    _setDown(true);
  }

  /// A quick tap on a page that scrolls comes down and up at once, so its
  /// press goes all the way in before it eases out.
  void _tapUp(Object _) {
    _lifted = true;
    _easeOut();
  }

  void _easeOut() {
    if (_lifted && _press.value == 1) _setDown(false);
  }

  void _tapCancel() {
    if (!_lifted && !(_repeat?.isActive ?? false)) _setDown(false);
  }

  void _longStart(Object _) {
    if (widget.repeat) {
      _tap();
      _hold(1);
    } else {
      widget.onLongPress?.call();
    }
  }

  void _hold(int n) => _repeat = Timer(
    n < Motion.repeatFaster ? Motion.repeatEvery : Motion.repeatFast,
    () {
      _tap();
      _hold(n + 1);
    },
  );

  void _longEnd(Object _) {
    _repeat?.cancel();
    _setDown(false);
  }

  @override
  void didUpdateWidget(Pressable old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && old.enabled) {
      _repeat?.cancel();
      _down = false;
      _press.value = 0;
    }
  }

  @override
  void dispose() {
    _repeat?.cancel();
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fill = _down
        ? over(widget.pressedFill ?? p.fillPressed, widget.fill)
        : widget.fill;
    final ring = _focused ? p.accent : widget.border;
    final shape = ring == null
        ? widget.shape
        : widget.shape.copyWith(
            side: BorderSide(
              color: ring,
              width: _focused ? Sizes.focusRing : widget.borderWidth,
            ),
          );
    final long = widget.repeat || widget.onLongPress != null;
    final painted = AnimatedBuilder(
      animation: _press,
      builder: (context, child) => Transform.scale(
        scale: 1 - (1 - widget.scale) * _press.value,
        child: child,
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: fill, shape: shape),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: widget.shape),
          child: widget.child,
        ),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        button: widget.role == PressRole.button,
        role: switch (widget.role) {
          PressRole.tab => SemanticsRole.tab,
          PressRole.menuItem => SemanticsRole.menuItem,
          _ => null,
        },
        toggled: widget.toggled,
        selected: widget.selected,
        enabled: widget.enabled,
        label: widget.label,
        onTap: widget.enabled ? _tap : null,
        customSemanticsActions: widget.enabled ? widget.actions : null,
        child: FocusableActionDetector(
          enabled: widget.enabled,
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _tap();
                return null;
              },
            ),
          },
          child: Opacity(
            opacity: widget.enabled ? 1 : Motion.disabledOpacity,
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              gestures: {
                if (widget.enabled)
                  TapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        TapGestureRecognizer
                      >(TapGestureRecognizer.new, (r) {
                        r
                          ..onTapDown = _tapDown
                          ..onTapUp = _tapUp
                          ..onTapCancel = _tapCancel
                          ..onTap = _tap;
                      }),
                if (widget.enabled && long)
                  LongPressGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        LongPressGestureRecognizer
                      >(
                        () => LongPressGestureRecognizer(
                          duration: Motion.longPress,
                        ),
                        (r) {
                          r
                            ..onLongPressDown = _tapDown
                            ..onLongPressStart = _longStart
                            ..onLongPressEnd = _longEnd
                            ..onLongPressCancel = _tapCancel;
                        },
                      ),
              },
              child: _MinHit(widget.hit, child: painted),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays [child] out as its parent asks, then grows itself to at least
/// [hit] square with [child] centered, so a small control keeps its look and
/// still takes a whole finger.
class _MinHit extends SingleChildRenderObjectWidget {
  const _MinHit(this.hit, {required super.child});
  final double hit;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMinHit(hit);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderMinHit).hit = hit;
}

class _RenderMinHit extends RenderShiftedBox {
  _RenderMinHit(this._hit) : super(null);
  double _hit;
  set hit(double v) {
    if (v == _hit) return;
    _hit = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child!..layout(constraints, parentUsesSize: true);
    size = constraints.constrain(
      Size(math.max(c.size.width, _hit), math.max(c.size.height, _hit)),
    );
    (c.parentData! as BoxParentData).offset = Alignment.center.alongOffset(
      size - c.size as Offset,
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(child!.getMinIntrinsicWidth(height), _hit);
  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(child!.getMaxIntrinsicWidth(height), _hit);
  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(child!.getMinIntrinsicHeight(width), _hit);
  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(child!.getMaxIntrinsicHeight(width), _hit);
}
