import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../log/events.dart';
import '../log/time.dart';
import '../platform/screen.dart';
import '../stretch/stretch_coach.dart';
import '../stretch/stretch_move.dart';
import '../stretch/stretch_player.dart';
import '../stretch/stretch_routine.dart';
import '../stretch/stretch_schedule.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'parts.dart';

/// The guided player: the move under way, its countdown ring, the next move
/// and the controls, run on frames, each frame's step capped at 250 ms so a
/// stalled frame resumes rather than skips ahead. However the page is left,
/// before the end or from Routine done, it hands [onLeave] the moves held, if
/// any, once. The screen stays on until the routine ends or the page leaves.
class StretchPlayerScreen extends StatefulWidget {
  const StretchPlayerScreen({
    super.key,
    required this.routine,
    required this.coach,
    required this.now,
    required this.onBack,
    required this.onLeave,
  });

  final StretchRoutine routine;
  final StretchCoach coach;
  final Stamp Function() now;
  final VoidCallback onBack;
  final ValueChanged<StretchLogged> onLeave;

  @override
  State<StretchPlayerScreen> createState() => _StretchPlayerScreenState();
}

class _StretchPlayerScreenState extends State<StretchPlayerScreen>
    with SingleTickerProviderStateMixin {
  late final _player = StretchPlayerState(widget.routine);
  late final _ticker = createTicker(_frame);
  Duration? _last;
  var _carryUs = 0;
  final _keep = KeepOn();
  bool _left = false;

  @override
  void initState() {
    super.initState();
    if (!_player.isFinished) _ticker.start();
    _keep(!_player.isFinished);
  }

  @override
  void dispose() {
    _ticker.dispose();
    widget.coach.close();
    _keep(false);
    super.dispose();
  }

  void _frame(Duration at) {
    final last = _last;
    _last = at;
    if (last == null) return;
    _carryUs += (at - last).inMicroseconds;
    final ms = _carryUs ~/ 1000;
    _carryUs -= ms * 1000;
    _player.advance(min(ms, 250));
    _player.drainCues().forEach(widget.coach.play);
    if (_player.isFinished) _stop();
    setState(() {});
  }

  void _stop() {
    _ticker.stop();
    _last = null;
    _carryUs = 0;
    _keep(!_player.isFinished);
  }

  void _run() {
    if (!_player.isPaused && !_player.isFinished && !_ticker.isActive) {
      _ticker.start();
    }
  }

  void _togglePause() {
    setState(_player.togglePause);
    if (_player.isPaused) {
      widget.coach.hush();
      _stop();
    } else {
      _run();
    }
  }

  void _skip(void Function() step) {
    widget.coach.hush();
    setState(step);
    if (_player.isFinished) _stop();
    _keep(!_player.isFinished);
    _run();
  }

  void _leave() {
    if (_left) return;
    _left = true;
    final e = _player.createLoggedEvent(at: widget.now());
    if (e.moves.isNotEmpty) widget.onLeave(e);
    widget.onBack();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: switch (_player.currentMove) {
      final move? when !_player.isFinished => _playing(context, move),
      _ => _done(context),
    },
  );

  Widget _done(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final held = _player.completedMoves.length;
    final sec = _player.elapsedTotalSec;
    final time = sec < 60 ? '$sec sec' : Fmt.minutes(sec);
    return PageFrame(
      bottom: BottomBar(
        children: [
          if (held == 0)
            PillButton('Close', _leave, onSurface: true)
          else
            PillButton('Log routine', _leave, primary: true, writes: true),
        ],
      ),
      children: [
        NavRow(onBack: _leave),
        PageTitle('Routine done'),
        const SizedBox(height: Space.xs),
        Txt(
          '${widget.routine.name} · $time · $held of ${widget.routine.moves.length} moves held',
          TextStyles.subhead,
          color: p.fg2,
        ),
      ],
    );
  }

  Widget _playing(BuildContext context, StretchMove move) {
    final p = RepsilonTheme.of(context);
    final player = _player;
    final next = player.nextMove;
    final pauseLabel = player.isPaused ? 'Resume' : 'Pause';
    final controls = ColoredBox(
      color: p.bg,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.md,
          Space.lg,
          Space.md + MediaQuery.paddingOf(context).bottom,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              Glyph.skipBack,
              'Previous move',
              () => _skip(player.skipPrev),
              tint: player.moveIndex > 0 ? p.fg : withAlpha(p.fg2, 0.3),
            ),
            Pressable(
              onTap: _togglePause,
              shape: const CircleBorder(),
              fill: p.accent,
              pressedFill: Shades.pressedTint,
              label: pauseLabel,
              child: SizedBox.square(
                dimension: 56,
                child: Center(
                  child: GlyphIcon(
                    player.isPaused ? Glyph.play : Glyph.pause,
                    color: p.onAccent,
                    size: Sizes.stepperGlyph,
                  ),
                ),
              ),
            ),
            IconButton(
              Glyph.skipForward,
              'Next move',
              () => _skip(player.skipNext),
            ),
          ],
        ),
      ),
    );
    return PageFrame(
      bottom: controls,
      children: [
        NavRow(onBack: _leave),
        Builder(
          builder: (context) => _Fit(
            room:
                MediaQuery.sizeOf(context).height -
                MediaQuery.paddingOf(context).top -
                Sizes.row -
                BottomRoom.of(context),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Txt(
                      widget.routine.name,
                      TextStyles.footnote,
                      color: p.fg2,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Txt(
                    'Move ${player.moveIndex + 1} of ${player.moves.length}',
                    TextStyles.tabularOf(TextStyles.footnote),
                    color: p.fg2,
                  ),
                ],
              ),
              const SizedBox(height: Space.xs),
              ClipPath(
                clipper: const ShapeBorderClipper(shape: StadiumBorder()),
                child: SizedBox(
                  height: 4,
                  child: ColoredBox(
                    color: p.fill,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: player.progressFraction.clamp(0, 1),
                      child: ColoredBox(color: p.accent),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              _Gives(
                144,
                child: FigureSlot(
                  move,
                  height: 240,
                  fill: p.elevated,
                  radius: Radii.lg,
                  padding: Space.sm,
                  playing: true,
                  mirror: player.isSecondSide,
                  time: player.schedule?.pacing == null
                      ? null
                      : () => player.motionSec,
                ),
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  AreaTag(move.targetArea.displayName),
                  if (move.isUnilateral)
                    AreaTag(
                      player.isSecondSide ? 'Side 2' : 'Side 1',
                      accent: false,
                    ),
                ],
              ),
              const SizedBox(height: Space.xs),
              Txt(move.name, TextStyles.title1),
              const SizedBox(height: Space.xs),
              Txt(move.cue, TextStyles.body),
              const SizedBox(height: Space.lg),
              _Gives(
                CountdownRing(player).spare(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.sm),
                  child: Center(child: CountdownRing(player)),
                ),
              ),
              const SizedBox(height: Space.md),
              Container(
                padding: const EdgeInsets.all(Space.sm),
                decoration: BoxDecoration(
                  color: p.fill,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: switch (next) {
                  null => Txt(
                    'Last move',
                    TextStyles.subhead,
                    color: p.accent,
                    align: TextAlign.center,
                  ),
                  final n => Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt('Next', TextStyles.footnote, color: p.fg2),
                            Txt(
                              n.name,
                              TextStyles.weighted(TextStyles.subhead, 600),
                            ),
                            Txt(moveMeta(n), TextStyles.footnote, color: p.fg2),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      FigureSlot(n, height: 40, width: 40, fill: p.elevated),
                    ],
                  ),
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// How much height [child] may lose to keep a [_Fit] on the screen.
class _Gives extends ParentDataWidget<_FitData> {
  const _Gives(this.most, {required super.child});

  final double most;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _FitData;
    if (data.most == most) return;
    data.most = most;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _Fit;
}

class _FitData extends ContainerBoxParentData<RenderBox> {
  double most = 0;
}

/// A column that takes what it lacks to fit in [room] from its [_Gives]
/// children, the first one first. Past that it is taller than [room].
class _Fit extends MultiChildRenderObjectWidget {
  const _Fit({required this.room, required super.children});

  final double room;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFit(room);

  @override
  void updateRenderObject(BuildContext context, _RenderFit renderObject) =>
      renderObject.room = room;
}

class _RenderFit extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FitData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FitData> {
  _RenderFit(this._room);

  double _room;
  set room(double v) {
    if (v == _room) return;
    _room = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _FitData) child.parentData = _FitData();
  }

  @override
  void performLayout() {
    final wide = BoxConstraints.tightFor(width: constraints.maxWidth);
    final all = getChildrenAsList();
    var over = -_room;
    for (final c in all) {
      c.layout(wide, parentUsesSize: true);
      over += c.size.height;
    }
    var y = 0.0;
    for (final c in all) {
      final data = c.parentData! as _FitData;
      final less = min(max(over, 0.0), data.most);
      if (less > 0) {
        over -= less;
        c.layout(
          wide.copyWith(maxHeight: c.size.height - less),
          parentUsesSize: true,
        );
      }
      data.offset = Offset(0, y);
      y += c.size.height;
    }
    size = constraints.constrain(Size(constraints.maxWidth, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// The countdown under way, draining every frame: getting ready or switching
/// sides in fg2, the hold in the accent. A dynamic hold adds an inner ring
/// for the rep under way, a segment per phase, and names the phase and rep.
class CountdownRing extends StatelessWidget {
  const CountdownRing(this.player, {super.key});

  double _size(BuildContext context, double width) => min(
    max(MediaQuery.textScalerOf(context).scale(156), _least(context)),
    width,
  );

  /// The smallest ring that clears its number and the words under it.
  double _least(BuildContext context) {
    final pacing = player.schedule?.pacing;
    final wide = textWidth(context, '00', TextStyles.largeTitle);
    final high = textHeight(context, '00', TextStyles.largeTitle);
    final inside =
        [
              ('Get ready', TextStyles.caption),
              if (pacing != null && pacing.phases.length > 1)
                for (final (phase, _) in pacing.phases)
                  (phase.label, TextStyles.headline),
            ]
            .map((words) {
              final (text, style) = words;
              final w = max(wide, textWidth(context, text, style));
              final h = high + textHeight(context, text, style);
              return sqrt(w * w + h * h);
            })
            .reduce(max);
    final rings = pacing == null ? _Ring.stroke : _Ring.repInset + _Ring.thin;
    return inside + 2 * (rings + Space.xs);
  }

  /// What the ring can lose on a page.
  double spare(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - 2 * Space.lg;
    return max(0, _size(context, width) - _least(context));
  }

  final StretchPlayerState player;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final ready = player.isGettingReady;
    final pacing = player.schedule?.pacing;
    final repPhase = player.repPhase;
    final phase = pacing != null && pacing.phases.length > 1
        ? repPhase?.$2.label
        : null;
    final side = player.span?.side;
    final reps = switch (player.schedule) {
      final s? when pacing != null => s.reps(
        s.spans
            .firstWhere((x) => x.stage == Stage.hold && x.side == side)
            .lengthMs,
      ),
      _ => 0,
    };
    final ring = CustomPaint(
      painter: _Ring(
        left: player.countdownMsLeft / max(player.span?.lengthMs ?? 1, 1),
        color: ready ? p.fg2 : p.accent,
        track: p.fill,
        rep: player.rep,
        pacing: pacing,
        repColor: p.fg,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RollingNumber(
              ready ? player.readyRemaining : player.secondsRemaining,
              TextStyles.tabularOf(TextStyles.largeTitle),
            ),
            if (ready)
              Txt(
                player.isSecondSide ? 'Switch' : 'Get ready',
                TextStyles.caption,
                color: p.fg2,
              )
            else if (phase != null)
              Txt(phase, TextStyles.headline)
            else
              Txt('sec', TextStyles.caption, color: p.fg2),
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: LayoutBuilder(
            builder: (context, c) => SizedBox.square(
              dimension: _size(context, c.biggest.shortestSide),
              child: ring,
            ),
          ),
        ),
        if (pacing != null) ...[
          const SizedBox(height: Space.sm),
          Txt(
            'Rep ${(repPhase?.$1 ?? 0) + 1} of $reps',
            TextStyles.tabularOf(TextStyles.headline),
          ),
        ],
      ],
    );
  }
}

class _Ring extends CustomPainter {
  _Ring({
    required this.left,
    required this.color,
    required this.track,
    required this.rep,
    required this.pacing,
    required this.repColor,
  });

  final double left;
  final Color color;
  final Color track;
  final RepPosition? rep;
  final Pacing? pacing;
  final Color repColor;

  static const stroke = 8.0;
  static const thin = 4.0;
  static const repInset = stroke + 6;

  static double _rad(double deg) => deg * pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    void ring(
      double inset,
      double width,
      Color c,
      double start,
      double sweep,
      StrokeCap cap,
    ) => canvas.drawArc(
      Rect.fromLTWH(
        inset,
        inset,
        size.width - 2 * inset,
        size.height - 2 * inset,
      ),
      _rad(start),
      _rad(sweep),
      false,
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = cap,
    );

    ring(stroke / 2, stroke, track, 0, 360, StrokeCap.butt);
    ring(stroke / 2, stroke, color, -90, 360 * left, StrokeCap.round);
    final r = rep;
    final pc = pacing;
    if (r == null || pc == null) return;
    const inset = repInset + thin / 2;
    final phases = pc.phases;
    final gap = phases.length > 1 ? 4.0 : 0.0;
    var start = -90.0;
    var done = 0.0;
    for (final (phase, sec) in phases) {
      final sweep = 360 * sec / pc.period;
      final filled = phase == r.phase
          ? r.phaseFraction
          : done + sec <= r.repFraction * pc.period + 1e-9
          ? 1.0
          : 0.0;
      ring(inset, thin, track, start + gap / 2, sweep - gap, StrokeCap.butt);
      ring(
        inset,
        thin,
        repColor,
        start + gap / 2,
        (sweep - gap) * filled,
        StrokeCap.butt,
      );
      start += sweep;
      done += sec;
    }
  }

  @override
  bool shouldRepaint(_Ring old) =>
      old.left != left ||
      old.color != color ||
      old.track != track ||
      old.rep != rep ||
      old.pacing != pacing ||
      old.repColor != repColor;
}

/// [n] in [style], each digit rolling down to its next value as it changes,
/// like a clock's: 260 ms to slide, the new digit fading in over 180 ms and
/// the old out over 120 ms. Read as plain text.
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.n, this.style, {super.key});

  final int n;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = '$n';
    final slide = Motion.of(context, const Duration(milliseconds: 260));
    return Semantics(
      container: true,
      label: text,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, c) in text.split('').indexed)
              ClipRect(
                key: ValueKey(text.length - i),
                child: AnimatedSwitcher(
                  duration: slide,
                  transitionBuilder: (child, a) {
                    final incoming = child.key == ValueKey(c);
                    final fade = incoming ? 180 / 260 : 120 / 260;
                    return Eased(
                      animation: a,
                      curve: Motion.easeOutQuart,
                      back: Motion.easeOutQuart.flipped,
                      builder: (rolled, _) => SlideTransition(
                        position: rolled.drive(
                          Tween(
                            begin: Offset(0, incoming ? -1 : 1),
                            end: Offset.zero,
                          ),
                        ),
                        child: FadeTransition(
                          opacity: a.drive(
                            CurveTween(
                              curve: incoming
                                  ? Interval(0, fade)
                                  : Interval(1 - fade, 1),
                            ),
                          ),
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: Txt(c, style, key: ValueKey(c)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
