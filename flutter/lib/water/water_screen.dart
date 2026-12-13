import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/events.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import 'vessel.dart';

/// Writes [events] to the log; an empty result means the write was dropped.
typedef Apply = Future<List<Entry>> Function(List<Event> events, {Stamp? at});

/// The water tracker for [day]: the cup size slider, the cup to tap or pour,
/// the day's ring and its log, and Log CUP ml at the bottom (ADR 27).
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
    this.onBack,
    this.onCupSize,
    this.pace = true,
    this.wakeSec = WaterLog.defaultWakeSec,
  });

  final AppState state;
  final Day day;
  final Day today;
  final Stamp Function() now;
  final Apply apply;
  final int goalMl;
  final int cupMl;
  final VoidCallback? onBack;
  final ValueChanged<int>? onCupSize;

  /// Whether the water reminder is on, which shows today's pace.
  final bool pace;

  /// The predicted wake time on [day], seconds after midnight.
  final int wakeSec;

  @override
  State<WaterScreen> createState() => _WaterScreenState();
}

class _WaterScreenState extends State<WaterScreen> {
  late int _cup = widget.cupMl;
  int? _pouring;
  final _cupKey = GlobalKey<WaterCupState>();

  void _log(int ml) {
    final n = widget.now();
    final at = Stamp(widget.day, n.secondOfDay, n.offset);
    widget.apply(WaterLog.logWater(widget.state, ml, at));
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final entries = WaterLog.entriesForDay(widget.state, widget.day);
    final total = entries.fold(0, (sum, w) => sum + w.ml);
    final deficit = !widget.pace || widget.day != widget.today
        ? null
        : WaterLog.intakeDeficitMl(
            total,
            widget.now().secondOfDay,
            goalMl: widget.goalMl,
            wakeSec: widget.wakeSec,
          );
    return PageFrame(
      bottom: BottomBar(
        children: [
          PillButton(
            'Log ${WaterLog.formatVolume(_cup)}',
            () {
              HapticFeedback.vibrate();
              _log(_cup);
              _cupKey.currentState?.fill();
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
        Txt('Water', TextStyles.largeTitle),
        const SizedBox(height: Space.lg),
        CupSizeSlider(_cup, (ml) {
          setState(() => _cup = ml);
          widget.onCupSize?.call(ml);
        }, pouring: _pouring),
        const SizedBox(height: Space.xxl),
        Center(
          child: WaterCup(
            key: _cupKey,
            cupMl: _cup,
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
/// stops; "+ N ml" while a pour is under way.
class CupSizeSlider extends StatelessWidget {
  const CupSizeSlider(this.ml, this.onChanged, {super.key, this.pouring});

  final int ml;
  final ValueChanged<int> onChanged;
  final int? pouring;

  static const _min = 100;
  static const _max = 1000;
  static const _step = 50;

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
        ),
      ],
    );
  }
}

/// The cup's drawing square.
const cupSide = 240.0;
const _cupPad = 2.0;

/// The cup: a tap logs a full cup; a drag up fills it to the finger with a
/// moving wave, a tick each 50 ml, and letting go at 10% or more logs that
/// share, while less drains back over 320 ms. At rest it stands full.
class WaterCup extends StatefulWidget {
  const WaterCup({
    super.key,
    required this.cupMl,
    required this.onLog,
    this.onPouring,
  });

  final int cupMl;
  final ValueChanged<int> onLog;
  final ValueChanged<int?>? onPouring;

  @override
  State<WaterCup> createState() => WaterCupState();
}

class WaterCupState extends State<WaterCup> with TickerProviderStateMixin {
  late final _settle = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 320),
  );
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  final _since = Stopwatch();
  var _dragging = false;
  var _fill = 0.0;
  var _tick = 0;

  /// The fill drawn now: the finger's while pouring, else the settle's.
  double get shown => _dragging ? _fill : _settle.value;

  /// The wave's phase, 0 while the water is still.
  double get phase => _wave.value * 2 * math.pi;

  /// Shows the cup full again, as after a log.
  void fill() => _settle.value = 1;

  @override
  void initState() {
    super.initState();
    _settle.addStatusListener((_) => _syncWave());
  }

  @override
  void dispose() {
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
    HapticFeedback.vibrate();
    widget.onLog(widget.cupMl);
    fill();
  }

  void _update(double y, double height) {
    final range = math.max(height - _cupPad * 2, 1.0);
    final frac = ((height - _cupPad - y) / range).clamp(0.0, 1.0);
    final ml = (frac * widget.cupMl).round();
    setState(() => _fill = frac);
    widget.onPouring?.call(frac > 0.05 ? ml : null);
    if (ml ~/ 50 != _tick) {
      _tick = ml ~/ 50;
      HapticFeedback.selectionClick();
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
    final logged = from >= 0.10;
    if (logged) {
      HapticFeedback.vibrate();
      widget.onLog((from * widget.cupMl).round());
    }
    setState(() {
      _dragging = false;
      _fill = 0;
      _tick = 0;
    });
    widget.onPouring?.call(null);
    if (logged || !Motion.on(context)) {
      _settle.value = 1;
    } else {
      _settle.value = from;
      _settle.animateTo(1, curve: Motion.easeOutQuart);
    }
    _syncWave();
  }

  @override
  Widget build(BuildContext context) {
    final points = interpolatePoints(widget.cupMl);
    final top = points.map((e) => e.y).reduce(math.min);
    final bottom = points.map((e) => e.y).reduce(math.max);
    final height = cupSide * (bottom - top) + _cupPad * 2;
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
          child: AnimatedBuilder(
            animation: Listenable.merge([_settle, _wave]),
            builder: (context, _) => CustomPaint(
              size: Size(cupSide, height),
              painter: CupPainter(
                points: points,
                fill: shown,
                phase: phase,
                dragging: _dragging,
                offset: _cupPad - cupSide * top,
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

/// Draws the vessel [points] in a [cupSide] square moved down by [offset],
/// filled to [fill] with a wave at [phase].
class CupPainter extends CustomPainter {
  CupPainter({
    required this.points,
    required this.fill,
    required this.phase,
    required this.dragging,
    required this.offset,
    required this.colors,
  });

  final List<CupPoint> points;
  final double fill;
  final double phase;
  final bool dragging;
  final double offset;
  final ({Color empty, Color water, Color outline}) colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(0, offset);
    const w = cupSide;
    const h = cupSide;
    final cup = Path()..moveTo(points[0].x * w, points[0].y * h);
    for (final pt in points.skip(1)) {
      cup.lineTo(pt.x * w, pt.y * h);
    }
    cup.close();
    canvas
      ..save()
      ..clipPath(cup)
      ..drawPath(cup, Paint()..color = colors.empty);
    if (fill > 0.001) {
      final minY = points.map((e) => e.y).reduce(math.min) * h;
      final maxY = points.map((e) => e.y).reduce(math.max) * h;
      final waterY = maxY - fill.clamp(0.0, 1.0) * (maxY - minY);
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
      ..drawPath(
        cup,
        Paint()
          ..color = colors.outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(CupPainter old) =>
      old.points != points ||
      old.fill != fill ||
      old.phase != phase ||
      old.dragging != dragging ||
      old.colors != colors;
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
  });

  final int totalMl;
  final int goalMl;
  final int? deficitMl;
  final String dayLabel;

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
              dimension: 68,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: target),
                duration: Motion.of(context, const Duration(milliseconds: 200)),
                curve: Motion.easeOutQuart,
                builder: (context, frac, child) => CustomPaint(
                  painter: RingPainter(frac, 6, p.separator, p.accent),
                  child: child,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Txt(
                      '$pct%',
                      TextStyles.tabularOf(TextStyles.headline),
                    ),
                  ),
                ),
              ),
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
  RingPainter(this.frac, this.stroke, this.track, this.fill);

  final double frac;
  final double stroke;
  final Color track;
  final Color fill;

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
        2 * math.pi * frac,
        false,
        paint
          ..color = fill
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.frac != frac || old.track != track || old.fill != fill;
}
