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

/// The numbers under a finger: [at] is where they stand, in stops, and moves
/// with a drag, glides on after a fling and lands on a stop. [onPass] gets
/// each stop as it reaches the middle; [onRest] runs once it lands.
class _Turn {
  _Turn(
    TickerProvider vsync, {
    required this.stops,
    required int from,
    required this.glides,
    this.onPass,
    required this.onRest,
  }) : at = ValueNotifier(from.toDouble()),
       _stop = from {
    _glide = AnimationController.unbounded(vsync: vsync)
      ..addListener(() => _to(_glide.value));
  }

  static const _drag = 0.05;

  final List<double?> stops;
  final bool glides;
  final ValueChanged<int>? onPass;
  final VoidCallback onRest;
  final ValueNotifier<double> at;
  final finger = ValueNotifier<Offset?>(null);
  late final AnimationController _glide;
  int _stop;
  bool turned = false;
  bool over = false;

  void _to(double to) {
    at.value = to.clamp(0, stops.length - 1).toDouble();
    final i = at.value.round();
    if (i == _stop || onPass == null) return;
    _stop = i;
    turned = true;
    Haptics.selectionClick();
    onPass!(i);
  }

  void grab(Offset finger) {
    _glide.stop();
    this.finger.value = finger;
  }

  void drag(Offset to) {
    final by = to.dy - finger.value!.dy;
    finger.value = to;
    _to(at.value - by / Sizes.wheelStop);
  }

  void drop(double speed) {
    final v = -speed / Sizes.wheelStop;
    final x = at.value;
    final reach = glides ? FrictionSimulation(_drag, x, v).finalX : x;
    final to = reach.round().clamp(0, stops.length - 1).toDouble();
    if (!glides || to == x) return rest();
    final flung = v.abs() > 2 && v.sign == (to - x).sign;
    _glide
        .animateWith(
          flung
              ? FrictionSimulation.through(x, to, v, v.sign)
              : SpringSimulation(Motion.pages, x, to, 0),
        )
        .then((_) => rest());
  }

  /// Lands on the stop in the middle, now.
  void rest() {
    if (over) return;
    over = true;
    _glide.stop();
    at.value = at.value.roundToDouble();
    onRest();
  }

  /// Rolls up one stop and back, passing nothing.
  void show() {
    final from = at.value;
    final by = !glides
        ? 0
        : from < stops.length - 1
        ? 1
        : -1;
    final path = TweenSequence([
      TweenSequenceItem(tween: ConstantTween(0.0), weight: 15),
      TweenSequenceItem(tween: _eased(0, 1), weight: 28),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 12),
      TweenSequenceItem(tween: _eased(1, 0), weight: 28),
      TweenSequenceItem(tween: ConstantTween(0.0), weight: 17),
    ]);
    _glide
      ..clearListeners()
      ..value = 0
      ..addListener(
        () => at.value = from + by * path.transform(_glide.value.clamp(0, 1)),
      )
      ..animateTo(1, duration: Motion.wheelHint).then((_) => rest());
  }

  static Animatable<double> _eased(double a, double b) =>
      Tween(begin: a, end: b).chain(CurveTween(curve: Curves.easeInOut));

  void dispose() {
    _glide.dispose();
    at.dispose();
    finger.dispose();
  }
}

/// The popout over a [NumberField] while its number turns: the middle number
/// large, the ones above and below smaller and fading out.
class _Popout extends StatelessWidget {
  const _Popout({
    required this.turn,
    required this.shown,
    required this.anchor,
    required this.textOf,
    required this.color,
    required this.width,
    required this.touched,
  });

  final _Turn turn;
  final Animation<double> shown;
  final Rect Function() anchor;
  final String Function(int) textOf;
  final Color color;
  final double width;
  final Widget Function(Widget card) touched;

  static final style = TextStyles.title1;

  static double _scale(double d) => math.max(0.45, 1 - 0.32 * d);

  static double _fade(double d) => (1 - 0.45 * d).clamp(0.0, 1.0);

  static double _down(double d) =>
      d.sign * (d.abs() <= 1 ? d.abs() * 0.95 : 0.95 + (d.abs() - 1) * 0.65);

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final media = MediaQuery.of(context);
    final line = textHeight(context, '0', style);
    final fade = CurvedAnimation(parent: shown, curve: const Interval(0, 0.6));
    final card = PhysicalShape(
      clipper: const ShapeBorderClipper(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
        ),
      ),
      elevation: Elevation.callout,
      color: p.dark ? over(p.fillPressed, p.elevated) : p.elevated,
      shadowColor: Shades.black,
      child: SizedBox(
        width: width,
        height: line * 3.6,
        child: ValueListenableBuilder(
          valueListenable: turn.at,
          builder: (context, at, _) => Stack(
            alignment: Alignment.center,
            children: [
              for (
                var i = math.max(0, at.ceil() - 2);
                i <= math.min(turn.stops.length - 1, at.floor() + 2);
                i++
              )
                Transform.translate(
                  offset: Offset(0, _down(i - at) * line),
                  child: Transform.scale(
                    scale: _scale((i - at).abs()),
                    child: Opacity(
                      opacity: _fade((i - at).abs()),
                      child: Txt(textOf(i), style, color: color, maxLines: 1),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return ValueListenableBuilder(
      valueListenable: turn.finger,
      builder: (context, finger, child) => CustomSingleChildLayout(
        delegate: _ByFinger(
          anchor(),
          finger,
          media.padding + media.viewInsets,
          line,
        ),
        child: child,
      ),
      child: FadeTransition(
        opacity: fade,
        child: ScaleTransition(
          scale: Tween(begin: 0.85, end: 1.0).animate(fade),
          child: touched(card),
        ),
      ),
    );
  }
}

/// Keeps the popout clear of the finger: above the field, riding up ahead of
/// a finger that nears its middle number, or beside the finger where the
/// field is too near the top. With no finger it sits over the field.
class _ByFinger extends SingleChildLayoutDelegate {
  _ByFinger(this.anchor, this.finger, this.pad, this.line);

  final Rect anchor;
  final Offset? finger;
  final EdgeInsets pad;
  final double line;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    double keep(double at, double low, double high) =>
        at.clamp(low, math.max(low, high));
    final top = pad.top + Space.sm;
    final above = anchor.top - Space.sm - child.height;
    var x = anchor.center.dx - child.width / 2;
    var y = anchor.center.dy - child.height / 2;
    if (finger case final f?) {
      if (above >= top + Space.x4 * 2) {
        y = math.min(above, f.dy - line / 2 - Space.x4 - child.height / 2);
      } else if (size.width - anchor.right >= anchor.left) {
        x = math.max(anchor.right + Space.sm, f.dx + Space.x4);
      } else {
        x = math.min(anchor.left - Space.sm, f.dx - Space.x4) - child.width;
      }
    }
    return Offset(
      keep(
        x,
        pad.left + Space.sm,
        size.width - child.width - pad.right - Space.sm,
      ),
      keep(y, top, size.height - child.height - pad.bottom - Space.sm),
    );
  }

  @override
  bool shouldRelayout(_ByFinger old) =>
      old.anchor != anchor ||
      old.finger != finger ||
      old.pad != pad ||
      old.line != line;
}
