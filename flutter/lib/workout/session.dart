import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/plates.dart';
import '../engine/program.dart';
import '../engine/warmup.dart';
import '../form_ui/form_view.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/load.dart';
import '../log/predict.dart';
import '../log/stats.dart';
import '../log/strength_state.dart';
import '../log/time.dart';
import '../ui/celebration.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/haptics.dart';
import '../ui/icons.dart';
import '../ui/step_pill.dart';
import '../ui/theme.dart';
import 'flow.dart';
import 'format.dart';
import 'parts.dart';

part 'set_bar.dart';

const checkSize = Sizes.tapTarget;
const _setCol = 32.0;
const _weightCol = 76.0;
const _repsCol = 60.0;
const _rpeCol = 56.0;
const _caret = 2.0;
final _rpeInput = RegExp(r'^(10|[1-9](\.5?)?)?$');

/// A set row's column widths: each its size at 100% text, grown to hold its
/// widest number and its header at a larger text size.
typedef Cols = ({double set, double weight, double reps, double rpe});

/// A number field's column: [min] wide, or as wide as [sample] in the field
/// or its [header] above it needs.
double fieldCol(BuildContext c, double min, String sample, String header) => [
  min,
  textWidth(c, sample, TextStyles.tabularOf(TextStyles.body)) +
      Space.md * 2 +
      _caret,
  textWidth(c, header, TextStyles.caption) + Space.md,
].reduce(math.max);

Cols setCols(
  BuildContext c, {
  bool oneSided = false,
  bool hold = false,
  bool amrap = false,
}) => (
  set: [
    _setCol,
    textWidth(c, '0+', TextStyles.tabularOf(TextStyles.headline)),
    textWidth(c, 'Set', TextStyles.caption),
  ].reduce(math.max),
  weight: fieldCol(c, _weightCol, '000', 'lb'),
  reps: oneSided
      ? fieldCol(c, _repsCol, hold ? '000' : '00+', 'Reps') + markWidth(c)
      : fieldCol(c, _repsCol, hold ? '000' : (amrap ? '00+' : '00'), 'Reps'),
  rpe: fieldCol(c, _rpeCol, '9.5', 'RPE'),
);

/// How wide [parts] lie in a set row, [Space.md] apart.
double rowWidth(List<double> parts) =>
    parts.fold(0.0, (a, b) => a + b) + Space.md * (parts.length - 1);

/// Whether a set row [maxWidth] wide keeps its RPE field behind the Add RPE
/// toggle: too narrow for every field at 100% text or for its [cols] as
/// drawn, or text above 130%.
bool rpeTucked(BuildContext c, double maxWidth, bool oneSided, Cols cols) =>
    largeText(c) ||
    maxWidth <
        rowWidth([
          _setCol,
          _weightCol,
          _repsCol,
          if (oneSided) _repsCol,
          _rpeCol,
          checkSize,
        ]) ||
    maxWidth <
        rowWidth([cols.set, cols.weight, cols.reps, cols.rpe, checkSize]);

/// Whether a one-sided row [maxWidth] wide puts its R field on a line of its
/// own: it cannot hold both reps fields in line, nor a one-sided [hold]'s
/// timer after each.
bool rightTucked(double maxWidth, Cols cols, bool rpeTucked, bool hold) =>
    maxWidth <
    rowWidth([
      cols.set,
      cols.weight,
      cols.reps,
      cols.reps,
      checkSize,
      if (!rpeTucked) cols.rpe,
      if (hold) ...[checkSize, checkSize],
    ]);

/// Whether a one-sided hold's row [maxWidth] wide puts each side's timer on
/// a line of its own under its field.
bool timerTucked(double maxWidth, Cols cols, bool rpeTucked) =>
    maxWidth <
    rowWidth([
      cols.set,
      cols.weight,
      cols.reps,
      checkSize,
      checkSize,
      if (!rpeTucked) cols.rpe,
    ]);

typedef OnLog = void Function(
  Exercise ex,
  int set,
  int weight,
  int reps,
  double? rpe,
  int? right,
  bool maxAttempt,
);

/// A workout in progress: its day, the minutes since it started, and a block
/// per exercise under one step pill; the next set in the bar ([_SetBar]), or
/// End workout once every set is logged.
class SessionScreen extends StatelessWidget {
  const SessionScreen({
    super.key,
    required this.state,
    required this.now,
    required this.rest,
    required this.plates,
    required this.showPlates,
    required this.warmups,
    required this.undo,
    required this.onLog,
    required this.onClear,
    required this.onEditWeight,
    required this.onSwap,
    required this.onSkipRest,
    required this.onEnd,
    required this.onUseSuggestion,
    this.startWeights = const {},
    this.efforts = const {},
    this.lighter,
    this.onLighter,
    this.onBack,
    this.formSeen,
    this.onFormSeen,
    this.onWheelHint,
  });

  final AppState state;
  final Stamp now;
  final Rest? rest;
  final Plates plates;
  final bool showPlates;
  final bool warmups;
  final Widget undo;
  final OnLog onLog;
  final void Function(Exercise, int) onClear;
  final ValueChanged<Exercise> onEditWeight;
  final ValueChanged<Exercise> onSwap;
  final VoidCallback onSkipRest;
  final VoidCallback onEnd;
  final void Function(Exercise, int) onUseSuggestion;
  final VoidCallback? onBack;

  /// The weights set this workout for swapped-in exercises that have none
  /// logged, by exercise and tier; nothing in the log holds them.
  final Map<(String, Tier), int> startWeights;

  /// The lifts whose form has opened once, for a noob; null for anyone else.
  /// The next set's lift opens its form when it is not among
  /// them, and [onFormSeen] then gets it.
  final Set<String>? formSeen;
  final ValueChanged<String>? onFormSeen;

  /// Set until the next set's weight has shown once that a drag turns it.
  final VoidCallback? onWheelHint;

  /// The effort check's weight for the sets after the set it rated, by
  /// exercise and tier: that set's index and the weight.
  final Efforts efforts;

  /// The lower weight to offer for the sets left after a missed one, and
  /// what takes it.
  final int? Function(Exercise)? lighter;
  final void Function(Exercise, int)? onLighter;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final a = state.active!;
    final exercises = state.sessionExercises().map(plates.prescribe).toList();
    final up = nextSet(a, exercises);
    final next = up?.key;
    final formOnce = switch ((next, formSeen)) {
      ((:final exercise, tier: _, setIndex: _)?, final seen?)
          when !seen.contains(exercise) =>
        exercise,
      _ => null,
    };
    final model = state.strengthModel();
    final r = rest;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final offer = up == null || keyboard > 0 ? null : lighter?.call(up.ex);
    final end = PillButton('End workout', onEnd);
    final page = WorkoutPage(
      overlay: undo,
      bottom: BottomBar(
        children: [
          SwapFade(
            child: up == null
                ? _EndInBar(end, key: const ValueKey('end'))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwapFade(
                        child: offer == null
                            ? const SizedBox(width: double.infinity)
                            : Container(
                                key: const ValueKey('lighter'),
                                width: double.infinity,
                                padding: const EdgeInsets.only(
                                  bottom: Space.md,
                                ),
                                child: Suggestion(
                                  offer,
                                  () => onLighter?.call(up.ex, offer),
                                  text: 'Go lighter from here?',
                                ),
                              ),
                      ),
                      _SetBar(
                        sets: up.ex.scheme.sets,
                        rest: r != null && r.remainingSec > 0 ? r : null,
                        onSkipRest: onSkipRest,
                        onWheelHint: onWheelHint,
                        keyboard: keyboard,
                      ),
                    ],
                  ),
          ),
        ],
      ),
      children: [
        workoutTop(onBack),
        PageTitle(a.day.title, maxLines: 2, header: true),
        const SizedBox(height: Space.xs),
        Txt(
          Fmt.minutes(Stamp.secondsBetween(a.startedAt, now)),
          TextStyles.tabularOf(TextStyles.subhead),
          color: p.fg2,
        ),
        StepPillHost(
          surface: p.bg,
          bleed: Space.sm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final ex in exercises) ...[
                const SizedBox(height: Space.x3),
                ExerciseBlock(
                  key: ValueKey((ex.id, ex.tier)),
                  state: state,
                  ex: ex,
                  next: next,
                  plates: plates,
                  showPlates: showPlates,
                  warmups: warmups,
                  suggested: switch (state.strengthSuggestion(ex, model)) {
                    final w? when state.shouldSuggest(ex, w) => w,
                    _ => null,
                  },
                  onLog: onLog,
                  onClear: onClear,
                  onEditWeight: onEditWeight,
                  onSwap: onSwap,
                  onUseSuggestion: onUseSuggestion,
                  start: startWeights[(ex.id, ex.tier)],
                  formOnce: formOnce == ex.id && next?.tier == ex.tier,
                  onFormSeen: () => onFormSeen?.call(ex.id),
                  effort: efforts[(ex.id, ex.tier)],
                ),
              ],
            ],
          ),
        ),
        if (up != null) ...[const SizedBox(height: Space.x3), end],
      ],
    );
    return _NextSet(next, child: page);
  }
}

/// The first set of [exercises] the open workout [a] has not logged, and
/// its exercise; null once every one is.
({Exercise ex, SetKey key})? nextSet(
  ActiveSession a,
  List<Exercise> exercises,
) {
  for (final ex in exercises) {
    for (var i = 1; i <= ex.scheme.sets; i++) {
      if (a.at(ex, i) == null) {
        return (ex: ex, key: (exercise: ex.id, tier: ex.tier, setIndex: i));
      }
    }
  }
  return null;
}

/// The running rest: the time left and Skip rest over a draining bar, the
/// time alone when [brief].
class RestBar extends StatelessWidget {
  const RestBar(this.rest, this.onSkip, {super.key, this.brief = false});

  static const skipText = 'Skip rest';

  final Rest rest;
  final VoidCallback onSkip;
  final bool brief;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final left = clockText(rest.remainingSec);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: [
        BesideOrUnder(
          lead: Txt(
            brief ? left : 'Rest $left',
            TextStyles.tabularOf(TextStyles.title2),
            maxLines: 1,
          ),
          trail: SmallPill(skipText, onSkip),
        ),
        SizedBox(
          height: 4,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: p.fillPressed,
              shape: const StadiumBorder(),
            ),
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: (rest.remainingSec / math.max(rest.totalSec, 1))
                  .clamp(0.0, 1.0),
              child: ColoredBox(color: p.accent),
            ),
          ),
        ),
      ],
    );
  }
}

/// Plates per side for [weight], or that the plates cannot make it.
class PlateLine extends StatelessWidget {
  const PlateLine(this.plates, this.weight, {super.key, this.style});

  final Plates plates;
  final int weight;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Txt(
    plates.perSideLabel(weight) ?? 'Not loadable with your plates',
    TextStyles.tabularOf(style ?? TextStyles.footnote),
    color: RepsilonTheme.of(context).fg2,
    maxLines: 1,
  );
}

/// Add RPE, or Hide RPE while [shown], for [name]'s sets.
class RpeToggle extends StatelessWidget {
  const RpeToggle(this.shown, this.name, this.onToggle, {super.key});

  final bool shown;
  final String name;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final label = shown ? 'Hide RPE' : 'Add RPE';
    return Pressable(
      onTap: onToggle,
      label: '$label for $name',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            child: ExcludeSemantics(
              child: Txt(
                label,
                TextStyles.subhead,
                color: RepsilonTheme.of(context).accent,
                maxLines: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One exercise of a workout in progress: its name, scheme and weight, Swap,
/// the column headers, warm-ups and set rows.
class ExerciseBlock extends StatefulWidget {
  const ExerciseBlock({
    super.key,
    required this.state,
    required this.ex,
    required this.next,
    required this.plates,
    required this.showPlates,
    required this.warmups,
    required this.suggested,
    required this.onLog,
    required this.onClear,
    required this.onEditWeight,
    required this.onSwap,
    required this.onUseSuggestion,
    this.start,
    this.formOnce = false,
    this.onFormSeen,
    this.effort,
  });

  final AppState state;
  final Exercise ex;
  final SetKey? next;
  final Plates plates;
  final bool showPlates;
  final bool warmups;
  final int? suggested;
  final OnLog onLog;
  final void Function(Exercise, int) onClear;
  final ValueChanged<Exercise> onEditWeight;
  final ValueChanged<Exercise> onSwap;
  final void Function(Exercise, int) onUseSuggestion;

  /// The weight set for an exercise with none of its own, for its empty
  /// sets.
  final int? start;

  /// Whether its form opens by itself, then running [onFormSeen].
  final bool formOnce;
  final VoidCallback? onFormSeen;

  /// The set the effort check rated and the weight the sets after it start
  /// at, until another set is logged.
  final (int, int)? effort;

  @override
  State<ExerciseBlock> createState() => _ExerciseBlockState();
}

class _ExerciseBlockState extends State<ExerciseBlock> {
  bool _showRpe = false;
  (AppState, String)? _bestFor;
  int? _past;
  double? _dayBodyWeight;
  double? _lastRpe;
  List<SetLogged> _held = const [];
  final _typed = <int, int>{};
  (AppState, int?, (int, int)?, Map<int, Guess>)? _guesses;

  /// Set [i]'s gray weight and reps: [predictSet], which for an exercise
  /// with no weight falls back to the nearest weight typed above it, else
  /// [ExerciseBlock.start].
  Guess _guess(int i) {
    final state = widget.state;
    final start = widget.start;
    final effort = widget.effort;
    if (_guesses case (final s, final w, final e, _)
        when !identical(s, state) || w != start || e != effort) {
      _guesses = null;
    }
    final cache = (_guesses ??= (state, start, effort, {})).$4;
    return cache[i] ??= predictSet(
      state,
      widget.ex,
      i,
      fallback: () {
        for (var j = i - 1; j >= 1; j--) {
          if (_typed[j] case final w?) return w;
        }
        return start;
      }(),
      efforts: {(widget.ex.id, widget.ex.tier): ?effort},
    );
  }

  void _bests(AppState state, String ex, bool hold) {
    if (_bestFor case (final s, final e) when identical(s, state) && e == ex) {
      return;
    }
    _bestFor = (state, ex);
    _past = state.pastBest(ex);
    _dayBodyWeight = switch (state.active) {
      final a? => state.snapshotBodyweight(a.startedAt),
      null => null,
    };
    _lastRpe = [
      for (final r in state.records)
        for (final x in r.sets)
          if (x.exercise == ex) ?x.rpe,
      for (final s in state.active?.sets.values ?? const <LoggedSet>[])
        if (s.event.exercise == ex) ?s.event.rpe,
    ].lastOrNull;
    _held = hold
        ? [
            for (final r in state.records)
              for (final x in r.sets)
                if (x.exercise == ex) x,
          ]
        : const [];
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final ExerciseBlock(:state, :ex, :plates, :showPlates) = widget;
    final sets = state.active?.sets ?? const <SetKey, LoggedSet>{};
    final barbell = state.builtins.barbell(ex.id);
    final weightText = TextStyles.tabularOf(TextStyles.title3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BesideOrUnder(
          lead: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(ex.name, TextStyles.title3),
              Txt(detail(ex), TextStyles.footnote, color: p.fg2),
              if (ex.swappedFrom case final from?)
                Txt(
                  'In place of ${state.name(from)}',
                  TextStyles.footnote,
                  color: p.fg2,
                  maxLines: 1,
                ),
              if (barbell && showPlates && ex.weight != null)
                PlateLine(plates, ex.weight!),
            ],
          ),
          trail: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: Space.sm),
                child: SmallPill('Swap', () => widget.onSwap(ex)),
              ),
              if (ex.swappedFrom != null && ex.weight != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: Space.lg),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Txt(
                        targetText(ex.weight!),
                        weightText,
                        color: p.fg2,
                      ),
                    ),
                  ),
                )
              else
                Flexible(
                  child: Pressable(
                    onTap: () => widget.onEditWeight(ex),
                    label: 'Change ${ex.name} weight',
                    child: SizedBox(
                      height: Sizes.tapTarget,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: Space.lg,
                        ),
                        child: Center(
                          widthFactor: 1,
                          child: ExcludeSemantics(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Txt(
                                switch (ex.weight ?? widget.start) {
                                  final w? => targetText(w),
                                  null => 'Set weight',
                                },
                                weightText,
                                color: p.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        FormToggle(ex.id, open: widget.formOnce, onOpened: widget.onFormSeen),
        if (widget.suggested case final w?)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              top: Space.xs,
              end: Space.sm,
            ),
            child: Suggestion(
              w,
              () => widget.onUseSuggestion(ex, w),
              text: recentEasy,
            ),
          ),
        const SizedBox(height: Space.sm),
        LayoutBuilder(
          builder: (context, box) => _rows(context, box.maxWidth, sets),
        ),
      ],
    );
  }

  Widget _rows(
    BuildContext context,
    double maxWidth,
    Map<SetKey, LoggedSet> sets,
  ) {
    final p = RepsilonTheme.of(context);
    final ExerciseBlock(:state, :ex, :plates, :showPlates) = widget;
    final oneSided = state.builtins.oneSided(ex.id);
    final hold = state.builtins.hold(ex.id);
    _bests(state, ex.id, hold);
    final cols = setCols(
      context,
      oneSided: oneSided,
      hold: hold,
      amrap: ex.scheme.amrap,
    );
    final tucked = rpeTucked(context, maxWidth, oneSided || hold, cols);
    final right = rightTucked(maxWidth, cols, tucked, oneSided && hold);
    final timers = oneSided && hold && timerTucked(maxWidth, cols, tucked);
    final leftTimer = oneSided && hold && !timers;
    final header = [
      cols.set,
      cols.weight,
      cols.reps,
      if (leftTimer) checkSize,
      if (oneSided && !right) cols.reps,
      if (hold && !right) checkSize,
      textWidth(context, 'Hide RPE', TextStyles.subhead),
    ];
    final ownRow = tucked && maxWidth < rowWidth(header) + Space.sm * 2;
    final toggle = RpeToggle(
      _showRpe,
      ex.name,
      () => setState(() => _showRpe = !_showRpe),
    );
    Widget head(String text, double width, {bool end = true}) => SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsetsDirectional.only(end: end ? Space.md : 0),
        child: Txt(
          text,
          TextStyles.caption,
          color: p.fg2,
          maxLines: 1,
          align: end ? TextAlign.end : null,
        ),
      ),
    );
    final plateSet = state.builtins.barbell(ex.id) && showPlates
        ? plates
        : null;
    final warm = <int, int>{};
    if (widget.warmups && warmsUp(ex) && ex.weight != null) {
      for (final (w, r) in warmupSets(ex.weight!, bar: plates.bar)) {
        warm.putIfAbsent(plates.round(w), () => r);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ownRow)
          Align(alignment: AlignmentDirectional.centerEnd, child: toggle),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Row(
            spacing: Space.md,
            children: [
              head('Set', cols.set, end: false),
              head('lb', cols.weight),
              head(hold ? 'Sec' : 'Reps', cols.reps),
              if (leftTimer) const SizedBox(width: checkSize),
              if (oneSided && !right) SizedBox(width: cols.reps),
              if (hold && !right) const SizedBox(width: checkSize),
              if (!tucked)
                head('RPE', cols.rpe)
              else if (!ownRow)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: toggle,
                  ),
                ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.sm,
          children: [
            if (warm.isNotEmpty)
              Warmups(
                key: ValueKey(('warm', state.active?.id)),
                name: ex.name,
                sets: warm,
                cols: cols,
                plates: showPlates ? plates : null,
              ),
            for (var i = 1; i <= ex.scheme.sets; i++)
              SetRow(
                index: i,
                amrap: ex.scheme.amrap && i == ex.scheme.sets,
                targetReps: ex.scheme.reps,
                defaultWeight: _guess(i).weight,
                defaultReps: _guess(i).reps,
                weightStep: state.step(ex.id).abs(),
                nearRpe: _lastRpe,
                onWeight: (w) => setState(() {
                  _guesses = null;
                  if (w == null) {
                    _typed.remove(i);
                  } else {
                    _typed[i] = w;
                  }
                }),
                logged: state.active?.at(ex, i)?.event,
                kept: (state.active?.keyAt(ex, i).exercise ?? ex.id) != ex.id,
                current:
                    widget.next ==
                    (exercise: ex.id, tier: ex.tier, setIndex: i),
                exName: ex.name,
                plates: plateSet,
                plateWeight: ex.weight,
                cols: cols,
                rpeTucked: tucked,
                rpeShown: _showRpe,
                oneSided: oneSided,
                hold: hold,
                rightTucked: right,
                timerTucked: timers,
                onLog: (w, r, rpe, side, max) =>
                    widget.onLog(ex, i, w, r, rpe, side, max),
                onClear: () => widget.onClear(ex, i),
                best: switch (_past) {
                  final past? => bestSoFar(
                    past,
                    sets,
                    ex.id,
                    (exercise: ex.id, tier: ex.tier, setIndex: i),
                    state.builtins,
                    state.exerciseMeta,
                    _dayBodyWeight,
                  ),
                  null => null,
                },
                loadOf: (w) => effectiveLoad(
                  state.builtins,
                  ex.id,
                  w.toDouble(),
                  null,
                  _dayBodyWeight,
                  state.exerciseMeta[ex.id],
                ),
                holdRecord: hold
                    ? (w, sec) => holdRecord(
                        [
                          ..._held,
                          for (final MapEntry(:key, :value) in sets.entries)
                            if (key !=
                                    (
                                      exercise: ex.id,
                                      tier: ex.tier,
                                      setIndex: i,
                                    ) &&
                                value.event.exercise == ex.id)
                              value.event,
                        ],
                        w,
                        sec,
                      )
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}

/// The round check that ends a row. Each state has its own shape, so none
/// needs its color: an empty ring until [done], a check in a thick accent
/// ring on the [current] set, a check alone once done, and a check on a red
/// disc when done [short] of its target.
class DoneCheck extends StatelessWidget {
  const DoneCheck(
    this.onTap, {
    super.key,
    required this.label,
    required this.done,
    this.short = false,
    this.current = false,
    this.writes = true,
  });

  final VoidCallback onTap;
  final String label;
  final bool done;
  final bool short;
  final bool current;
  final bool writes;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Pressable(
      onTap: onTap,
      writes: writes,
      shape: const CircleBorder(),
      fill: short ? withAlpha(p.red, 0.18) : Shades.clear,
      border: current
          ? p.accent
          : done
          ? null
          : p.edge,
      borderWidth: current ? Sizes.focusRing : Sizes.hairline,
      label: label,
      scale: Motion.smallPressScale,
      child: SizedBox.square(
        dimension: checkSize,
        child: done || current
            ? Center(
                child: GlyphIcon(Glyph.check, color: short ? p.red : p.fg2),
              )
            : null,
      ),
    );
  }
}

/// The warm-up [sets] before an exercise, weight to reps, and one check for
/// all of them, which folds them to a line and unfolds them again. It lives
/// only on screen: a warm-up is never logged.
class Warmups extends StatefulWidget {
  const Warmups({
    super.key,
    required this.name,
    required this.sets,
    required this.cols,
    required this.plates,
  });

  final String name;
  final Map<int, int> sets;
  final Cols cols;
  final Plates? plates;

  @override
  State<Warmups> createState() => _WarmupsState();
}

class _WarmupsState extends State<Warmups> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final Warmups(:name, :sets, :cols, :plates) = widget;
    final num = TextStyles.tabularOf(TextStyles.body);
    Widget cell(String text, double width) => SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: Space.md),
        child: Txt(text, num, color: p.fg2, align: TextAlign.end),
      ),
    );
    Widget row(int weight, int reps) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: Space.md,
          children: [
            SizedBox(
              width: cols.set,
              child: Txt('W', TextStyles.headline, color: p.fg2),
            ),
            cell('$weight', cols.weight),
            cell('$reps', cols.reps),
          ],
        ),
        if (plates?.perSideLabel(weight) case final l?)
          Padding(
            padding: EdgeInsetsDirectional.only(start: cols.set + Space.md),
            child: Txt(
              l,
              TextStyles.tabularOf(TextStyles.footnote),
              color: p.fg2,
              maxLines: 1,
            ),
          ),
      ],
    );
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Disclosed(
                open: !_done,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.sm,
                  children: [
                    for (final MapEntry(key: w, value: r) in sets.entries)
                      row(w, r),
                  ],
                ),
              ),
              Disclosed(
                open: _done,
                child: SizedBox(
                  width: double.infinity,
                  child: Txt(
                    plural(sets.length, 'warm-up'),
                    TextStyles.body,
                    color: p.fg2,
                  ),
                ),
              ),
            ],
          ),
        ),
        DoneCheck(
          () => setState(() => _done = !_done),
          label: '${_done ? 'Undo' : 'Done'} $name warm-ups',
          done: _done,
          writes: false,
        ),
      ],
    );
  }
}

/// One set: its weight and reps, prefilled from the prescription, an
/// optional RPE, and a check that logs or clears it. A one-sided move's reps
/// are L and R fields; a hold's are seconds with a timer beside them.
class SetRow extends StatefulWidget {
  const SetRow({
    super.key,
    required this.index,
    required this.amrap,
    required this.targetReps,
    required this.defaultWeight,
    this.defaultReps,
    this.weightStep = 0,
    this.nearRpe,
    required this.logged,
    required this.current,
    required this.exName,
    required this.plates,
    required this.plateWeight,
    required this.cols,
    required this.onLog,
    required this.onClear,
    this.onWeight,
    this.rpeTucked = false,
    this.rpeShown = false,
    this.oneSided = false,
    this.hold = false,
    this.rightTucked = false,
    this.timerTucked = false,
    this.best,
    this.loadOf = _plainLoad,
    this.holdRecord,
    this.kept = false,
  });

  final int index;
  final bool amrap;
  final int targetReps;

  /// The weight and reps shown gray until typed over, and logged as shown
  /// by the check; [defaultReps] is [targetReps] when null.
  final int? defaultWeight;
  final int? defaultReps;

  /// The lift's plate step; 0 for a hold.
  final int weightStep;

  /// The RPE last logged for this lift, which its RPE wheel starts beside.
  final double? nearRpe;
  final SetLogged? logged;
  final bool current;
  final String exName;
  final Plates? plates;
  final int? plateWeight;
  final Cols cols;
  final void Function(
    int weight,
    int reps,
    double? rpe,
    int? right,
    bool maxAttempt,
  )
  onLog;
  final VoidCallback onClear;

  /// The weight typed in this set's box, or null when it is cleared.
  final ValueChanged<int?>? onWeight;
  final bool rpeTucked;
  final bool rpeShown;
  final bool oneSided;
  final bool hold;
  final bool rightTucked;
  final bool timerTucked;

  /// The best estimate so far, this workout's other sets included; a set
  /// past it is a record. None for a lift never logged before.
  final int? best;
  final double? Function(int weight) loadOf;

  /// A hold's record check instead of [best]: longer or heavier than every
  /// earlier hold.
  final bool Function(int weight, int seconds)? holdRecord;

  /// [logged] is a set kept from the exercise this slot held before a swap:
  /// its fields are read-only, and it can only be cleared.
  final bool kept;

  @override
  State<SetRow> createState() => _SetRowState();
}

class _SetRowState extends State<SetRow> with SingleTickerProviderStateMixin {
  late String _w;
  late String _r;
  late String _rr;
  late String _e;
  late bool _max;
  final _rowKeys = List.generate(4, (_) => GlobalKey<NumberFieldState>());
  late final _ticker = createTicker(_tick);
  bool _timingRight = false;
  bool _buzzed = false;
  final _checkKey = GlobalKey();

  /// The fields as they were when the check logged them, which an undo
  /// brings back.
  (String, String, String, String, bool)? _draft;

  /// The bar's fields, kept as the bar changes shape around one being typed
  /// in.
  final _barKeys = List.generate(4, (_) => GlobalKey<NumberFieldState>());
  _LiveSet? _live;

  /// The number passing in the bar while a finger turns it, and which of
  /// [_barKeys] it is: shown here, clear of the finger, until it lands.
  (int, String)? _passing;

  SetLogged? get _logged => widget.logged;
  int? get _loggedLeft => _logged?.left ?? _logged?.count;

  int get _guessR => widget.defaultReps ?? widget.targetReps;

  String _initW() => _logged?.weight.toString() ?? '';
  String _initR() => _loggedLeft?.toString() ?? '';
  String _initRr() => _logged?.right?.toString() ?? '';
  String _initE() => switch (_logged?.rpe) {
    final r? => rpeText(r),
    null => '',
  };

  @override
  void initState() {
    super.initState();
    _w = _initW();
    _r = _initR();
    _rr = _initRr();
    _e = _initE();
    _max = _logged?.maxAttempt ?? false;
  }

  @override
  void didUpdateWidget(SetRow old) {
    super.didUpdateWidget(old);
    final was = old.logged;
    if (was != null && _logged == null) {
      final (w, r, rr, e, max) = _draft ?? ('', '', '', '', false);
      _w = w;
      _r = r;
      _rr = rr;
      _e = e;
      _max = max;
      return;
    }
    if (was?.weight != _logged?.weight) _w = _initW();
    if ((was?.left ?? was?.count) != _loggedLeft) _r = _initR();
    if (was?.right != _logged?.right) _rr = _initRr();
    if (was?.rpe != _logged?.rpe) _e = _initE();
    if (was?.maxAttempt != _logged?.maxAttempt) {
      _max = _logged?.maxAttempt ?? false;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final held = '${elapsed.inSeconds}';
    setState(() {
      if (_timingRight) {
        _rr = held;
      } else {
        _r = held;
      }
    });
    if (!_buzzed && elapsed.inSeconds >= widget.targetReps) {
      _buzzed = true;
      Haptics.vibrate();
    }
  }

  /// Seconds set by hand end the timer that would write over them.
  void _byHand(bool right) {
    if (_timingRight == right) _ticker.stop();
  }

  void _time(bool right) {
    final running = _ticker.isActive && _timingRight == right;
    _ticker.stop();
    if (running) {
      setState(() {});
      return;
    }
    setState(() {
      _timingRight = right;
      _buzzed = false;
    });
    _ticker.start();
  }

  int? _weight() => int.tryParse(_w) ?? _logged?.weight ?? widget.defaultWeight;
  int _reps() => int.tryParse(_r) ?? _loggedLeft ?? _guessR;
  int? _right() =>
      widget.oneSided ? int.tryParse(_rr) ?? _logged?.right ?? _reps() : null;
  double? _rpe() => double.tryParse(_e);

  void _commit() {
    final l = _logged;
    if (l == null) return;
    final wt = _weight() ?? l.weight;
    final rp = _reps();
    if (wt != l.weight ||
        rp != _loggedLeft ||
        _right() != l.right ||
        _rpe() != l.rpe ||
        _max != l.maxAttempt) {
      Haptics.mediumImpact();
    }
    widget.onLog(wt, rp, _rpe(), _right(), _max);
  }

  /// Logs or clears the set, or opens its weight when it has none. [from] is
  /// the button tapped, here or in the bar, which a record bursts from.
  void _check(GlobalKey from) {
    FocusManager.instance.primaryFocus?.unfocus();
    final wt = _weight();
    if (_logged != null) {
      Haptics.heavyImpact();
      _draft = null;
      widget.onClear();
    } else if (wt == null) {
      (from == _checkKey ? _rowKeys : _barKeys)[0].currentState?.open();
    } else {
      _ticker.stop();
      final reps = _reps();
      final right = _right();
      final low = math.min(reps, right ?? reps);
      final record = switch (widget.holdRecord) {
        final held? => held(wt, low),
        null => isRecord(widget.best, widget.loadOf(wt), low),
      };
      if (record) _celebrate(wt, reps, right, from);
      _draft = (_w, _r, _rr, _e, _max);
      Haptics.mediumImpact();
      widget.onLog(wt, reps, _rpe(), right, _max);
    }
  }

  void _celebrate(int wt, int reps, int? right, GlobalKey from) {
    final w = widget;
    final count =
        '× ${repsText(reps, right == null ? null : reps, right, w.hold)}';
    final what = w.hold
        ? '${wt > 0 ? '${lb(wt)} ' : ''}$count'
        : (wt > 0 ? lb(wt) : count);
    final box = from.currentContext?.findRenderObject() as RenderBox?;
    CelebrationScope.maybeOf(context)?.record(
      'New record: ${w.exName} $what',
      box?.localToGlobal(box.size.center(Offset.zero)),
    );
  }

  String get _name => '${widget.exName} set ${widget.index}';

  bool get _short => switch (_logged) {
    final l? => l.count < widget.targetReps,
    null => false,
  };

  String get _target => widget.amrap && _guessR == widget.targetReps
      ? '${widget.targetReps}+'
      : '$_guessR';

  static String _digits(String s, int n) {
    final d = s.replaceAll(RegExp(r'\D'), '');
    return d.length > n ? d.substring(0, n) : d;
  }

  void _turn(VoidCallback set) {
    _passing = null;
    setState(set);
    _live?.changed();
  }

  ValueChanged<String>? _pass(int field, bool bar) =>
      bar ? (v) => _turnTo((field, v)) : null;

  void _turnTo((int, String) to) {
    setState(() => _passing = to);
    _live?.changed();
  }

  String _shown(int field, bool bar, String value) => switch (_passing) {
    (final f, final v) when !bar && f == field => v,
    _ => value,
  };

  bool get _turning =>
      [..._rowKeys, ..._barKeys].any((k) => k.currentState?.turning ?? false);

  /// How far the set is below the page's header and above its bottom bar;
  /// under zero where one covers it.
  (double, double) _clearance() {
    final page = Scrollable.of(context);
    final view = page.context.findRenderObject()! as RenderBox;
    final box = context.findRenderObject()! as RenderBox;
    final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
    final head = MediaQuery.viewPaddingOf(page.context).top + Sizes.tapTarget;
    final room = context.getInheritedWidgetOfExactType<BottomRoom>()?.room ?? 0;
    return (top - head, view.size.height - room - top - box.size.height);
  }

  /// The passing number in words while its row is out of view. The bar puts it
  /// at the end its wheel does not cover: the left for RPE, else the right.
  String? get _passingUnseen {
    final to = _passing;
    if (to == null) return null;
    final (above, below) = _clearance();
    if (above >= 0 && below >= 0) return null;
    final (field, v) = to;
    final n = v.isEmpty ? '\u2013' : v;
    return switch (field) {
      0 => '$n lb',
      3 => 'RPE $n',
      _ => '$n ${widget.hold ? 'sec' : 'reps'}',
    };
  }

  /// The set's weight, in its row or in the [bar].
  Widget _weightField(double width, {bool bar = false, VoidCallback? onHint}) =>
      NumberField(
        key: (bar ? _barKeys : _rowKeys)[0],
        _shown(0, bar, _w),
        (v) {
          _turn(() => _w = _digits(v, 4));
          widget.onWeight?.call(int.tryParse(_w));
        },
        label: _label('weight', bar),
        onHint: onHint,
        onTurn: _pass(0, bar),
        placeholder: widget.defaultWeight?.toString() ?? '',
        width: width,
        faint: !bar && !widget.current,
        onCommit: _commit,
        enabled: !widget.kept,
        live: _drags(bar),
        wheel: WheelRange(
          0,
          maxLb,
          step: widget.weightStep.gcd(5),
          start: widget.defaultWeight,
        ),
      );

  /// The set's reps or seconds: all of them, or one side's.
  Widget _repsField(double width, {bool right = false, bool bar = false}) {
    final w = widget;
    final side = !w.oneSided ? '' : (right ? 'right ' : 'left ');
    return NumberField(
      key: (bar ? _barKeys : _rowKeys)[right ? 2 : 1],
      _shown(right ? 2 : 1, bar, right ? _rr : _r),
      onTurn: _pass(right ? 2 : 1, bar),
      (v) => _turn(() {
        _byHand(right);
        if (right) {
          _rr = _digits(v, 3);
        } else {
          _r = _digits(v, 3);
        }
      }),
      label: _label('$side${w.hold ? 'seconds' : 'reps'}', bar),
      placeholder: right && _r.isNotEmpty ? _r : _target,
      width: width,
      color: _short ? RepsilonTheme.of(context).red : null,
      faint: !bar && !widget.current,
      mark: !w.oneSided ? null : (right ? 'R' : 'L'),
      onCommit: _commit,
      enabled: !w.kept,
      live: _drags(bar),
      wheel: WheelRange(
        0,
        w.hold ? Commands.quickSeconds.last : Commands.quickReps.last,
        start: right ? _reps() : _guessR,
      ),
    );
  }

  Widget _rpeField(double width, {bool bar = false}) => NumberField(
    key: (bar ? _barKeys : _rowKeys)[3],
    _shown(3, bar, _e),
    onTurn: _pass(3, bar),
    (v) => _turn(() => _e = _rpeInput.hasMatch(v) ? v : _e),
    label: _label('RPE', bar),
    placeholder: '',
    width: width,
    decimal: true,
    faint: !bar && !widget.current,
    onCommit: _commit,
    enabled: !widget.kept,
    live: _drags(bar),
    wheel: WheelRange(
      6,
      10,
      step: 0.5,
      near: (widget.nearRpe ?? 8).clamp(6, 10),
    ),
  );

  /// Whether a drag on a number turns it at once: in any other row it scrolls
  /// the page, and turns the number only after a hold.
  bool _drags(bool bar) => bar || (widget.current && _logged == null);

  String _label(String what, bool bar) =>
      bar ? 'Next, $_name $what' : '$_name $what';

  Widget _timer(bool right, Color? fill, {bool bar = false}) {
    final p = RepsilonTheme.of(context);
    final running = _ticker.isActive && _timingRight == right;
    final side = !widget.oneSided ? '' : (right ? ' right' : ' left');
    final what = '${running ? 'Stop timer' : 'Start timer'}, $_name$side';
    return Pressable(
      onTap: () => _time(right),
      shape: const CircleBorder(),
      fill: running ? p.accent : fill ?? p.fill,
      pressedFill: p.fillPressed,
      label: bar ? 'Next, $what' : what,
      scale: Motion.smallPressScale,
      child: SizedBox.square(
        dimension: checkSize,
        child: Center(
          child: GlyphIcon(
            running ? Glyph.pause : Glyph.play,
            color: running ? p.onAccent : p.fg2,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final w = widget;
    final cols = w.cols;
    final logged = _logged;
    final short = _short;
    final name = _name;
    final fill = StepPill.fillOf(context, w.current);
    final twoTimers = w.oneSided && w.hold;
    if (w.current) {
      _live = _NextSet.maybeOf(context)?..row = this;
      WidgetsBinding.instance.addPostFrameCallback((_) => _live?.changed());
    }
    Widget timer(bool right) => _timer(right, fill);
    Widget rpeField(double width) => _rpeField(width);
    final rightField = _repsField(cols.reps, right: true);
    Widget under(List<Widget> content) => Row(
      spacing: Space.md,
      children: [
        SizedBox(width: cols.set + cols.weight + Space.md),
        ...content,
      ],
    );
    final wt = _weight();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepPill(
          on: w.current,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.sm,
            children: [
              Row(
                spacing: Space.md,
                children: [
                  SizedBox(
                    width: cols.set,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Txt(
                        w.amrap ? '${w.index}+' : '${w.index}',
                        TextStyles.tabularOf(TextStyles.headline),
                        color: w.current ? p.fg : p.fg2,
                        maxLines: 1,
                      ),
                    ),
                  ),
                  _weightField(cols.weight),
                  _repsField(cols.reps),
                  if (twoTimers && !w.timerTucked) timer(false),
                  if (w.oneSided && !w.rightTucked) rightField,
                  if (w.hold && !w.rightTucked) timer(twoTimers),
                  if (!w.rpeTucked) rpeField(cols.rpe),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: DoneCheck(
                        key: _checkKey,
                        () => _check(_checkKey),
                        label: logged != null ? 'Clear $name' : 'Log $name',
                        done: logged != null,
                        short: short,
                        current: w.current,
                      ),
                    ),
                  ),
                ],
              ),
              if (twoTimers && w.timerTucked) under([timer(false)]),
              if ((w.oneSided || w.hold) && w.rightTucked)
                under([
                  if (w.oneSided) rightField,
                  if (w.hold && !(twoTimers && w.timerTucked)) timer(twoTimers),
                ]),
              if (twoTimers && w.timerTucked) under([timer(true)]),
              if (!w.hold && !w.kept && _reps() == 1 && (w.current || _max))
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    spacing: Space.md,
                    children: [
                      Expanded(
                        child: Txt(
                          'Max attempt',
                          TextStyles.subhead,
                          color: p.fg2,
                        ),
                      ),
                      Toggle(_max, '$name max attempt', (on) {
                        setState(() => _max = on);
                        _commit();
                      }),
                    ],
                  ),
                ),
              if (w.rpeTucked && (w.rpeShown || logged?.rpe != null))
                Row(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: cols.set + Space.md,
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: Space.xs,
                        ),
                        child: Txt(
                          'RPE',
                          TextStyles.caption,
                          color: p.fg2,
                          maxLines: 1,
                        ),
                      ),
                    ),
                    rpeField(cols.weight),
                  ],
                ),
            ],
          ),
        ),
        if (w.plates case final pl? when wt != null && wt != w.plateWeight)
          Padding(
            padding: EdgeInsetsDirectional.only(start: cols.set + Space.md),
            child: PlateLine(pl, wt),
          ),
      ],
    );
  }
}

double? _plainLoad(int weight) => weight.toDouble();
