part of '../components.dart';

/// Where a [NumberField]'s wheel stops: every [step] from [min] to [max].
/// With nothing entered it rests on [start], the gray number that counts as
/// shown, or with no [start] on a dash that means no number and sits just
/// before [near].
@immutable
class WheelRange {
  const WheelRange(
    this.min,
    this.max, {
    this.step = 1,
    this.start,
    this.near,
    this.digits = 1,
  });

  final num min;
  final num max;
  final num step;
  final num? start;
  final num? near;

  /// The fewest digits a stop shows: 2 makes 5 read 05.
  final int digits;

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
      other.near == near &&
      other.digits == digits;

  @override
  int get hashCode => Object.hash(min, max, step, start, near, digits);
}

/// The numbers under a finger: [at] is where they stand, in stops, and moves
/// with a drag, glides on after a fling and lands on a stop, which [onRest]
/// gets. [onPass] gets each stop on the way. As a [hint] it turns by itself
/// and lands where it began.
class _Turn {
  _Turn(
    TickerProvider vsync, {
    required this.stops,
    required int from,
    required this.glides,
    required this.hint,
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
  final bool hint;
  final ValueChanged<int>? onPass;
  final ValueChanged<int> onRest;
  final ValueNotifier<double> at;
  late final AnimationController _glide;
  int _stop;
  double _way = 0;
  bool turned = false;
  bool over = false;

  void _to(double to) {
    final x = to.clamp(0, stops.length - 1).toDouble();
    final i = x.round();
    final passed = i != _stop;
    if (passed) {
      _stop = i;
      turned = true;
      Haptics.selectionClick();
    }
    at.value = x;
    if (passed) onPass?.call(i);
  }

  void grab() => _glide.stop();

  void drag(double by) {
    if (by != 0) _way = by.sign;
    _to(at.value - by / Sizes.wheelStop);
  }

  /// Glides on at [speed] the way the finger last moved. The speed of a finger
  /// that braked just before it lifted can come out the other way.
  void drop(double speed) {
    final v = speed.sign == _way ? -speed / Sizes.wheelStop : 0.0;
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

  /// Lands on the stop in the middle, now. What is shown eases the rest of
  /// the way there.
  void rest() {
    if (over) return;
    over = true;
    _glide
      ..clearListeners()
      ..value = at.value
      ..addListener(() => at.value = _glide.value)
      ..animateTo(
        _stop.toDouble(),
        duration: glides ? Motion.wheelOut : Duration.zero,
        curve: Curves.easeOut,
      );
    onRest(_stop);
  }

  /// Rolls up one stop and back.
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
  }
}

/// A [NumberField]'s box grown into a wheel where it stands. At [grown] 0 it
/// is the box, to the pixel; at 1 the box's number is large in the same
/// place, with the ones above and below smaller and fading out. Near an edge
/// of the screen that side is shorter.
class _Popout extends StatelessWidget {
  const _Popout({
    required this.turn,
    required this.grown,
    required this.anchor,
    required this.textOf,
    required this.boxed,
    required this.style,
    required this.colorOf,
    required this.edge,
    required this.mark,
    required this.dash,
    required this.width,
    required this.touched,
  });

  final _Turn turn;
  final Animation<double> grown;
  final Rect Function() anchor;
  final String Function(int) textOf;

  /// The number's style in the box, and in the middle of the wheel.
  final TextStyle boxed;
  final TextStyle style;
  final Color Function(int) colorOf;
  final BoxDecoration edge;
  final String? mark;

  /// Whether the box shows the dash for no number, or nothing.
  final bool dash;
  final double width;
  final Widget Function(Widget card) touched;

  static const _second = 1.85;

  static double _scale(double d) => math.max(0.5, 1 - 0.18 * d);

  static double _fade(double d) => (1 - 0.3 * d) * (3 - d).clamp(0.0, 1.0);

  static double _down(double d) =>
      d.sign * (d.abs() <= 1 ? d.abs() : 1 + (d.abs() - 1) * (_second - 1));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([grown, turn.at]),
    builder: _at,
  );

  Widget _at(BuildContext context, Widget? _) {
    final p = RepsilonTheme.of(context);
    final media = MediaQuery.of(context);
    final pad = media.padding + media.viewInsets;
    final g = grown.value;
    final shown = (g * 4).clamp(0.0, 1.0);
    final solid = p.dark ? over(p.fillPressed, p.elevated) : p.elevated;
    final at = turn.at.value;
    final line = textHeight(context, '0', style);
    final pitch = math.max(line * 0.95, Sizes.wheelPitch);
    final box = anchor();
    final mid = box.center;
    final tall = _second * pitch + line * _scale(2) / 2 + Space.sm;
    final open = Rect.fromLTRB(
      math.max(mid.dx - width / 2, pad.left + Space.sm),
      math.max(mid.dy - tall, pad.top + Space.sm),
      math.min(mid.dx + width / 2, media.size.width - pad.right - Space.sm),
      math.min(
        mid.dy + tall,
        media.size.height - media.viewInsets.bottom - Space.sm,
      ),
    ).expandToInclude(box);
    final card = Rect.lerp(box, open, g)!;
    final column = Rect.lerp(
      Rect.fromLTRB(box.left + Space.md, mid.dy, box.right - Space.md, mid.dy),
      Rect.fromCenter(center: mid, width: width, height: 0),
      g,
    )!.shift(-card.topLeft);
    final text = TextStyle.lerp(boxed, style, g)!;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: card,
          child: IgnorePointer(
            ignoring: turn.hint || turn.over,
            child: touched(
              PhysicalShape(
                clipper: ShapeBorderClipper(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                // No shadow until the card is solid: it would show through.
                elevation: Elevation.callout * math.max(0, (g - 0.25) / 0.75),
                color: withAlpha(solid, solid.a * shown),
                shadowColor: Shades.black,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: Opacity(
                        opacity: 1 - shown,
                        child: DecoratedBox(decoration: edge),
                      ),
                    ),
                    if (mark case final m?)
                      Positioned(
                        left: box.left - card.left + Space.md,
                        top: box.top - card.top,
                        height: box.height,
                        child: Opacity(
                          opacity: (1 - 2 * g).clamp(0, 1),
                          child: Center(
                            child: Txt(
                              m,
                              TextStyles.footnote,
                              color: p.fg2,
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ),
                    for (
                      var i = math.max(0, at.ceil() - 3);
                      i <= math.min(turn.stops.length - 1, at.floor() + 3);
                      i++
                    )
                      Positioned(
                        left: column.left,
                        width: column.width,
                        top: column.top + _down(i - at) * pitch - line,
                        height: line * 2,
                        child: Align(
                          alignment: Alignment(1 - g, 0),
                          child: Transform.scale(
                            scale: _scale((i - at).abs()),
                            child: Opacity(
                              opacity: _seen(i, (i - at).abs(), g),
                              child: Txt(
                                textOf(i),
                                text,
                                color: colorOf(i),
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// In the box only the middle number shows, and the ones around it come in
  /// as it grows.
  double _seen(int i, double d, double g) {
    final boxed = turn.stops[i] == null && !dash
        ? 0.0
        : (1 - 2 * d).clamp(0.0, 1.0);
    return boxed + (_fade(d) - boxed) * g;
  }
}
