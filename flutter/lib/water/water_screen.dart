import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/events.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/haptics.dart';
import '../ui/theme.dart';
import 'vessel.dart';

/// Writes [events] to the log; an empty result means the write was dropped.
typedef Apply = Future<List<Entry>> Function(List<Event> events, {Stamp? at});

/// The water tracker for [day]: the cup size slider, the cup to tap or pour,
/// the day's ring and its log, and Log CUP ml at the bottom.
class WaterScreen extends StatefulWidget {
  const WaterScreen({
    super.key,
    required this.state,
    required this.day,
    required this.today,
    required this.now,
    required this.apply,
    this.goalMl = WaterLog.defaultGoalMl,
    this.cupMl = WaterLog.defaultCupMl,
    this.cupUsual = false,
    this.onBack,
    this.onCupSize,
    this.pace = true,
    this.wakeSec = WaterLog.defaultWakeSec,
    this.activeHours = WaterLog.activeHours,
  });

  final AppState state;
  final Day day;
  final Day today;
  final Stamp Function() now;
  final Apply apply;
  final int goalMl;
  final int cupMl;

  /// Whether [cupMl] is the amount the user logs most, not one set by hand.
  final bool cupUsual;
  final VoidCallback? onBack;
  final ValueChanged<int>? onCupSize;

  /// Whether the water reminder is on, which shows today's pace.
  final bool pace;

  /// When the pace starts on [day], seconds after midnight, and its hours.
  final int wakeSec;
  final int activeHours;

  @override
  State<WaterScreen> createState() => _WaterScreenState();
}

class _WaterScreenState extends State<WaterScreen>
    with SingleTickerProviderStateMixin {
  late int _cup = widget.cupMl;
  int? _pouring;
  var _sizing = false;
  final _cupKey = GlobalKey<WaterCupState>();
  final _ringKey = GlobalKey();
  final _pourKey = GlobalKey();
  late final _pour = Pour(this, _target);

  int get _total => WaterLog.entriesForDay(
    widget.state,
    widget.day,
  ).fold(0, (sum, w) => sum + w.ml);

  double get _target =>
      widget.goalMl > 0 ? (_total / widget.goalMl).clamp(0.0, 1.0) : 0.0;

  Offset? _anchor(GlobalKey key, Offset Function(Size) at) {
    final box = key.currentContext?.findRenderObject();
    final over = _pourKey.currentContext?.findRenderObject();
    if (box is! RenderBox || over is! RenderBox || !box.attached) return null;
    return over.globalToLocal(box.localToGlobal(at(box.size)));
  }

  /// Aims the drops at where the cup and the ring under it stand once the cup
  /// has settled.
  void _aim() {
    final cup = _cupKey.currentState;
    if (cup == null) return;
    _pour
      ..from = _anchor(_cupKey, (_) => cup.base)
      ..to = _anchor(_ringKey, (s) => s.center(Offset(0, cup.growth)));
  }

  /// Logs [ml]: the cup fills to it unless a pour already [filled] it, then
  /// empties as the drops fall into the ring.
  void _log(int ml, [bool filled = false]) {
    final n = widget.now();
    final at = Stamp(widget.day, n.secondOfDay, n.offset);
    if (Motion.on(context)) {
      _aim();
      _pour.burst(lead: filled ? Duration.zero : Motion.cupFill);
    }
    _cupKey.currentState?.pourOut(filled: filled);
    widget.apply(WaterLog.logWater(widget.state, ml, at));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _aim());
  }

  @override
  void didUpdateWidget(WaterScreen old) {
    super.didUpdateWidget(old);
    _pour.aim(_target, animate: Motion.on(context));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _aim();
    });
  }

  @override
  void dispose() {
    _pour.dispose();
    super.dispose();
  }

  void _hold(bool sizing) {
    if (mounted) setState(() => _sizing = sizing);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final entries = WaterLog.entriesForDay(widget.state, widget.day);
    final total = entries.fold(0, (sum, w) => sum + w.ml);
    final pour = Motion.on(context) ? _pour : null;
    final deficit = !widget.pace || widget.day != widget.today
        ? null
        : WaterLog.intakeDeficitMl(
            total,
            widget.now().secondOfDay,
            goalMl: widget.goalMl,
            wakeSec: widget.wakeSec,
            activeHours: widget.activeHours,
          );
    return PageFrame(
      bottom: BottomBar(
        children: [
          PillButton(
            'Log ${WaterLog.formatVolume(_cup)}',
            () {
              Haptics.vibrate();
              _log(_cup);
            },
            primary: true,
            writes: true,
          ),
        ],
      ),
      children: [
        if (widget.onBack case final back?)
          NavRow(onBack: back)
        else
          const SizedBox(height: Sizes.row),
        PageTitle('Water'),
        const SizedBox(height: Space.lg),
        Listener(
          onPointerDown: (_) => _hold(true),
          onPointerUp: (_) => _hold(false),
          onPointerCancel: (_) => _hold(false),
          child: CupSizeSlider(
            _cup,
            (ml) {
              setState(() => _cup = ml);
              widget.onCupSize?.call(ml);
            },
            pouring: _pouring,
            usual: widget.cupUsual && _cup == widget.cupMl,
          ),
        ),
        const SizedBox(height: Space.xxl),
        Stack(
          key: _pourKey,
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: WaterCup(
                    key: _cupKey,
                    cupMl: _cup,
                    sizing: _sizing,
                    onLog: _log,
                    onPouring: (ml) => setState(() => _pouring = ml),
                  ),
                ),
                const SizedBox(height: Space.lg),
                WaterRing(
                  totalMl: total,
                  goalMl: widget.goalMl,
                  deficitMl: deficit,
                  dayLabel: Fmt.day(widget.day, widget.today),
                  pour: pour,
                  ringKey: _ringKey,
                ),
              ],
            ),
            if (pour != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: PourPainter(pour, p.accent)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (entries.isNotEmpty) ...[
          GroupHeader('Log (${entries.length})'),
          Group(
            children: [
              for (final (i, e) in entries.reversed.indexed)
                GroupRow(
                  first: i == 0,
                  children: [
                    Expanded(
                      child: Txt(switch (Stamp.tryParse(e.at)) {
                        final t? => Fmt.time(t),
                        null => e.at,
                      }, TextStyles.tabularOf(TextStyles.body)),
                    ),
                    Txt(
                      WaterLog.formatVolume(e.ml),
                      TextStyles.tabularOf(TextStyles.body),
                    ),
                  ],
                ),
              GroupRow(
                first: false,
                onTap: () => widget.apply(WaterLog.clearWater(entries.last.id)),
                children: [
                  Txt(
                    'Undo ${entries.last.ml} ml',
                    TextStyles.body,
                    color: p.accent,
                  ),
                ],
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The vessel's name and size over the 100 to 1,000 ml slider in 50 ml
/// stops, the size as "Usually N ml" while it is the one the user logs
/// most; "+ N ml" while a pour is under way.
class CupSizeSlider extends StatelessWidget {
  const CupSizeSlider(
    this.ml,
    this.onChanged, {
    super.key,
    this.pouring,
    this.usual = false,
  });

  final int ml;
  final ValueChanged<int> onChanged;
  final int? pouring;
  final bool usual;

  static const _min = WaterLog.cupMinMl;
  static const _max = WaterLog.cupMaxMl;
  static const _step = WaterLog.cupStepMl;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final tabular = TextStyles.tabularOf(TextStyles.body);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (pouring case final n?)
              Txt(
                '+ ${WaterLog.formatVolume(n)}',
                TextStyles.tabularOf(TextStyles.headline),
                color: p.accent,
              )
            else ...[
              Flexible(child: Txt(vesselName(ml), TextStyles.headline)),
              if (usual)
                Tag('Usually ${WaterLog.formatVolume(ml)}')
              else
                Txt(WaterLog.formatVolume(ml), tabular, color: p.accent),
            ],
          ],
        ),
        const SizedBox(height: Space.xs),
        StepSlider(
          (ml - _min) ~/ _step,
          (_max - _min) ~/ _step,
          (stop) => onChanged(_min + stop * _step),
          description: 'Cup size slider',
          say: (stop) => WaterLog.formatVolume(_min + stop * _step),
        ),
      ],
    );
  }
}

/// The cup's drawing square.
const cupSide = 240.0;
const _cupPad = 2.0;

/// The highest and the lowest y of [points].
(double, double) _span(List<Corner> points) => (
  points.map((e) => e.y).reduce(math.min),
  points.map((e) => e.y).reduce(math.max),
);

double _cupHeight(List<Corner> points) {
  final (top, bottom) = _span(points);
  return cupSide * (bottom - top) + _cupPad * 2;
}

/// The cup: a tap logs a full cup; a drag up fills it to the finger with a
/// moving wave, a tick each 50 ml, and letting go at 10% or more logs that
/// share, while less drains back over 320 ms. At rest it stands empty, in the
/// shape of the vessel [cupMl] is named after; only while [sizing] does it
/// blend two.
class WaterCup extends StatefulWidget {
  const WaterCup({
    super.key,
    required this.cupMl,
    required this.onLog,
    this.sizing = false,
    this.onPouring,
  });

  final int cupMl;

  /// Whether a finger is on the size slider.
  final bool sizing;

  /// Logs the ml given, and whether the finger already filled the cup.
  final void Function(int ml, bool filled) onLog;
  final ValueChanged<int?>? onPouring;

  @override
  State<WaterCup> createState() => WaterCupState();
}

class WaterCupState extends State<WaterCup> with TickerProviderStateMixin {
  late final _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  /// The size whose outline is drawn, in ml. It never changes what is logged.
  late final _shape = AnimationController.unbounded(
    vsync: this,
    value: vesselSize(widget.cupMl).toDouble(),
  )..addListener(() => setState(() {}));
  late final _moving = Listenable.merge([_settle, _wave]);
  final _since = Stopwatch();
  var _dragging = false;
  var _fill = 0.0;
  var _tick = 0;

  /// The fill drawn now: the finger's while pouring, else the settle's.
  double get shown => _dragging ? _fill : _settle.value;

  /// The wave's phase, 0 while the water is still.
  double get phase => _wave.value * 2 * math.pi;

  List<Corner> get _rest => interpolatePoints(vesselSize(widget.cupMl));

  /// How much taller the cup is at rest than it is drawn now.
  double get growth =>
      _cupHeight(_rest) - _cupHeight(interpolatePoints(_shape.value));

  /// The middle of the cup's base at rest.
  Offset get base =>
      Offset(cupSide * (_rest[5].x + _rest[6].x) / 2, _cupHeight(_rest));

  /// Fills the cup from where it stands over [Motion.cupFill] unless it is
  /// [filled], then empties it over [Motion.drain]; with Remove animations
  /// it stays empty.
  void pourOut({bool filled = false}) {
    if (!Motion.on(context)) {
      _settle.value = 0;
      return;
    }
    _settle.animateWith(
      _FillDrain(_settle.value, filled ? Duration.zero : Motion.cupFill),
    );
  }

  @override
  void initState() {
    super.initState();
    _settle.addStatusListener((_) => _syncWave());
  }

  @override
  void didUpdateWidget(WaterCup oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sized = widget.cupMl != oldWidget.cupMl;
    if (!sized && widget.sizing == oldWidget.sizing) return;
    final rest = vesselSize(widget.cupMl).toDouble();
    if (!Motion.on(context)) {
      _shape.value = rest;
    } else if (!widget.sizing) {
      _reshape(rest);
    } else if (sized) {
      _reshape(widget.cupMl.toDouble());
    }
  }

  void _reshape(double to) {
    if (!_shape.isAnimating && _shape.value == to) return;
    _shape.animateWith(
      SpringSimulation(
        Motion.highlight,
        _shape.value,
        to,
        _shape.velocity,
        snapToEnd: true,
      ),
    );
  }

  @override
  void dispose() {
    _shape.dispose();
    _settle.dispose();
    _wave.dispose();
    super.dispose();
  }

  void _syncWave() {
    final moving = _dragging || _settle.isAnimating;
    if (moving && Motion.on(context)) {
      if (!_wave.isAnimating) _wave.repeat();
    } else {
      _wave
        ..stop()
        ..value = 0;
    }
  }

  void _tap() {
    if (_since.isRunning && _since.elapsed < Motion.once) return;
    _since
      ..reset()
      ..start();
    Haptics.vibrate();
    widget.onLog(widget.cupMl, false);
  }

  void _update(double y, double height) {
    final range = math.max(height - _cupPad * 2, 1.0);
    final frac = ((height - _cupPad - y) / range).clamp(0.0, 1.0);
    final ml = (frac * widget.cupMl).round();
    setState(() => _fill = frac);
    widget.onPouring?.call(frac > 0.05 ? ml : null);
    if (ml ~/ 50 != _tick) {
      _tick = ml ~/ 50;
      Haptics.selectionClick();
    }
  }

  void _start(double y, double height) {
    _settle.stop();
    _settle.value = 0;
    _dragging = true;
    _syncWave();
    _update(y, height);
  }

  void _end() {
    final from = _fill;
    final ml = loggedPour(from, widget.cupMl);
    setState(() {
      _dragging = false;
      _fill = 0;
      _tick = 0;
    });
    widget.onPouring?.call(null);
    _settle.value = Motion.on(context) ? from : 0;
    if (ml != null) {
      Haptics.vibrate();
      widget.onLog(ml, true);
    } else if (Motion.on(context)) {
      _settle.animateTo(
        0,
        duration: _settle.duration,
        curve: Motion.easeOutQuart,
      );
    }
    _syncWave();
  }

  @override
  Widget build(BuildContext context) {
    final points = interpolatePoints(_shape.value);
    final height = _cupHeight(points);
    final p = RepsilonTheme.of(context);
    return Semantics(
      container: true,
      label: 'Log one cup',
      button: true,
      onTap: _tap,
      customSemanticsActions: {
        CustomSemanticsAction(label: 'Log ${widget.cupMl} ml'): _tap,
      },
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          gestureSettings: const DeviceGestureSettings(
            touchSlop: Motion.touchSlop,
          ),
        ),
        child: GestureDetector(
          excludeFromSemantics: true,
          onTap: _tap,
          onVerticalDragStart: (d) => _start(d.localPosition.dy, height),
          onVerticalDragUpdate: (d) => _update(d.localPosition.dy, height),
          onVerticalDragEnd: (_) => _end(),
          onVerticalDragCancel: () {
            if (_dragging) _end();
          },
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(cupSide, height),
              painter: CupPainter(
                points: points,
                handle: handleAt(_shape.value),
                fill: () => shown,
                phase: () => phase,
                repaint: _moving,
                offset: _cupPad - cupSide * _span(points).$1,
                colors: (
                  empty: p.fill,
                  water: p.accent,
                  outline: _dragging ? p.accent : p.fg2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

int? loggedPour(double fill, int cupMl) =>
    fill >= 0.10 ? (fill * cupMl).round() : null;

/// The cup's level rising from [from] to full over [fill], then falling to
/// empty over [Motion.drain], both on [Motion.easeOutQuart].
final class _FillDrain extends Simulation {
  _FillDrain(this.from, Duration fill)
    : _fill = fill.inMicroseconds / Duration.microsecondsPerSecond;

  final double from;
  final double _fill;
  static final _drain =
      Motion.drain.inMicroseconds / Duration.microsecondsPerSecond;

  double get _top => _fill > 0 ? 1 : from;

  @override
  double x(double time) => time < _fill
      ? from + (1 - from) * Motion.easeOutQuart.transform(time / _fill)
      : _top *
            (1 -
                Motion.easeOutQuart.transform(
                  math.min((time - _fill) / _drain, 1),
                ));

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => time >= _fill + _drain;
}

/// [corners] in a [cupSide] square, joined by straight lines and rounded by
/// circle arcs that take at most half of an edge.
Path roundedPath(List<Corner> corners) {
  final path = Path();
  final at = [for (final c in corners) Offset(c.x, c.y) * cupSide];
  for (final (i, here) in at.indexed) {
    final back = at[(i + at.length - 1) % at.length] - here;
    final on = at[(i + 1) % at.length] - here;
    final cut = math.min(
      corners[i].cut * cupSide,
      math.min(back.distance, on.distance) / 2,
    );
    final (u, v) = (back / back.distance, on / on.distance);
    final (from, to) = (here + u * cut, here + v * cut);
    i == 0 ? path.moveTo(from.dx, from.dy) : path.lineTo(from.dx, from.dy);
    // A conic is a circle's arc at the sine of half the corner's angle.
    final weight = math.sqrt(math.max(0, (1 - u.dx * v.dx - u.dy * v.dy) / 2));
    path.conicTo(here.dx, here.dy, to.dx, to.dy, weight);
  }
  return path..close();
}

/// Draws the vessel [points] in a [cupSide] square moved down by [offset],
/// filled to [fill] with a wave at [phase], both read as it paints and
/// painted again on each [repaint]. The [handle] is solid and holds no water.
class CupPainter extends CustomPainter {
  CupPainter({
    required this.points,
    required this.handle,
    required this.fill,
    required this.phase,
    required Listenable repaint,
    required this.offset,
    required this.colors,
  }) : super(repaint: repaint);

  final List<Corner> points;
  final List<List<Corner>> handle;
  final ValueGetter<double> fill;
  final ValueGetter<double> phase;
  final double offset;
  final ({Color empty, Color water, Color outline}) colors;

  @override
  void paint(Canvas canvas, Size size) {
    final (fill, phase) = (this.fill(), this.phase());
    canvas.translate(0, offset);
    const w = cupSide;
    const h = cupSide;
    final cup = roundedPath(points);
    final line = Paint()
      ..color = colors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (handle case [final outer, final inner]) {
      const cut = PathOperation.difference;
      final band = Path.combine(cut, roundedPath(outer), roundedPath(inner));
      final grip = Path.combine(cut, band, cup);
      canvas
        ..drawPath(grip, Paint()..color = colors.empty)
        ..drawPath(grip, line);
    }
    canvas
      ..save()
      ..clipPath(cup)
      ..drawPath(cup, Paint()..color = colors.empty);
    if (fill > 0.001) {
      final (top, bottom) = _span(points);
      final waterY = (bottom - fill.clamp(0.0, 1.0) * (bottom - top)) * h;
      final amp = fill > 0.02 && fill < 0.98 ? 5.0 : 0.0;
      const steps = 40;
      final surface = [
        for (var s = 0; s <= steps; s++)
          Offset(
            s * (w / steps),
            waterY + amp * math.sin(2 * math.pi * (s / steps) + phase),
          ),
      ];
      final water = Path()
        ..moveTo(0, h + 10)
        ..lineTo(0, waterY);
      for (final o in surface) {
        water.lineTo(o.dx, o.dy);
      }
      water
        ..lineTo(w, h + 10)
        ..close();
      canvas
        ..drawPath(water, Paint()..color = withAlpha(colors.water, 0.65))
        ..drawPath(
          Path()..addPolygon(surface, false),
          Paint()
            ..color = colors.water
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round,
        );
    }
    canvas
      ..restore()
      ..drawPath(cup, line);
  }

  @override
  bool shouldRepaint(CupPainter old) => true;
}

/// "3,050 / 3,000 ml": the ring's amount as printed.
String ringAmount(int totalMl, int goalMl) =>
    '${thousands(totalMl)} / ${thousands(goalMl)} ml';

/// "500 ml behind pace" or "On pace"; null with no pace to show or once the
/// goal is reached.
String? paceText(int totalMl, int goalMl, int? deficitMl) =>
    totalMl >= goalMl || deficitMl == null
    ? null
    : deficitMl > 0
    ? '${thousands(deficitMl)} ml behind pace'
    : 'On pace';

/// The day's card: the percent in a 68 dp ring filling over 200 ms, the day,
/// "N / GOAL ml" and the pace, read as one sentence.
class WaterRing extends StatelessWidget {
  const WaterRing({
    super.key,
    required this.totalMl,
    required this.goalMl,
    required this.deficitMl,
    required this.dayLabel,
    this.pour,
    this.ringKey,
  });

  final int totalMl;
  final int goalMl;
  final int? deficitMl;
  final String dayLabel;

  /// Paints the ring's length while water pours in; null fills it over
  /// 200 ms.
  final Pour? pour;
  final Key? ringKey;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final target = goalMl > 0 ? (totalMl / goalMl).clamp(0.0, 1.0) : 0.0;
    final pct = goalMl > 0 ? totalMl * 100 ~/ goalMl : 0;
    final pace = paceText(totalMl, goalMl, deficitMl);
    final day = dayLabel == 'Today' || dayLabel == 'Yesterday'
        ? dayLabel.toLowerCase()
        : dayLabel;
    final spoken =
        'Water $day, ${thousands(totalMl)} of ${thousands(goalMl)} ml, '
        '$pct percent'
        '${pace == null ? '' : ', ${pace[0].toLowerCase()}${pace.substring(1)}'}';
    final label = Padding(
      padding: const EdgeInsets.all(8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Txt('$pct%', TextStyles.tabularOf(TextStyles.headline)),
      ),
    );
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: p.elevated,
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Row(
          children: [
            SizedBox.square(
              key: ringKey,
              dimension: 68,
              child: switch (pour) {
                final pour? => RepaintBoundary(
                  child: CustomPaint(
                    painter: RingPainter(
                      target,
                      6,
                      p.separator,
                      p.accent,
                      pour: pour,
                    ),
                    child: label,
                  ),
                ),
                null => TweenAnimationBuilder<double>(
                  tween: Tween(end: target),
                  duration: Motion.of(
                    context,
                    const Duration(milliseconds: 200),
                  ),
                  curve: Motion.easeOutQuart,
                  builder: (context, frac, child) => CustomPaint(
                    painter: RingPainter(frac, 6, p.separator, p.accent),
                    child: child,
                  ),
                  child: label,
                ),
              },
            ),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt(dayLabel, TextStyles.footnote, color: p.fg2),
                  Txt(
                    ringAmount(totalMl, goalMl),
                    TextStyles.tabularOf(TextStyles.title2),
                  ),
                  if (pace != null)
                    Txt(
                      pace,
                      TextStyles.footnote,
                      color: totalMl < goalMl && (deficitMl ?? 0) > 500
                          ? p.red
                          : p.fg2,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A ring of [stroke] width: [track] all round, [fill] from the top clockwise
/// for [frac] of it.
class RingPainter extends CustomPainter {
  RingPainter(this.frac, this.stroke, this.track, this.fill, {this.pour})
    : super(repaint: pour);

  final double frac;
  final double stroke;
  final Color track;
  final Color fill;
  final Pour? pour;

  @override
  void paint(Canvas canvas, Size size) {
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas
      ..drawArc(rect, 0, 2 * math.pi, false, paint..color = track)
      ..drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * (pour?.ring ?? frac),
        false,
        paint
          ..color = fill
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.frac != frac ||
      old.track != track ||
      old.fill != fill ||
      old.pour != pour;
}

/// Logged water falling from the cup's base into the day's ring: drops
/// along one curve over [Motion.pour], the ring holding its length until
/// they land at [Motion.pourLand] and then surging to the new one, and a
/// ring sent out when the goal is reached. One controller runs
/// each burst; [RingPainter] and [PourPainter] paint from it.
final class Pour extends ChangeNotifier {
  Pour(TickerProvider vsync, double ring) : _from = ring, _to = ring {
    _run = AnimationController(vsync: vsync, duration: _length)
      ..addListener(notifyListeners);
  }

  static final _length = Motion.pourLand + Motion.pourGoal;
  static final _land = SpringCurve(Motion.land, Motion.landSettle);

  late final AnimationController _run;
  Offset? from;
  Offset? to;
  double _from;
  double _to;
  double? _dropsAt;
  var _ringAt = 0.0;
  double? _goalAt;

  double get _ms =>
      _run.isAnimating ? _run.value * _since(_run.duration!) : 1e9;

  double _since(Duration d) => d.inMicroseconds / 1000;

  /// The ring's length now.
  double get ring {
    final t = (_ms - _ringAt) / _since(Motion.landSettle);
    return t <= 0
        ? _from
        : t >= 1
        ? _to
        : _from + (_to - _from) * _land.transform(t);
  }

  /// How far the drops have fallen, 0 to 1, or null with none falling.
  double? get drops => switch (_dropsAt) {
    final at? when _ms - at < _since(Motion.pour) =>
      math.max(0, _ms - at) / _since(Motion.pour),
    _ => null,
  };

  /// How far the goal's ring has spread, 0 to 1, or null with none.
  double? get goal => switch (_goalAt) {
    final at? when _ms >= at && _ms - at < _since(Motion.pourGoal) =>
      Motion.easeOutQuart.transform((_ms - at) / _since(Motion.pourGoal)),
    _ => null,
  };

  /// Starts the drops after [lead]; the ring waits for them and for its new
  /// length.
  void burst({Duration lead = Duration.zero}) {
    _from = ring;
    _to = _from;
    _dropsAt = _since(lead);
    _ringAt = _since(lead + Motion.pourLand);
    _goalAt = null;
    _run
      ..duration = lead + _length
      ..forward(from: 0);
  }

  /// Moves the ring to [target]: when the drops land if they are falling,
  /// else now; at once when not [animate].
  void aim(double target, {required bool animate}) {
    if (target == _to) return;
    if (!animate) {
      _run.stop();
      _from = _to = target;
      _dropsAt = _goalAt = null;
      return notifyListeners();
    }
    final now = _ms;
    final falling = drops != null;
    _from = ring;
    if (!falling || now >= _ringAt) {
      final shift = now == 1e9 ? 0.0 : now;
      _dropsAt = falling ? _dropsAt! - shift : null;
      _ringAt = 0;
      _goalAt = null;
      _run
        ..duration = _length
        ..forward(from: 0);
    }
    _goalAt = target >= 1 && _from < 1 ? _ringAt : null;
    _to = target;
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }
}

/// The drops of a [Pour] from [Pour.from] to [Pour.to], arcing down and in,
/// and the goal's ring spreading from [Pour.to].
class PourPainter extends CustomPainter {
  PourPainter(this.pour, this.color) : super(repaint: pour);

  final Pour pour;
  final Color color;

  static const _drops = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final c = pour.to;
    if (c == null) return;
    if (pour.goal case final g?) {
      canvas.drawCircle(
        c,
        34 + 72 * g,
        Paint()
          ..color = withAlpha(color, 0.45 * (1 - g))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    final (f, a) = (pour.drops, pour.from);
    if (f == null || a == null) return;
    final ctrl = Offset(a.dx, c.dy - 48);
    final paint = Paint()..color = withAlpha(color, 0.9);
    for (var i = 0; i < _drops; i++) {
      final t = (f * 1.8 - i * 0.08).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      final u = t * t;
      canvas.drawCircle(
        a * ((1 - u) * (1 - u)) + ctrl * (2 * u * (1 - u)) + c * (u * u),
        6 - i * 0.35,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(PourPainter old) => old.pour != pour || old.color != color;
}
