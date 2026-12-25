part of '../components.dart';

/// Where a [NumberField]'s wheel stops: every [step] from [min] to [max].
/// With nothing entered it rests on [start], the gray number that counts as
/// shown, or with no [start] on a dash that means no number and sits just
/// before [near].
@immutable
class WheelRange {
  const WheelRange(this.min, this.max, {this.step = 1, this.start, this.near});

  final num min;
  final num max;
  final num step;
  final num? start;
  final num? near;

  /// The stops, a null for the dash, with [own] as a stop of its own when it
  /// falls between two of them.
  List<double?> stops(double? own) {
    final all = <double>{
      for (var i = 0; min + i * step <= max; i++)
        double.parse((min + i * step).toStringAsFixed(2)),
      ?start?.toDouble(),
      ?own,
    }.toList()..sort();
    if (start != null) return all;
    final at = near == null ? 0 : all.indexWhere((v) => v >= near!);
    return [...all]..insert(at < 0 ? all.length : at, null);
  }

  @override
  bool operator ==(Object other) =>
      other is WheelRange &&
      other.min == min &&
      other.max == max &&
      other.step == step &&
      other.start == start &&
      other.near == near;

  @override
  int get hashCode => Object.hash(min, max, step, start, near);
}

/// With animations off a fling does not glide on: the wheel rests on the stop
/// it was let go at.
class _NoGlide extends FixedExtentScrollPhysics {
  const _NoGlide({super.parent});

  @override
  _NoGlide applyTo(ScrollPhysics? ancestor) =>
      _NoGlide(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics p, double velocity) =>
      super.createBallisticSimulation(p, 0);
}

/// The height of one stop on a wheel in [style].
double wheelExtent(BuildContext context, TextStyle style) =>
    textHeight(context, '0', style) + Space.sm;

/// Numbers that turn under a finger and snap, [rows] of them in sight, the
/// one at [index] in the middle and the rest faded. Each number passing the
/// middle ticks and calls [onIndex]; coming to rest calls [onSettle] once
/// when that changed the number. A tap on a number beside the middle turns
/// to it, and one on the middle calls [onTap].
class _Wheel extends StatefulWidget {
  const _Wheel({
    super.key,
    required this.count,
    required this.index,
    required this.textOf,
    required this.onIndex,
    required this.onSettle,
    required this.onTap,
    required this.style,
    required this.color,
    required this.extent,
    this.rows = 3,
    this.alignment = AlignmentDirectional.centerEnd,
  });

  final int count;
  final int index;
  final String Function(int) textOf;
  final ValueChanged<int> onIndex;
  final VoidCallback onSettle;
  final VoidCallback onTap;
  final TextStyle style;
  final Color color;
  final double extent;
  final int rows;
  final AlignmentGeometry alignment;

  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  late final _scroll = FixedExtentScrollController(initialItem: widget.index);
  late int _at = widget.index;
  bool _jumping = false;
  bool _turned = false;
  bool _tapCounts = false;

  bool get _resting => (_scroll.offset - _at * widget.extent).abs() < 0.5;

  @override
  void didUpdateWidget(_Wheel old) {
    super.didUpdateWidget(old);
    if (widget.index != _at) _jump(widget.index);
  }

  void _jump(int to) {
    _at = to;
    _jumping = true;
    _scroll.jumpToItem(to);
    _jumping = false;
  }

  /// Stops on the number in the middle and settles it.
  void rest() {
    if (_scroll.hasClients && !_resting) _jump(_at);
    _settle();
  }

  void _settle() {
    if (!_turned) return;
    _turned = false;
    widget.onSettle();
  }

  void _passed(int i) {
    if (_jumping || i == _at) return;
    _at = i;
    _turned = true;
    Haptics.selectionClick();
    widget.onIndex(i);
  }

  bool _scrolled(ScrollNotification n) {
    if (n is ScrollEndNotification && !_jumping && _resting) _settle();
    return true;
  }

  void _tap(TapUpDetails d) {
    if (!_tapCounts) return;
    final middle = widget.rows * widget.extent / 2;
    final by = ((d.localPosition.dy - middle) / widget.extent).round();
    if (by == 0) return widget.onTap();
    final to = (_at + by).clamp(0, widget.count - 1);
    if (Motion.on(context)) {
      _scroll.animateToItem(
        to,
        duration: Motion.pagesSettle,
        curve: Curves.easeOut,
      );
    } else {
      _scroll.jumpToItem(to);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.rows * widget.extent,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _tapCounts = _resting,
      onTapUp: _tap,
      child: NotificationListener<ScrollNotification>(
        onNotification: _scrolled,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            gestureSettings: const DeviceGestureSettings(
              touchSlop: Sizes.wheelSlop,
            ),
          ),
          child: ListWheelScrollView.useDelegate(
            controller: _scroll,
            physics: Motion.on(context)
                ? const FixedExtentScrollPhysics()
                : const _NoGlide(),
            itemExtent: widget.extent,
            diameterRatio: 8,
            overAndUnderCenterOpacity: Motion.disabledOpacity,
            onSelectedItemChanged: _passed,
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: widget.count,
              builder: (context, i) => Align(
                alignment: widget.alignment,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Txt(
                    widget.textOf(i),
                    widget.style,
                    color: widget.color,
                    maxLines: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A closed [NumberField]'s wheel over it, five numbers tall or three where
/// the screen is short, with a button that types the number instead. A tap
/// outside it or Back closes it.
class _WheelCard extends StatelessWidget {
  const _WheelCard({
    required this.anchor,
    required this.label,
    required this.wheel,
    required this.onType,
    required this.onClose,
  });

  final Rect anchor;
  final String label;
  final Widget Function(int rows) wheel;
  final VoidCallback onType;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final media = MediaQuery.of(context);
    final room =
        media.size.height -
        media.padding.vertical -
        media.viewInsets.bottom -
        Space.lg * 2;
    final tall =
        room >=
        wheelExtent(context, TextStyles.tabularOf(TextStyles.title2)) * 5;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onClose();
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: onClose,
              ),
            ),
            CustomSingleChildLayout(
              delegate: _OverPlace(anchor, media.padding + media.viewInsets),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Motion.of(context, Motion.fadeIn),
                builder: (context, t, child) =>
                    Opacity(opacity: t, child: child),
                child: Semantics(
                  label: label,
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  onDismiss: onClose,
                  child: PhysicalShape(
                    clipper: const ShapeBorderClipper(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(
                          Radius.circular(Radii.lg),
                        ),
                      ),
                    ),
                    elevation: Elevation.callout,
                    color: p.elevated,
                    shadowColor: Shades.black,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: Space.sm,
                        children: [
                          const SizedBox(width: Sizes.tapTarget),
                          wheel(tall ? 5 : 3),
                          IconButton(
                            Glyph.keyboard,
                            'Type $label',
                            onType,
                            tint: p.fg2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centers a card over [anchor], kept [Space.lg] inside the screen.
class _OverPlace extends SingleChildLayoutDelegate {
  _OverPlace(this.anchor, this.pad);

  final Rect anchor;
  final EdgeInsets pad;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    double keep(double at, double low, double high) =>
        at.clamp(low, math.max(low, high));
    return Offset(
      keep(
        anchor.center.dx - child.width / 2,
        pad.left + Space.lg,
        size.width - child.width - pad.right - Space.lg,
      ),
      keep(
        anchor.center.dy - child.height / 2,
        pad.top + Space.lg,
        size.height - child.height - pad.bottom - Space.lg,
      ),
    );
  }

  @override
  bool shouldRelayout(_OverPlace old) => old.anchor != anchor || old.pad != pad;
}
