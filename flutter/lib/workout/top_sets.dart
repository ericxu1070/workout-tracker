import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/plates.dart';
import '../engine/program.dart';
import '../log/builtins.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/rhythm.dart';
import '../log/events.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../ui/format.dart';
import '../ui/components.dart';
import '../ui/haptics.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/step_pill.dart';
import '../ui/theme.dart';
import 'format.dart';
import 'parts.dart';
import 'pickers.dart';
import 'session.dart';

SetKey topKey(Exercise ex) => (exercise: ex.id, tier: ex.tier, setIndex: 1);

/// Names the open top-sets session's rows still unchecked, [added] ones too,
/// which Finish leaves out; null when every one is logged.
String? topUnlogged(AppState state, [List<String> added = const []]) {
  final a = state.active;
  if (a == null) return null;
  final missed = [
    for (final ex in topLines(state, added))
      if (!a.sets.containsKey(topKey(ex))) ex,
  ];
  return switch (missed) {
    [final one] => '${one.name} is not logged',
    [_, _, ...] => '${missed.length} exercises are not logged',
    _ => null,
  };
}

/// A top-sets session's lines: its day's exercises, then the ones added to
/// it, both the logged and those in [added] still waiting. An added exercise
/// the program does on another day keeps that slot's tier and prescription;
/// any other starts from its last top-sets line, or 3 × 10.
List<Exercise> topLines(AppState state, List<String> added) {
  final a = state.active;
  if (a == null) return const [];
  final day = state.exercises(a.program, a.day);
  bool inDay(String id, [Tier? tier]) =>
      day.any((e) => e.id == id && (tier == null || e.tier == tier));
  final extra = {
    ...added,
    for (final k in a.sets.keys)
      if (!inDay(k.exercise, k.tier)) k.exercise,
  }.where((id) => !inDay(id));
  return [...day, for (final id in extra) _extra(state, a, id)];
}

Exercise _extra(AppState state, ActiveSession a, String id) {
  final logged = a.sets.keys.where((k) => k.exercise == id).firstOrNull?.tier;
  for (final d in a.program.days) {
    for (final s in state.slots(a.program, d)) {
      if (s.ex != id) continue;
      final ex = state.exercise(s);
      if (logged == null || ex.tier == logged) return ex;
      break;
    }
  }
  final last = Commands.lastTop(state, id);
  return Exercise(
    id,
    state.name(id),
    Tier.custom,
    Scheme(
      last?.sets ?? 3,
      last?.count ?? (state.builtins.hold(id) ? 30 : 10),
      false,
    ),
    null,
  );
}

typedef OnTopLog = void Function(
  Exercise ex,
  int weight,
  int reps,
  int sets,
  int? right,
);

/// A session logged as one line per exercise: its best set and how many
/// sets it got. No clock runs; Finish asks how long it took.
class TopSetsScreen extends StatefulWidget {
  const TopSetsScreen({
    super.key,
    required this.state,
    required this.plates,
    required this.undo,
    required this.onLog,
    required this.onClear,
    required this.onFinish,
    this.onBack,
  });

  final AppState state;
  final Plates plates;
  final Widget undo;
  final OnTopLog onLog;
  final ValueChanged<Exercise> onClear;
  final ValueChanged<List<String>> onFinish;
  final VoidCallback? onBack;

  @override
  State<TopSetsScreen> createState() => _TopSetsScreenState();
}

class _TopSetsScreenState extends State<TopSetsScreen> {
  List<String> _added = const [];
  String? _for;
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = widget.state;
    final a = state.active!;
    if (_for != a.id) {
      _for = a.id;
      _added = const [];
    }
    final lines = topLines(state, _added);
    return Stack(
      children: [
        WorkoutPage(
          overlay: widget.undo,
          bottom: BottomBar(
            children: [
              PillButton(
                a.sets.isNotEmpty ? 'Finish' : 'Cancel',
                () => widget.onFinish(_added),
                primary: a.sets.isNotEmpty,
              ),
            ],
          ),
          children: [
            workoutTop(widget.onBack),
            PageTitle(a.day.title, maxLines: 2, header: true),
            const SizedBox(height: Space.xs),
            Txt('Top sets', TextStyles.subhead, color: p.fg2),
            const SizedBox(height: Space.x3),
            TopTable(
              state: state,
              plates: widget.plates,
              lines: lines,
              surface: p.bg,
              onLog: widget.onLog,
              onClear: widget.onClear,
            ),
            const SizedBox(height: Space.x3),
            PillButton('Add exercise', () => setState(() => _adding = true)),
          ],
        ),
        Sheet(
          visible: _adding,
          onDismiss: () => setState(() => _adding = false),
          children: [
            AddExerciseSheet(
              state: state,
              exclude: {for (final e in lines) e.id},
              onSelect: (id) => setState(() {
                _added = [..._added, id];
                _adding = false;
              }),
              onDismiss: () => setState(() => _adding = false),
            ),
          ],
        ),
      ],
    );
  }
}

/// The open top-sets session's [lines] under their lb, Reps and Sets heads,
/// the first unlogged one highlighted on [surface]. A line off the program
/// logs its sets and reps as its own prescription.
class TopTable extends StatelessWidget {
  const TopTable({
    super.key,
    required this.state,
    required this.plates,
    required this.lines,
    required this.surface,
    required this.onLog,
    required this.onClear,
  });

  final AppState state;
  final Plates plates;
  final List<Exercise> lines;
  final Color surface;
  final OnTopLog onLog;
  final ValueChanged<Exercise> onClear;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final a = state.active!;
    final sided = lines.any((e) => state.builtins.oneSided(e.id));
    final held = lines.any((e) => state.builtins.hold(e.id));
    final next = lines.where((e) => !a.sets.containsKey(topKey(e))).firstOrNull;
    final cols = topCols(context, sided, held);
    Widget head(String text, double width) => SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: Space.md),
        child: Txt(
          text,
          TextStyles.caption,
          color: p.fg2,
          maxLines: 1,
          align: TextAlign.end,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Row(
            spacing: Space.sm,
            children: [
              const Spacer(),
              head('lb', cols.weight),
              head('Reps', cols.reps),
              head('Sets', cols.rpe),
              const SizedBox(width: checkSize),
            ],
          ),
        ),
        StepPillHost(
          surface: surface,
          bleed: Space.sm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.sm,
            children: [
              for (final ex in lines)
                TopRow(
                  key: ValueKey((a.id, ex.id, ex.tier)),
                  ex: ex,
                  builtins: state.builtins,
                  weightStep: state.step(ex.id).gcd(5),
                  logged: a.sets[topKey(ex)]?.event,
                  defaultWeight: Commands.nextWeight(state, ex, plates),
                  current: identical(ex, next),
                  cols: cols,
                  onLog: (w, r, n, right) => onLog(
                    ex.tier == Tier.custom && ex.wave == null
                        ? Exercise(
                            ex.id,
                            ex.name,
                            ex.tier,
                            Scheme(n, math.min(r, right ?? r), false),
                            ex.weight,
                            week: ex.week,
                            swappedFrom: ex.swappedFrom,
                          )
                        : ex,
                    w,
                    r,
                    n,
                    right,
                  ),
                  onClear: () => onClear(ex),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// How long? for a top-sets session: [durationSec] on a slider in 5 minute
/// steps up to twice [estimateSec] or an hour, marked at the estimate, with
/// [unlogged] said under the title, and Save workout.
List<Widget> howLong(
  BuildContext context, {
  required int estimateSec,
  required int durationSec,
  required String? unlogged,
  int? usualMin,
  required ValueChanged<int> onDuration,
  required VoidCallback onSave,
}) {
  final p = RepsilonTheme.of(context);
  const step = Commands.topDurationStepSec;
  final maxSec = estimateSec * 2 > 3600 ? estimateSec * 2 : 3600;
  return [
    SheetTitle('How long?', body: unlogged),
    Txt(Fmt.minutes(durationSec), TextStyles.title1),
    if (usualMin != null)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Tag('Usually ${Fmt.minutes(usualMin * 60)}'),
      ),
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepSlider(
          durationSec ~/ step - 1,
          maxSec ~/ step - 1,
          (i) {
            if ((i + 1) * step != durationSec) Haptics.selectionClick();
            onDuration((i + 1) * step);
          },
          description: 'Duration',
          say: (i) => Fmt.minutes((i + 1) * step),
          from: estimateSec ~/ step - 1,
        ),
        Row(
          children: [
            Expanded(
              child: Txt(Fmt.minutes(step), TextStyles.caption, color: p.fg2),
            ),
            Txt(Fmt.minutes(maxSec), TextStyles.caption, color: p.fg2),
          ],
        ),
      ],
    ),
    PillButton('Save workout', onSave, primary: true, writes: true),
  ];
}

/// Log top sets over the page it was opened on: the next program day's
/// lines, Add exercise and Finish, then How long?, in one sheet. Nothing is
/// written until the first line is logged, which writes the session's start
/// with it; [onClose] closes the sheet.
class TopSetsSheet extends StatefulWidget {
  const TopSetsSheet({
    super.key,
    required this.state,
    required this.plates,
    required this.now,
    required this.apply,
    required this.onClose,
  });

  final AppState state;
  final Plates plates;
  final Stamp Function() now;
  final Future<List<Entry>> Function(List<Event> events) apply;
  final VoidCallback onClose;

  @override
  State<TopSetsSheet> createState() => _TopSetsSheetState();
}

class _TopSetsSheetState extends State<TopSetsSheet> {
  late final _start = widget.state.active == null
      ? Commands.startTop(widget.state, widget.now())
      : const <Event>[];
  List<String> _added = const [];
  bool _adding = false;
  ({int estimateSec, int durationSec})? _finishing;

  bool get _unstarted => widget.state.active == null;

  AppState get _shown => _unstarted
      ? _start.fold(widget.state, (s, e) => s.apply(Entry(0, widget.now(), e)))
      : widget.state;

  void _log(AppState shown, Exercise ex, int w, int r, int n, int? right) {
    final set = Commands.logSet(
      shown,
      ex,
      1,
      r,
      w,
      widget.now(),
      const {},
      sets: n,
      right: right,
    );
    if (set.isNotEmpty) widget.apply([if (_unstarted) ..._start, ...set]);
  }

  void _finish(AppState shown) {
    final a = shown.active!;
    if (_unstarted || a.sets.isEmpty) return widget.onClose();
    final est = topEstimateSec(shown, [for (final s in a.sets.values) s.event]);
    setState(() => _finishing = (estimateSec: est, durationSec: est));
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final a = shown.active;
    if (a == null || a.clock) {
      return const SheetTitle('Top sets', body: 'Stop cardio to log top sets.');
    }
    final lines = topLines(shown, _added);
    if (_adding) {
      return AddExerciseSheet(
        state: shown,
        exclude: {for (final e in lines) e.id},
        onSelect: (id) => setState(() {
          _added = [..._added, id];
          _adding = false;
        }),
        onDismiss: () => setState(() => _adding = false),
      );
    }
    if (_finishing case (:final estimateSec, :final durationSec)) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.lg,
        children: howLong(
          context,
          estimateSec: estimateSec,
          durationSec: durationSec,
          unlogged: topUnlogged(shown, _added),
          usualMin: activeUsualMinutes(shown),
          onDuration: (sec) => setState(
            () => _finishing = (estimateSec: estimateSec, durationSec: sec),
          ),
          onSave: () {
            widget.apply(Commands.endTop(shown, widget.now(), durationSec));
            widget.onClose();
          },
        ),
      );
    }
    final any = a.sets.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(a.day.title, body: 'Top sets'),
        const SizedBox(height: Space.lg),
        TopTable(
          state: shown,
          plates: widget.plates,
          lines: lines,
          surface: RepsilonTheme.of(context).elevated,
          onLog: (ex, w, r, n, right) => _log(shown, ex, w, r, n, right),
          onClear: (ex) => widget.apply(Commands.clearSet(shown, ex, 1)),
        ),
        const SizedBox(height: Space.lg),
        PillButton(
          'Add exercise',
          () => setState(() => _adding = true),
          onSurface: true,
        ),
        const SizedBox(height: Space.lg),
        PillButton(
          any ? 'Finish' : 'Cancel',
          () => _finish(shown),
          primary: any,
          onSurface: true,
        ),
      ],
    );
  }
}

/// Top sets' columns: weight, reps, and sets in the last. With a one-sided
/// line among them every reps field holds an L or R mark; with a hold every
/// one fits three digits of seconds.
Cols topCols(BuildContext c, bool sided, bool held) => (
  set: 0,
  weight: fieldCol(c, 64, '000', 'lb'),
  reps:
      fieldCol(c, 52, held ? '000' : '00', 'Reps') + (sided ? markWidth(c) : 0),
  rpe: fieldCol(c, 48, '0', 'Sets'),
);

/// One exercise of a top-sets session: its best set's weight and reps, how
/// many sets it got, and a check that logs or clears the line. A name too
/// wide for the room beside the fields takes a line of its own above them; a
/// one-sided move's R field takes the line under its L.
class TopRow extends StatefulWidget {
  const TopRow({
    super.key,
    required this.ex,
    required this.builtins,
    required this.weightStep,
    required this.logged,
    required this.defaultWeight,
    required this.current,
    required this.cols,
    required this.onLog,
    required this.onClear,
  });

  final Exercise ex;
  final Builtins builtins;
  final int weightStep;
  final SetLogged? logged;

  /// The weight shown gray until typed over, and logged as shown by the
  /// check.
  final int defaultWeight;
  final bool current;
  final Cols cols;
  final void Function(int weight, int reps, int sets, int? right) onLog;
  final VoidCallback onClear;

  @override
  State<TopRow> createState() => _TopRowState();
}

class _TopRowState extends State<TopRow> {
  late String _w;
  late String _r;
  late String _rr;
  late String _n;

  Exercise get _ex => widget.ex;
  SetLogged? get _logged => widget.logged;
  int? get _loggedLeft => _logged?.left ?? _logged?.count;
  bool get _oneSided => widget.builtins.oneSided(_ex.id);

  @override
  void initState() {
    super.initState();
    _w = _logged?.weight.toString() ?? '';
    _r = '${_loggedLeft ?? _ex.scheme.reps}';
    _rr = _logged?.right?.toString() ?? '';
    _n = '${_logged?.sets ?? _ex.scheme.sets}';
  }

  @override
  void didUpdateWidget(TopRow old) {
    super.didUpdateWidget(old);
    final was = old.logged;
    if (was?.weight != _logged?.weight) {
      _w = _logged?.weight.toString() ?? '';
    }
    if ((was?.left ?? was?.count) != _loggedLeft ||
        old.ex.scheme.reps != _ex.scheme.reps) {
      _r = '${_loggedLeft ?? _ex.scheme.reps}';
    }
    if (was?.right != _logged?.right) _rr = _logged?.right?.toString() ?? '';
    if (was?.sets != _logged?.sets || old.ex.scheme.sets != _ex.scheme.sets) {
      _n = '${_logged?.sets ?? _ex.scheme.sets}';
    }
  }

  int _weight() => int.tryParse(_w) ?? _logged?.weight ?? widget.defaultWeight;
  int _reps() => int.tryParse(_r) ?? _loggedLeft ?? _ex.scheme.reps;
  int? _right() =>
      _oneSided ? int.tryParse(_rr) ?? _logged?.right ?? _reps() : null;
  int _sets() {
    final n = int.tryParse(_n) ?? _logged?.sets ?? _ex.scheme.sets;
    final r = Commands.topSets;
    return n < r.first
        ? r.first
        : n > r.last
        ? r.last
        : n;
  }

  void _commit() {
    final l = _logged;
    if (l == null) return;
    final wt = _weight();
    final rp = _reps();
    final n = _sets();
    if (_w.isEmpty) setState(() => _w = '$wt');
    if (wt != l.weight ||
        rp != _loggedLeft ||
        _right() != l.right ||
        n != l.sets) {
      Haptics.mediumImpact();
    }
    widget.onLog(wt, rp, n, _right());
  }

  void _check() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_logged != null) {
      Haptics.heavyImpact();
      widget.onClear();
    } else {
      Haptics.mediumImpact();
      widget.onLog(_weight(), _reps(), _sets(), _right());
    }
  }

  static String _digits(String s, int n) {
    final d = s.replaceAll(RegExp(r'\D'), '');
    return d.length > n ? d.substring(0, n) : d;
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final ex = _ex;
    final logged = _logged;
    final cols = widget.cols;
    final current = widget.current;
    final hold = widget.builtins.hold(ex.id);
    final unit = hold ? 'seconds' : 'reps';
    WheelRange counts(int start) => WheelRange(
      0,
      hold ? Commands.quickSeconds.last : Commands.quickReps.last,
      start: start,
    );
    final short = logged != null && logged.short;
    final hit = logged != null && !short;
    final name = '${ex.name} top set';
    final nameStyle = TextStyles.subhead.copyWith(
      fontWeight: TextStyles.headline.fontWeight,
    );
    final nameColor = current || logged == null ? p.fg : p.fg2;
    final title = hold
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(ex.name, nameStyle, color: nameColor, maxLines: 2),
              Txt('Seconds', TextStyles.footnote, color: p.fg2, maxLines: 1),
            ],
          )
        : Txt(ex.name, nameStyle, color: nameColor, maxLines: 2);
    final field = cols.weight + cols.reps + cols.rpe + checkSize;
    return StepPill(
      on: current,
      child: LayoutBuilder(
        builder: (context, box) {
          final room = box.maxWidth - field - Space.sm * 4;
          final stacked =
              ex.name
                  .split(' ')
                  .any((w) => textWidth(context, w, nameStyle) > room) ||
              textWidth(context, ex.name, nameStyle) > room * 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.xs,
            children: [
              if (stacked) title,
              Row(
                spacing: Space.sm,
                children: [
                  if (stacked) const Spacer() else Expanded(child: title),
                  NumberField(
                    _w,
                    (v) => setState(() => _w = _digits(v, 4)),
                    label: '$name weight',
                    placeholder: '${_weight()}',
                    wheel: WheelRange(
                      0,
                      maxLb,
                      step: widget.weightStep,
                      start: _weight(),
                    ),
                    width: cols.weight,
                    faint: !current,
                    live: current,
                    onCommit: _commit,
                  ),
                  NumberField(
                    _r,
                    (v) => setState(() => _r = _digits(v, 3)),
                    label: _oneSided ? '$name left $unit' : '$name $unit',
                    placeholder: '${ex.scheme.reps}',
                    wheel: counts(ex.scheme.reps),
                    width: cols.reps,
                    color: short ? p.red : p.fg,
                    faint: !current,
                    mark: _oneSided ? 'L' : null,
                    live: current,
                    onCommit: _commit,
                  ),
                  NumberField(
                    _n,
                    (v) => setState(() => _n = _digits(v, 2)),
                    label: '${ex.name} sets',
                    placeholder: '${ex.scheme.sets}',
                    wheel: WheelRange(
                      Commands.topSets.first,
                      Commands.topSets.last,
                      start: ex.scheme.sets,
                    ),
                    width: cols.rpe,
                    faint: !current,
                    live: current,
                    onCommit: _commit,
                  ),
                  Pressable(
                    onTap: _check,
                    writes: true,
                    shape: const CircleBorder(),
                    fill: hit
                        ? p.accent
                        : short
                        ? withAlpha(p.red, 0.18)
                        : Shades.clear,
                    pressedFill: hit ? Shades.pressedTint : p.fillPressed,
                    border: current
                        ? p.accent
                        : hit || short
                        ? null
                        : p.edge,
                    borderWidth: current ? Sizes.focusRing : Sizes.hairline,
                    label: logged != null ? 'Clear $name' : 'Log $name',
                    scale: Motion.smallPressScale,
                    child: SizedBox.square(
                      dimension: checkSize,
                      child: Center(
                        child: GlyphIcon(
                          Glyph.check,
                          color: hit
                              ? p.onAccent
                              : short
                              ? p.red
                              : p.fg3,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_oneSided)
                Row(
                  spacing: Space.sm,
                  children: [
                    const Spacer(),
                    SizedBox(width: cols.weight),
                    NumberField(
                      _rr,
                      (v) => setState(() => _rr = _digits(v, 3)),
                      label: '$name right $unit',
                      placeholder: _r.isEmpty ? '${ex.scheme.reps}' : _r,
                      wheel: counts(_reps()),
                      width: cols.reps,
                      color: short ? p.red : p.fg,
                      faint: !current,
                      mark: 'R',
                      live: current,
                      onCommit: _commit,
                    ),
                    SizedBox(width: cols.rpe),
                    const SizedBox(width: checkSize),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
