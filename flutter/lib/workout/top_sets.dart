import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/plates.dart';
import '../engine/program.dart';
import '../log/builtins.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/stats.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/step_pill.dart';
import '../ui/theme.dart';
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
    final sided = lines.any((e) => state.builtins.oneSided(e.id));
    final held = lines.any((e) => state.builtins.hold(e.id));
    final next = lines.where((e) => !a.sets.containsKey(topKey(e))).firstOrNull;
    final any = a.sets.isNotEmpty;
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
    return Stack(
      children: [
        WorkoutPage(
          overlay: widget.undo,
          bottom: BottomBar(
            children: [
              PillButton(
                any ? 'Finish' : 'Cancel',
                () => widget.onFinish(_added),
                primary: any,
              ),
            ],
          ),
          children: [
            workoutTop(widget.onBack),
            Semantics(
              header: true,
              child: Txt(a.day.title, TextStyles.largeTitle, maxLines: 2),
            ),
            const SizedBox(height: Space.xs),
            Txt('Top sets', TextStyles.subhead, color: p.fg2),
            const SizedBox(height: Space.x3),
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
              surface: p.bg,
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
                      logged: a.sets[topKey(ex)]?.event,
                      defaultWeight:
                          ex.weight ??
                          Commands.lastTop(state, ex.id)?.weight ??
                          Commands.suggestWeight(state, ex.id, ex.scheme.reps),
                      current: identical(ex, next),
                      cols: cols,
                      onLog: (w, r, n, right) => widget.onLog(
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
                      onClear: () => widget.onClear(ex),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.x3),
            PillButton(
              'Add exercise',
              () => setState(() => _adding = true),
              glyph: Glyph.plus,
            ),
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
    required this.logged,
    required this.defaultWeight,
    required this.current,
    required this.cols,
    required this.onLog,
    required this.onClear,
  });

  final Exercise ex;
  final Builtins builtins;
  final SetLogged? logged;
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
  final _weightFocus = FocusNode();

  Exercise get _ex => widget.ex;
  SetLogged? get _logged => widget.logged;
  int? get _loggedLeft => _logged?.left ?? _logged?.count;
  bool get _oneSided => widget.builtins.oneSided(_ex.id);

  @override
  void initState() {
    super.initState();
    _w = '${_logged?.weight ?? widget.defaultWeight}';
    _r = '${_loggedLeft ?? _ex.scheme.reps}';
    _rr = _logged?.right?.toString() ?? '';
    _n = '${_logged?.sets ?? _ex.scheme.sets}';
  }

  @override
  void didUpdateWidget(TopRow old) {
    super.didUpdateWidget(old);
    final was = old.logged;
    if (was?.weight != _logged?.weight ||
        old.defaultWeight != widget.defaultWeight) {
      _w = '${_logged?.weight ?? widget.defaultWeight}';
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

  @override
  void dispose() {
    _weightFocus.dispose();
    super.dispose();
  }

  int? _weight() => int.tryParse(_w) ?? _logged?.weight;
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
    final wt = _weight() ?? l.weight;
    final rp = _reps();
    final n = _sets();
    if (wt != l.weight ||
        rp != _loggedLeft ||
        _right() != l.right ||
        n != l.sets) {
      HapticFeedback.mediumImpact();
    }
    widget.onLog(wt, rp, n, _right());
  }

  void _check() {
    FocusManager.instance.primaryFocus?.unfocus();
    final wt = _weight();
    if (_logged != null) {
      HapticFeedback.heavyImpact();
      widget.onClear();
    } else if (wt == null) {
      _weightFocus.requestFocus();
    } else {
      HapticFeedback.mediumImpact();
      widget.onLog(wt, _reps(), _sets(), _right());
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
    final short = logged != null && logged.short;
    final hit = logged != null && !short;
    final name = '${ex.name} top set';
    final fill = StepPill.fillOf(context, current);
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
                    placeholder: '',
                    width: cols.weight,
                    fill: fill,
                    last: false,
                    focus: _weightFocus,
                    onCommit: _commit,
                  ),
                  NumberField(
                    _r,
                    (v) => setState(() => _r = _digits(v, 3)),
                    label: _oneSided ? '$name left $unit' : '$name $unit',
                    placeholder: '${ex.scheme.reps}',
                    width: cols.reps,
                    color: short ? p.red : p.fg,
                    fill: fill,
                    mark: _oneSided ? 'L' : null,
                    last: false,
                    onCommit: _commit,
                  ),
                  NumberField(
                    _n,
                    (v) => setState(() => _n = _digits(v, 2)),
                    label: '${ex.name} sets',
                    placeholder: '${ex.scheme.sets}',
                    width: cols.rpe,
                    fill: fill,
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
                        : fill,
                    pressedFill: hit ? Shades.pressedTint : p.fillPressed,
                    border: current ? p.accent : null,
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
                      width: cols.reps,
                      color: short ? p.red : p.fg,
                      fill: fill,
                      mark: 'R',
                      last: false,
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
