import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/predict.dart';
import '../log/time.dart';
import '../settings/prefs.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import '../workout/flow.dart';
import '../workout/format.dart';
import '../workout/session.dart';
import '../workout/top_sets.dart';

/// What the workout bar says: the rest left, the line over the next set
/// and the set's weight and reps beside it, the exercise or the day, and
/// the time since the workout started; the rest only while one runs, the
/// time only for a workout with a clock; and how many sets or lines are left.
typedef WorkoutBarText = ({
  String? rest,
  String caption,
  String? detail,
  String next,
  String? elapsed,
  int left,
});

/// Set [setIndex] of [ex] at [weight], else its own, as the bar gives it:
/// "225 lb × 3+", "8 reps" with no weight, "30 s" for a [hold].
String setDetail(Exercise ex, int setIndex, {required bool hold, int? weight}) {
  final reps = ex.scheme.reps;
  final plus = ex.scheme.amrap && setIndex == ex.scheme.sets;
  final count = '$reps${plus ? '+' : ''}';
  return switch (weight ?? ex.weight) {
    _ when hold => '$count s',
    null || 0 => plus ? '$count reps' : plural(reps, 'rep'),
    final w => '${lb(w)} × $count',
  };
}

/// The bar's words for the workout open in [state] at [now], or null with
/// none open.
WorkoutBarText? workoutBarText(AppState state, Prefs prefs, Stamp now) {
  final a = state.active;
  if (a == null) return null;
  if (!a.clock) {
    final left = [
      for (final e in topLines(state, const []))
        if (!a.sets.containsKey(topKey(e))) e,
    ];
    return (
      rest: null,
      caption: 'Top sets',
      detail: null,
      next: left.firstOrNull?.name ?? 'Every line logged',
      elapsed: null,
      left: left.length,
    );
  }
  final rest = restOf(prefs, now);
  final exercises = [
    for (final ex in state.sessionExercises()) prefs.plates.prescribe(ex),
  ];
  final next = nextSet(a, exercises);
  return (
    rest: rest == null || rest.remainingSec <= 0
        ? null
        : clockText(rest.remainingSec),
    caption: next == null ? 'Every set logged' : 'Next set',
    detail: next == null
        ? null
        : setDetail(
            next.ex,
            next.key.setIndex,
            hold: state.builtins.hold(next.ex.id),
            weight: predictWeight(
              state,
              next.ex,
              next.key.setIndex,
              efforts: prefs.efforts(a.id),
            ),
          ),
    next: next?.ex.name ?? a.day.title,
    elapsed: Fmt.minutes(Stamp.secondsBetween(a.startedAt, now)),
    left: [
      for (final ex in exercises)
        for (var i = 1; i <= ex.scheme.sets; i++)
          if (a.at(ex, i) == null) i,
    ].length,
  );
}

/// The next set as the workout notification gives it under the elapsed
/// time: "Bench press · 225 lb × 3+", or null with no workout on a clock.
String? noticeNext(AppState state, Prefs prefs, Stamp now) {
  if (state.active?.clock != true) return null;
  final t = workoutBarText(state, prefs, now)!;
  return [t.next, ?t.detail].join(' · ');
}

/// [builder] over the open workout's words, read again each second while in
/// sight and as the app comes back, and built again only when one of them
/// changed; nothing with no workout open.
class _WorkoutTick extends StatefulWidget {
  const _WorkoutTick(this.state, this.prefs, this.now, this.builder);

  final AppState state;
  final Prefs prefs;
  final Stamp Function() now;
  final Widget Function(BuildContext context, WorkoutBarText t) builder;

  @override
  State<_WorkoutTick> createState() => _WorkoutTickState();
}

class _WorkoutTickState extends State<_WorkoutTick> {
  late final Timer _tick;
  late final AppLifecycleListener _lifecycle;
  WorkoutBarText? _shown;
  var _inSight = true;

  WorkoutBarText? get _text =>
      workoutBarText(widget.state, widget.prefs, widget.now());

  void _read() {
    if (_inSight && _text != _shown) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _read());
    _lifecycle = AppLifecycleListener(onShow: _read);
  }

  @override
  void dispose() {
    _tick.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _inSight = TickerMode.valuesOf(context).enabled;
    final t = _shown = _text;
    return t == null ? const SizedBox.shrink() : widget.builder(context, t);
  }
}

/// What is left of the open workout, on Home's card: its sets, the time so
/// far, the rest left and the next set.
class WorkoutLeft extends StatelessWidget {
  const WorkoutLeft({
    super.key,
    required this.state,
    required this.prefs,
    required this.now,
  });

  final AppState state;
  final Prefs prefs;
  final Stamp Function() now;

  @override
  Widget build(BuildContext context) =>
      _WorkoutTick(state, prefs, now, (context, t) {
        final p = RepsilonTheme.of(context);
        final clock = state.active!.clock;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.xs,
          children: [
            if (t.left > 0 || clock)
              BesideOrUnder(
                lead: Txt(
                  [
                    if (t.left > 0)
                      '${plural(t.left, clock ? 'set' : 'line')} left',
                    ?t.elapsed,
                  ].join(' · '),
                  TextStyles.tabularOf(TextStyles.subhead),
                  color: p.fg2,
                ),
                trail: switch (t.rest) {
                  final r? => Txt(
                    'Rest $r',
                    TextStyles.tabularOf(
                      TextStyles.weighted(TextStyles.subhead, 600),
                    ),
                    color: p.accent,
                  ),
                  null => const SizedBox.shrink(),
                },
              ),
            Txt(
              t.left == 0
                  ? (clock ? t.caption : t.next)
                  : 'Next: ${[t.next, ?t.detail].join(' · ')}',
              TextStyles.body,
            ),
          ],
        );
      });
}

/// The open workout, on a bar over the tab bar as wide and as tall as it,
/// on the same glass: the rest left, the next set and the time so far. A tap
/// opens the workout page.
class WorkoutBar extends StatelessWidget {
  const WorkoutBar({
    super.key,
    required this.state,
    required this.prefs,
    required this.now,
    required this.onOpen,
  });

  final AppState state;
  final Prefs prefs;
  final Stamp Function() now;
  final VoidCallback onOpen;

  /// How far the bar's text shrinks so its two lines fit its height and
  /// each line its width beside the rest and the time: the largest share
  /// that fits, found by halving, never below 100% text. A name still too
  /// wide there ends in an ellipsis.
  double _fit(BuildContext context, WorkoutBarText t) {
    const room = Sizes.tabBar - Space.xs * 2;
    final scaler = MediaQuery.textScalerOf(context);
    final inner =
        MediaQuery.sizeOf(context).width - Space.lg * 2 - Space.xl * 2;
    double size(TextStyle s) => s.fontSize!;
    final floor = [
      TextStyles.footnote,
      TextStyles.headline,
    ].map((s) => size(s) / scaler.scale(size(s))).reduce(math.max);
    bool fits(double k) {
      final over = _shrunk(TextStyles.footnote, k);
      final name = _shrunk(TextStyles.headline, k);
      final beside = [
        if (t.rest case final r?)
          textWidth(context, r, TextStyles.tabularOf(name)) + Space.md,
        if (t.elapsed case final e?)
          textWidth(
                context,
                e,
                TextStyles.tabularOf(_shrunk(TextStyles.subhead, k)),
              ) +
              Space.md,
      ].fold(0.0, (a, b) => a + b);
      final width = inner - beside;
      return textHeight(context, _over(t), over) +
                  textHeight(context, t.next, name) <=
              room &&
          textWidth(context, _over(t), over) <= width &&
          textWidth(context, t.next, name) <= width;
    }

    if (fits(1)) return 1;
    var (lo, hi) = (floor, 1.0);
    for (var i = 0; i < 12; i++) {
      final mid = (lo + hi) / 2;
      (lo, hi) = fits(mid) ? (mid, hi) : (lo, mid);
    }
    return lo;
  }

  static String _over(WorkoutBarText t) => t.detail ?? t.caption;

  static TextStyle _shrunk(TextStyle s, double k) =>
      k == 1 ? s : s.copyWith(fontSize: s.fontSize! * k);

  @override
  Widget build(BuildContext context) => _WorkoutTick(state, prefs, now, _bar);

  Widget _bar(BuildContext context, WorkoutBarText t) {
    final p = RepsilonTheme.of(context);
    final k = _fit(context, t);
    final said = [
      if (t.rest case final r?) 'Rest $r',
      '${t.caption}: ${t.next}',
      ?t.detail,
      ?t.elapsed,
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: SizedBox(
        height: Sizes.tabBar,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const GlassBar(shape: Radii.control),
            Pressable(
              onTap: onOpen,
              pressedFill: p.fillPressed,
              label: 'Open workout. $said',
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.xl),
                  child: Row(
                    spacing: Space.md,
                    children: [
                      SwapFade(
                        child: switch (t.rest) {
                          final r? => Txt(
                            r,
                            TextStyles.tabularOf(
                              _shrunk(TextStyles.headline, k),
                            ),
                            color: p.accent,
                            key: const ValueKey('rest'),
                          ),
                          null => const SizedBox.shrink(key: ValueKey('none')),
                        },
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt(
                              _over(t),
                              _shrunk(TextStyles.footnote, k),
                              color: p.fg2,
                              maxLines: 1,
                            ),
                            Txt(
                              t.next,
                              _shrunk(TextStyles.headline, k),
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ),
                      if (t.elapsed case final e?)
                        Txt(
                          e,
                          TextStyles.tabularOf(_shrunk(TextStyles.subhead, k)),
                          color: p.fg2,
                          maxLines: 1,
                        ),
                    ],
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
