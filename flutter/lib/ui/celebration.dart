import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../log/streak.dart';
import '../log/time.dart';
import '../settings/prefs.dart';
import 'components.dart';
import 'icons.dart';
import 'theme.dart';

/// Something worth a party (`ui/Celebration.kt`): a set that beats the
/// lift's best, or a streak reaching a milestone. [words] is what a screen
/// reader hears.
sealed class Celebration {
  const Celebration();

  String get words;
}

/// [at] is where the set's check sits, in the window: the pill rises from it.
final class RecordCelebration extends Celebration {
  RecordCelebration(this.words, this.at);

  @override
  final String words;
  final Offset? at;
}

/// [key] is the run's last day and its count, so each milestone plays once.
final class MilestoneCelebration extends Celebration {
  const MilestoneCelebration(this.days, this.step, this.key);

  final int days;
  final int step;
  final String key;

  @override
  String get words => '$days day streak';

  @override
  bool operator ==(Object other) =>
      other is MilestoneCelebration &&
      other.days == days &&
      other.step == step &&
      other.key == key;

  @override
  int get hashCode => Object.hash(days, step, key);
}

/// The celebrations waiting to play, oldest first: one plays at a time, so a
/// record on a milestone day finishes before the milestone starts. [seen]
/// keeps the last milestone played across launches; one reached while the
/// app is closed, or killed before it played, plays on the next open, once.
final class Celebrations extends ChangeNotifier {
  Celebrations([this.seen]);

  final CelebrationPrefs? seen;
  final _queue = <Celebration>[];

  List<Celebration> get queue => List.unmodifiable(_queue);

  void record(String words, Offset? at) {
    _queue.add(RecordCelebration(words, at));
    notifyListeners();
  }

  /// Queues [s]'s milestone when its count is one and it has not played.
  /// Within the run that played the last one, only a higher count plays: a
  /// past edit that shortens the run onto a lower milestone never replays it.
  void streak(Streak s) {
    final step = milestoneStep(s.days);
    if (step == null) return;
    final key = '${s.through}:${s.days}';
    if (_queue.any((c) => c is MilestoneCelebration && c.key == key)) return;
    if (_last() case (final day, final days)
        when !day.isBefore(s.through.minusDays(s.days - 1)) && s.days <= days) {
      return;
    }
    _queue.add(MilestoneCelebration(s.days, step, key));
    notifyListeners();
  }

  (Day, int)? _last() {
    final parts = seen?.milestone?.split(':');
    if (parts == null || parts.length != 2) return null;
    try {
      return (Day.parse(parts[0]), int.parse(parts[1]));
    } on FormatException {
      return null;
    }
  }

  /// [c] has begun to play; a milestone is marked seen from here, so closing
  /// the app mid-party never plays it twice.
  void started(Celebration c) {
    if (c is MilestoneCelebration) seen?.milestone = c.key;
  }

  void finished(Celebration c) {
    _queue.remove(c);
    notifyListeners();
  }
}

/// Hands the app's [Celebrations] to the screens under it; a screen with
/// none above it celebrates nothing.
class CelebrationScope extends InheritedWidget {
  const CelebrationScope({
    super.key,
    required this.celebrations,
    required super.child,
  });

  final Celebrations celebrations;

  static Celebrations? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CelebrationScope>()?.celebrations;

  @override
  bool updateShouldNotify(CelebrationScope old) =>
      celebrations != old.celebrations;
}

/// One burst: from ([x], [y]) in fractions of the window (spread [width]
/// across), [atMs] after the start, aimed [angle] degrees (0 is right, -90
/// up) within [spread], at [speed] window heights a second, with a share
/// [weight] of the pieces.
typedef Burst = ({
  double x,
  double y,
  int atMs,
  double angle,
  double spread,
  double speed,
  double width,
  double weight,
});

Burst _burst(
  double x,
  double y,
  int atMs,
  double angle,
  double spread,
  double speed, {
  double width = 0,
  double weight = 1,
}) => (
  x: x,
  y: y,
  atMs: atMs,
  angle: angle,
  spread: spread,
  speed: speed,
  width: width,
  weight: weight,
);

/// How big one celebration is. A milestone's comes from its step (7 days is
/// 0, each doubling one more), and every step is bigger than the last with
/// no ceiling: once [pieces] stops growing for frame time, [durationMs],
/// [bursts] and [rings] keep growing.
final class Ladder {
  const Ladder({
    required this.pieces,
    required this.colors,
    required this.shapes,
    required this.durationMs,
    required this.bursts,
    required this.rings,
    required this.flashes,
    required this.numberScale,
  });

  final int pieces;
  final int colors;
  final int shapes;
  final int durationMs;
  final List<Burst> bursts;
  final int rings;
  final int flashes;
  final double numberScale;

  /// Enough pieces for the biggest party; more would cost frames.
  static const maxPieces = 700;

  static const _fireworks = [
    Offset(0.28, 0.22),
    Offset(0.74, 0.3),
    Offset(0.5, 0.12),
    Offset(0.2, 0.4),
    Offset(0.8, 0.14),
  ];

  factory Ladder.milestone(int step) {
    final k = math.max(step, 0);
    final bursts = [
      _burst(0, 1.02, 0, -62, 26, 1.75),
      _burst(1, 1.02, 0, -118, 26, 1.75),
      if (k >= 1) _burst(0.5, -0.04, 160, 90, 40, 0.12, width: 1, weight: 1.2),
      if (k >= 2) ...[
        _burst(0, 0.42, 420, -28, 30, 1.15),
        _burst(1, 0.42, 420, -152, 30, 1.15),
      ],
      for (var i = 0; i < math.max(k - 2, 0); i++)
        _burst(
          _fireworks[i % _fireworks.length].dx,
          _fireworks[i % _fireworks.length].dy,
          650 + 330 * i,
          0,
          360,
          0.55,
        ),
      for (var j = 0; j < math.max(k - 3, 0); j++) ...[
        _burst(0, 1.02, 1250 + 850 * j, -66, 30, 1.85),
        _burst(1, 1.02, 1250 + 850 * j, -114, 30, 1.85),
      ],
    ];
    return Ladder(
      pieces: math.min(140 + 110 * k, maxPieces),
      colors: math.min(2 + k, 6),
      shapes: math.min(1 + k, 4),
      durationMs: 2600 + 700 * k,
      bursts: bursts,
      rings: k,
      flashes: math.max(k - 3, 0),
      numberScale: 1 + 0.1 * math.min(k, 6),
    );
  }

  /// A record: one quick burst up from the check, over in about a second.
  static final record = Ladder(
    pieces: 70,
    colors: 3,
    shapes: 2,
    durationMs: 1150,
    bursts: [_burst(0, 0, 0, -100, 110, 0.85)],
    rings: 0,
    flashes: 0,
    numberScale: 1,
  );
}

/// How long the still version shows with Remove animations on.
const stillRecordMs = 1600;
const stillMilestoneMs = 3200;

const partyKey = ValueKey('celebration');
const stillKey = ValueKey('celebration-still');

/// The palette's colors in the order a party adds them: the accent first,
/// then the activity hues, the red and the foreground.
List<Color> confettiColors(Palette p) => [
  p.accent,
  p.kinds.cardio,
  p.kinds.stretch,
  p.kinds.lift,
  p.red,
  p.fg,
];

/// Every piece of one celebration, laid out once for a window: each is a
/// closed-form path of time, so a frame reads the clock and these arrays.
final class Confetti {
  Confetti(
    Ladder ladder,
    Size size,
    Offset? origin,
    List<Color> colors,
    int seed,
  ) : n = ladder.pieces,
      t0 = Float32List(ladder.pieces),
      x0 = Float32List(ladder.pieces),
      y0 = Float32List(ladder.pieces),
      vx = Float32List(ladder.pieces),
      vy = Float32List(ladder.pieces),
      fall = Float32List(ladder.pieces),
      sway = Float32List(ladder.pieces),
      phase = Float32List(ladder.pieces),
      spin = Float32List(ladder.pieces),
      flip = Float32List(ladder.pieces),
      w = Float32List(ladder.pieces),
      h = Float32List(ladder.pieces),
      shape = Int32List(ladder.pieces),
      color = List.filled(ladder.pieces, colors.first) {
    final r = math.Random(seed);
    final palette = colors.take(ladder.colors).toList();
    final total = ladder.bursts.fold(0.0, (s, b) => s + b.weight);
    var i = 0;
    for (final (bi, b) in ladder.bursts.indexed) {
      final count = bi == ladder.bursts.length - 1
          ? n - i
          : math.min((n * b.weight / total).round(), n - i);
      for (var k = 0; k < count; k++) {
        final ox = origin?.dx ?? b.x * size.width;
        final oy = origin?.dy ?? b.y * size.height;
        t0[i] = b.atMs / 1000 + r.nextDouble() * 0.08;
        x0[i] = ox + (r.nextDouble() - 0.5) * b.width * size.width;
        y0[i] = oy;
        final a = (b.angle + (r.nextDouble() - 0.5) * b.spread) * math.pi / 180;
        final v = b.speed * size.height * (0.5 + 0.5 * r.nextDouble());
        vx[i] = math.cos(a) * v;
        vy[i] = math.sin(a) * v;
        fall[i] = size.height * (0.12 + 0.1 * r.nextDouble());
        sway[i] = 6 + 14 * r.nextDouble();
        phase[i] = r.nextDouble() * 2 * math.pi;
        spin[i] = (r.nextDouble() - 0.5) * 720;
        flip[i] = 4 + 8 * r.nextDouble();
        shape[i] = r.nextInt(ladder.shapes);
        switch (shape[i]) {
          case 0:
            w[i] = 7 + 4 * r.nextDouble();
            h[i] = 3.5 + 2 * r.nextDouble();
          case 1:
            w[i] = 2.5 + 1.5 * r.nextDouble();
            h[i] = w[i];
          case 2:
            w[i] = 2.5;
            h[i] = 14 + 8 * r.nextDouble();
          default:
            w[i] = 5 + 3 * r.nextDouble();
            h[i] = w[i];
        }
        color[i] = palette[r.nextInt(palette.length)];
        i++;
      }
    }
  }

  final int n;
  final Float32List t0, x0, y0, vx, vy, fall, sway, phase, spin, flip, w, h;
  final Int32List shape;
  final List<Color> color;
}

/// Drag on a piece's launch, per second: fast out, then it floats.
const _drag = 2.4;

/// Plays the queue's first celebration over the whole window, above
/// everything. It takes no touch and no focus, so the next set's fields work
/// while a record plays; a screen reader hears its words once. [still] while
/// the system's Remove animations is on: a still mark and the words, for a
/// moment, then gone.
class CelebrationOverlay extends StatelessWidget {
  const CelebrationOverlay({
    super.key,
    required this.celebrations,
    required this.still,
  });

  final Celebrations celebrations;
  final bool still;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: celebrations,
    builder: (context, _) => switch (celebrations.queue) {
      [final c, ...] => IgnorePointer(
        child: ExcludeSemantics(
          child: _Play(
            key: ObjectKey(c),
            celebration: c,
            still: still,
            onStart: () => celebrations.started(c),
            onDone: () => celebrations.finished(c),
          ),
        ),
      ),
      _ => const SizedBox.shrink(),
    },
  );
}

class _Play extends StatefulWidget {
  const _Play({
    super.key,
    required this.celebration,
    required this.still,
    required this.onStart,
    required this.onDone,
  });

  final Celebration celebration;
  final bool still;
  final VoidCallback onStart;
  final VoidCallback onDone;

  @override
  State<_Play> createState() => _PlayState();
}

class _PlayState extends State<_Play> with SingleTickerProviderStateMixin {
  final _secs = ValueNotifier(0.0);
  late final Ticker _ticker;
  late final Ladder _ladder = switch (widget.celebration) {
    RecordCelebration() => Ladder.record,
    MilestoneCelebration(:final step) => Ladder.milestone(step),
  };
  late final int _durationMs = widget.still
      ? (widget.celebration is RecordCelebration
            ? stillRecordMs
            : stillMilestoneMs)
      : _ladder.durationMs;
  Confetti? _confetti;
  Size? _size;

  @override
  void initState() {
    super.initState();
    widget.onStart();
    _ticker = createTicker((elapsed) {
      _secs.value = elapsed.inMicroseconds / 1e6;
      if (elapsed.inMilliseconds >= _durationMs) {
        _ticker.stop();
        widget.onDone();
      }
    })..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    SemanticsService.sendAnnouncement(
      View.of(context),
      widget.celebration.words,
      Directionality.of(context),
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    _secs.dispose();
    super.dispose();
  }

  Confetti? _confettiFor(Size size, List<Color> colors) {
    if (widget.still || size.isEmpty) return null;
    if (size != _size) {
      _size = size;
      final c = widget.celebration;
      _confetti = Confetti(
        _ladder,
        size,
        c is RecordCelebration ? c.at : null,
        colors,
        c is MilestoneCelebration ? c.days : 1,
      );
    }
    return _confetti;
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final c = widget.celebration;
    final dur = _durationMs / 1000;
    final colors = confettiColors(p);
    return LayoutBuilder(
      key: widget.still ? stillKey : partyKey,
      builder: (context, box) {
        final size = box.biggest;
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _Party(
                c,
                _ladder,
                _confettiFor(size, colors),
                widget.still,
                _secs,
                dur,
                _durationMs,
                p,
                colors,
              ),
            ),
            if (c is MilestoneCelebration)
              _MilestoneBadge(c, _ladder, widget.still, _secs, dur)
            else if (c is RecordCelebration)
              _RecordPill(c, widget.still, _secs, dur),
          ],
        );
      },
    );
  }
}

class _Party extends CustomPainter {
  _Party(
    this.c,
    this.ladder,
    this.confetti,
    this.still,
    this.secs,
    this.dur,
    this.durationMs,
    this.p,
    this.colors,
  ) : super(repaint: secs);

  final Celebration c;
  final Ladder ladder;
  final Confetti? confetti;
  final bool still;
  final ValueNotifier<double> secs;
  final double dur;
  final int durationMs;
  final Palette p;
  final List<Color> colors;

  static Color _a(Color c, double a) => c.withValues(alpha: c.a * a);

  @override
  void paint(Canvas canvas, Size size) {
    final t = secs.value;
    final whole = Offset.zero & size;
    if (c is MilestoneCelebration) {
      final a = still
          ? 1.0
          : math.min(math.min(t / 0.25, 1.0), ((dur - t) / 0.5).clamp(0, 1));
      canvas.drawRect(whole, Paint()..color = _a(p.scrim, a * 0.8));
      if (!still) {
        for (var f = 0; f < ladder.flashes; f++) {
          final ft = t - (0.15 + 0.85 * f);
          if (ft >= 0 && ft <= 0.45) {
            canvas.drawRect(
              whole,
              Paint()..color = _a(p.accent, 0.22 * (1 - ft / 0.45)),
            );
          }
        }
      }
    }
    final pieces = confetti;
    if (pieces == null) return;
    if (c is MilestoneCelebration) {
      final center = Offset(size.width / 2, size.height * 0.42);
      for (var r = 0; r < ladder.rings; r++) {
        final rt = (t - 0.18 - 0.2 * r) / 1.1;
        if (rt < 0 || rt > 1) continue;
        canvas.drawCircle(
          center,
          size.width * 0.15 + size.width * 0.75 * (1 - (1 - rt) * (1 - rt)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0 + r
            ..color = _a(colors[r % ladder.colors], 0.6 * (1 - rt)),
        );
      }
    }
    _drawConfetti(canvas, size, pieces, t);
  }

  void _drawConfetti(Canvas canvas, Size size, Confetti c, double secs) {
    final total = durationMs / 1000;
    final fade = ((total - secs) / (total * 0.25)).clamp(0.0, 1.0);
    if (fade <= 0) return;
    final paint = Paint();
    for (var i = 0; i < c.n; i++) {
      final s = secs - c.t0[i];
      if (s <= 0) continue;
      final travel = (1 - math.exp(-_drag * s)) / _drag;
      final x =
          c.x0[i] +
          c.vx[i] * travel +
          c.sway[i] * math.min(s, 1) * math.sin(s * 3 + c.phase[i]);
      final y = c.y0[i] + c.vy[i] * travel + c.fall[i] * (s - travel);
      if (y > size.height + 40 || x < -40 || x > size.width + 40) continue;
      paint.color = _a(c.color[i], fade * math.min(1, s * 8));
      final w = c.w[i], h = c.h[i];
      switch (c.shape[i]) {
        case 1:
          paint.style = PaintingStyle.fill;
          canvas.drawCircle(Offset(x, y), w, paint);
        case 3:
          final tw = 0.5 + 0.5 * math.sin(s * c.flip[i] * 2 + c.phase[i]);
          final r = w * (0.6 + 0.6 * tw);
          paint
            ..strokeWidth = w * 0.35
            ..strokeCap = StrokeCap.round;
          canvas
            ..drawLine(Offset(x - r, y), Offset(x + r, y), paint)
            ..drawLine(Offset(x, y - r), Offset(x, y + r), paint);
        default:
          paint.style = PaintingStyle.fill;
          canvas
            ..save()
            ..translate(x, y)
            ..rotate((c.spin[i] * s + c.phase[i] * 57) * math.pi / 180)
            ..scale(1, math.cos(s * c.flip[i] + c.phase[i]))
            ..drawRect(
              Rect.fromCenter(center: Offset.zero, width: w, height: h),
              paint,
            )
            ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Party old) =>
      old.confetti != confetti || old.p != p || old.still != still;
}

/// A milestone's number on a card: it springs in from small as the confetti
/// fires, and fades with it. Still: it just shows.
class _MilestoneBadge extends StatelessWidget {
  const _MilestoneBadge(this.c, this.ladder, this.still, this.secs, this.dur);

  final MilestoneCelebration c;
  final Ladder ladder;
  final bool still;
  final ValueNotifier<double> secs;
  final double dur;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final number = TextStyles.display.copyWith(
      fontSize: TextStyles.display.fontSize! * ladder.numberScale,
    );
    final card = DecoratedBox(
      decoration: ShapeDecoration(
        color: p.elevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.x4,
          vertical: Space.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(Glyph.flame, color: p.accent, size: 32),
            Txt('${c.days}', number, maxLines: 1),
            Txt('day streak', TextStyles.title3, color: p.fg2),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) => Align(
        child: Transform.translate(
          offset: Offset(0, -box.maxHeight * 0.08),
          child: still
              ? card
              : ValueListenableBuilder<double>(
                  valueListenable: secs,
                  child: card,
                  builder: (context, t, card) {
                    final s = (t / 0.55).clamp(0.0, 1.0);
                    final grow = 1 - math.exp(-6 * s) * math.cos(9 * s);
                    return Opacity(
                      opacity: math.min(
                        math.min(t / 0.12, 1.0),
                        ((dur - t) / 0.45).clamp(0.0, 1.0),
                      ),
                      child: Transform.scale(
                        scale: 0.4 + 0.6 * grow,
                        child: card,
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// "New record" in an accent pill over the check: it rises a little and
/// fades. Still: the trophy beside the words, for a moment.
class _RecordPill extends StatelessWidget {
  const _RecordPill(this.c, this.still, this.secs, this.dur);

  final RecordCelebration c;
  final bool still;
  final ValueNotifier<double> secs;
  final double dur;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final pill = DecoratedBox(
      decoration: ShapeDecoration(
        color: p.accent,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.xs + 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.xs,
          children: [
            GlyphIcon(Glyph.trophy, color: p.onAccent, size: 16),
            Txt(
              'New record',
              TextStyles.headline,
              color: p.onAccent,
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
    return CustomSingleChildLayout(
      delegate: _Over(c.at),
      child: still
          ? pill
          : ValueListenableBuilder<double>(
              valueListenable: secs,
              child: pill,
              builder: (context, t, pill) => Opacity(
                opacity: math.min(
                  math.min(t / 0.1, 1.0),
                  ((dur - t) / 0.3).clamp(0.0, 1.0),
                ),
                child: Transform.translate(
                  offset: Offset(0, -12 * math.min(t / dur, 1)),
                  child: pill,
                ),
              ),
            ),
    );
  }
}

/// Puts the pill centered over [at], 64 above it, kept [Space.lg] inside
/// the window's sides; the window's center without one.
class _Over extends SingleChildLayoutDelegate {
  const _Over(this.at);

  final Offset? at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final at = this.at ?? size.center(Offset.zero);
    final right = math.max(size.width - child.width - Space.lg, Space.lg);
    return Offset(
      (at.dx - child.width / 2).roundToDouble().clamp(Space.lg, right),
      (at.dy - 64).roundToDouble(),
    );
  }

  @override
  bool shouldRelayout(_Over old) => old.at != at;
}

/// The streak on the Lifting page, one line under the day's title: its count
/// and what today still needs, or that today counts. A streak that ended
/// yesterday says so, plainly, for a day. Re-reads [streakOf] at midnight.
/// Today and midnight are [now]'s.
class StreakRow extends StatefulWidget {
  const StreakRow({super.key, required this.streakOf, required this.now});

  final Streak Function(Day) streakOf;
  final Stamp Function() now;

  @override
  State<StreakRow> createState() => _StreakRowState();
}

class _StreakRowState extends State<StreakRow> {
  late Day _today = widget.now().date;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    final now = widget.now();
    _midnight = Timer(Duration(seconds: 86400 - now.secondOfDay + 1), () {
      setState(() => _today = widget.now().date);
      _wait();
    });
  }

  @override
  void dispose() {
    _midnight?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final s = widget.streakOf(_today);
    final count = switch (s) {
      Streak(days: > 0) => '${s.days} day streak',
      Streak(ended: final n?) =>
        'Streak ended at $n ${n == 1 ? 'day' : 'days'}',
      _ => 'No streak yet',
    };
    final needs = s.today.done
        ? (s.today.workout ? 'Today counts, workout done' : 'Today counts')
        : 'Needs ${s.today.missing.join(', ')}';
    final style = TextStyles.subhead.copyWith(color: p.fg2);
    final line = style.fontSize! * style.height!;
    final scaled = MediaQuery.textScalerOf(context).scale(line);
    return Semantics(
      label: '$count. $needs.',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: math.max((scaled - 16) / 2, 0)),
            child: GlyphIcon(
              Glyph.flame,
              color: s.days > 0 ? p.accent : p.fg3,
              size: 16,
            ),
          ),
          const SizedBox(width: Space.xs + 2),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: count,
                    style: TextStyle(
                      color: s.days > 0 ? p.fg : p.fg2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(text: ' · $needs'),
                ],
              ),
              style: style,
              textHeightBehavior: TextStyles.trim,
            ),
          ),
        ],
      ),
    );
  }
}
