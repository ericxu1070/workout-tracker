import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/ladders.dart';
import '../engine/norms.dart';
import '../form/motions.dart';
import '../form/worked.dart';
import '../form_ui/form_view.dart' show FormView;
import '../history/charts.dart';
import '../history/deletes.dart';
import '../history/history_math.dart';
import '../history/history_screen.dart' show SetList;
import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/load.dart';
import '../log/muscles.dart';
import '../log/standing.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/muscle_map.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import '../workout/format.dart';
import '../workout/pickers.dart' show QuickLogSheet, quickLogged;
import 'descriptions.dart';
import 'library.dart';
import 'row_zoom.dart';
import 'lift_math.dart';
import 'standing.dart';

/// One exercise's page, whether it was logged or not: its name in full, its
/// figure, how it is done and the muscles it works; Add to split and Quick
/// log; then, once logged, its estimated and tested 1RM over time, where it
/// stands, what comes next and its last workout. A tap on another step of
/// its ladder turns the page into that step's where it stands.
class LiftScreen extends StatefulWidget {
  const LiftScreen({
    super.key,
    required this.state,
    required this.id,
    required this.now,
    required this.apply,
    required this.onBack,
    this.onStrength,
    this.onBody,
    this.onNewSplit,
    this.female = false,
    this.birthYear,
    this.initialView = 0,
  });

  final AppState state;
  final String id;
  final Stamp Function() now;
  final Apply apply;
  final VoidCallback onBack;
  final VoidCallback? onStrength;

  /// Opens Your body, while it has not been asked.
  final VoidCallback? onBody;
  final VoidCallback? onNewSplit;
  final bool female;
  final int? birthYear;
  final int initialView;

  @override
  State<LiftScreen> createState() => _LiftScreenState();
}

class _LiftScreenState extends State<LiftScreen> with Deletes<LiftScreen> {
  var _adding = false;
  var _viewing = false;
  var _logging = false;
  var _quickLogs = 0;
  var _single = false;
  String? _added;
  late var _view = widget.initialView;
  late var _id = widget.id;

  @override
  AppState get deleteState => widget.state;

  @override
  Apply get deleteApply => widget.apply;

  void _quickLog(bool single) => setState(() {
    _single = single;
    _quickLogs++;
    _logging = true;
  });

  final _rest = GlobalKey();
  var _floor = 0.0;

  void _step(String id) {
    final rest = _rest.currentContext!;
    final view = Scrollable.of(rest).context.findRenderObject()! as RenderBox;
    final top = (rest.findRenderObject()! as RenderBox).localToGlobal(
      Offset.zero,
      ancestor: view,
    );
    setState(() {
      _id = id;
      _view = 0;
      _added = null;
      _floor = math.max(0, view.size.height - top.dy);
    });
  }

  @override
  void didUpdateWidget(LiftScreen old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    _id = widget.id;
    _view = widget.initialView;
    _added = null;
    _floor = 0;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final id = _id;
    final name = state.name(id);
    final route = ModalRoute.of(context);
    final zoom = route is RowZoomRoute && id == widget.id ? route : null;
    final log = state.exerciseLogs().where((l) => l.id == id).firstOrNull;
    final steps = Ladders.of(id);
    final room = {...?steps, if (steps != null) widget.id};
    final how = Descriptions.of(id);
    final moving = Motions.resolve(id);
    return Stack(
      children: [
        Positioned.fill(
          child: PageFrame(
            children: [
              NavRow(onBack: widget.onBack),
              PageTitle(
                name,
                fit: true,
                wrap: (title) => _Tallest(
                  hidden: [
                    for (final s in room)
                      FitTxt(state.name(s), TextStyles.largeTitle),
                  ],
                  child: Semantics(header: true, child: liftName(zoom, title)),
                ),
              ),
              const SizedBox(height: Space.md),
              AspectRatio(
                aspectRatio: 16 / 10,
                child: switch (moving) {
                  null => sharedFigure(zoom?.row, FigureWell(id)),
                  _ => Pressable(
                    onTap: () => setState(() => _viewing = true),
                    label: 'Show $name in 3D',
                    shape: _well,
                    scale: Motion.smallPressScale,
                    child: sharedFigure(
                      zoom?.row,
                      FigureWell(
                        id,
                        key: zoom?.figure,
                        playing: Motion.on(context),
                        leaving: zoom?.leaving,
                      ),
                    ),
                  ),
                },
              ),
              if (how != null) ...[
                const GroupHeader('How to'),
                Group(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(Space.lg),
                      child: _Tallest(
                        hidden: [
                          for (final s in room)
                            if (Descriptions.of(s) case final t?) _Steps(t),
                        ],
                        child: _Steps(how),
                      ),
                    ),
                  ],
                ),
              ],
              ConstrainedBox(
                key: _rest,
                constraints: BoxConstraints(minHeight: _floor),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (steps != null)
                      _Ladder(
                        steps: steps,
                        id: id,
                        name: state.name,
                        onOpen: _step,
                      ),
                    if (targetWork(id) case final work?) ...[
                      const GroupHeader('Muscles worked', inset: 0),
                      MuscleMap(
                        levels: Muscles.levels(work, 1),
                        female: widget.female,
                        label: musclesWorked(work, targetSay),
                        height: Sizes.liftMap,
                        outlined: {
                          for (final MapEntry(:key, :value) in work.entries)
                            if (value.sets == 1) key,
                        },
                        say: (m) => targetSay(work[m]?.load ?? 0),
                        side: Worked.sideOf(id),
                      ),
                      const SizedBox(height: Space.sm),
                      const Center(child: TargetKey()),
                    ],
                    const SizedBox(height: Space.xl),
                    PillPair(
                      'Add to program',
                      () => setState(() => _adding = true),
                      'Quick log',
                      () => _quickLog(false),
                      glyph: Glyph.plus,
                      enabled: state.started,
                      onSurface: false,
                      gap: Space.sm,
                    ),
                    if (_added case final a?) GroupFooter('Added to $a.'),
                    if (log != null)
                      _Logged(
                        key: ValueKey(id),
                        state: state,
                        log: log,
                        view: _view,
                        onView: (v) => setState(() => _view = v),
                        female: widget.female,
                        birthYear: widget.birthYear,
                        today: widget.now().date,
                        onStrength: widget.onStrength,
                        onBody: widget.onBody,
                        onSaveMeta: (m) => widget.apply([m]),
                        onRecordMax: () => _quickLog(true),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (moving case final moving?)
          Positioned.fill(
            child: Sheet(
              visible: _viewing,
              onDismiss: () => setState(() => _viewing = false),
              children: [
                SheetTitle(name),
                const SizedBox(height: Space.md),
                Container(
                  height: 380,
                  clipBehavior: Clip.antiAlias,
                  decoration: ShapeDecoration(
                    color: RepsilonTheme.of(context).fill,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                  ),
                  child: FormView(
                    moving,
                    focus: () => Worked.of(id),
                    time: Motion.on(context) ? () => figureSeconds(id) : null,
                  ),
                ),
                const SizedBox(height: Space.md),
                PillButton(
                  'Close',
                  () => setState(() => _viewing = false),
                  onSurface: true,
                ),
              ],
            ),
          ),
        Positioned.fill(
          child: Sheet(
            visible: _adding,
            onDismiss: () => setState(() => _adding = false),
            children: addToSplitSheet(
              context,
              splits: state.customPrograms.values.toList(),
              id: id,
              onPick: (split, day) {
                widget.apply(
                  Commands.addSplitExercise(state, split.id, day, name),
                );
                setState(() {
                  _added = '${split.day(day)?.title} in ${split.name}';
                  _adding = false;
                });
              },
              onNewSplit: widget.onNewSplit == null
                  ? null
                  : () {
                      setState(() => _adding = false);
                      widget.onNewSplit!();
                    },
            ),
          ),
        ),
        Positioned.fill(
          child: Sheet(
            visible: _logging,
            onDismiss: () => setState(() => _logging = false),
            children: [
              QuickLogSheet(
                key: ValueKey(_quickLogs),
                state: state,
                now: widget.now(),
                exercise: id,
                single: _single,
                onClose: () => setState(() => _logging = false),
                onLog: (n, sets, reps, w, right) async {
                  setState(() => _logging = false);
                  final written = await widget.apply(
                    Commands.quickLog(
                      state,
                      n,
                      sets,
                      reps,
                      w,
                      widget.now(),
                      right: right,
                      maxAttempt: _single,
                    ),
                  );
                  if (!mounted) return;
                  if (quickLogged(state, written) case final saved?) {
                    showUndo(saved);
                  }
                },
              ),
            ],
          ),
        ),
        ...deleteLayers(context),
      ],
    );
  }
}

final _well = RoundedSuperellipseBorder(
  borderRadius: BorderRadius.circular(Radii.md),
);

/// [child], given the room the tallest of [hidden] would take; with no
/// [hidden], just [child], so each step of a ladder keeps its figure in one
/// place, and the page keeps its height as Progress switches views.
class _Tallest extends StatelessWidget {
  const _Tallest({required this.hidden, required this.child});

  final List<Widget> hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (hidden.isEmpty) return child;
    return Stack(
      children: [
        for (final h in hidden)
          ExcludeSemantics(
            child: Visibility.maintain(visible: false, child: h),
          ),
        child,
      ],
    );
  }
}

/// The width of the widest of the numbers 1 to [count] in [style].
double _widestNumber(BuildContext context, int count, TextStyle style) =>
    [for (var i = 1; i <= count; i++) widestWord(context, '$i', style)]
        .reduce(math.max);

/// The height of one line of [style] at the text size the reader chose,
/// trimmed as [Txt] trims it.
double _lineHeight(BuildContext context, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: '1', style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    textHeightBehavior: TextStyles.trim,
  )..layout();
  final height = painter.height;
  painter.dispose();
  return height;
}

/// [text] as numbered steps, one sentence each: every number sits in a
/// bubble as tall as its step's first line and as wide as the widest number
/// needs, and each step reads as "Step 1 of 3" and then its sentence.
class _Steps extends StatelessWidget {
  const _Steps(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final steps = Descriptions.steps(text);
    final number = TextStyles.tabularOf(TextStyles.footnote);
    final line = _lineHeight(context, TextStyles.body);
    final width = math.max(
      line,
      _widestNumber(context, steps.length, number) + Space.sm,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: [
        for (final (i, step) in steps.indexed)
          MergeSemantics(
            child: Semantics(
              label: 'Step ${i + 1} of ${steps.length}',
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.sm,
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: width,
                      height: line,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: p.kinds.lift,
                        shape: const StadiumBorder(),
                      ),
                      child: Txt(
                        '${i + 1}',
                        number,
                        color: p.kinds.on,
                        maxLines: 1,
                      ),
                    ),
                  ),
                  Expanded(child: FitTxt(step, TextStyles.body)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The ladder [id] sits on, easiest first: the step to master before it and
/// the one that comes next are named, and each other step opens its page.
class _Ladder extends StatelessWidget {
  const _Ladder({
    required this.steps,
    required this.id,
    required this.name,
    required this.onOpen,
  });

  final List<String> steps;
  final String id;
  final String Function(String) name;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final at = steps.indexOf(Ladders.step(id) ?? '');
    final number = TextStyles.tabularOf(TextStyles.body);
    final numbers = math.max(
      Space.xl,
      _widestNumber(context, steps.length, number) + Space.sm,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupHeader('Learn in this order'),
        Group(
          children: [
            for (final (i, step) in steps.indexed)
              GroupRow(
                first: i == 0,
                onTap: step == id ? null : () => onOpen(step),
                children: [
                  SizedBox(
                    width: numbers,
                    child: Txt('${i + 1}', number, color: p.fg2),
                  ),
                  Expanded(
                    child: BesideOrUnder(
                      lead: Txt(
                        name(step),
                        i == at ? TextStyles.headline : TextStyles.body,
                        color: i == at ? p.fg : p.fg2,
                      ),
                      trail: switch (_ladderNote(i, at, step, id)) {
                        null => const SizedBox.shrink(),
                        final note => Txt(
                          note,
                          TextStyles.subhead,
                          color: i == at ? p.accent : p.fg2,
                        ),
                      },
                    ),
                  ),
                  if (step != id)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: Space.xs,
                      ),
                      child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

String? _ladderNote(int i, int at, String step, String id) {
  if (i == at - 1) return 'Master first';
  if (i == at) {
    return step == id
        ? 'This one'
        : id.startsWith('weighted_')
        ? 'Without weight'
        : 'Without help';
  }
  if (i == at + 1) return 'Next';
  return null;
}

/// The page's half from the log: estimated and tested 1RM over time, or
/// against body weight or other lifters, then what comes next and the last
/// workout. [onRecordMax] opens a quick log of one single.
class _Logged extends StatefulWidget {
  const _Logged({
    super.key,
    required this.state,
    required this.log,
    required this.view,
    required this.onView,
    required this.female,
    required this.birthYear,
    required this.today,
    required this.onStrength,
    required this.onBody,
    required this.onSaveMeta,
    required this.onRecordMax,
  });

  final AppState state;
  final ExerciseLog log;
  final int view;
  final ValueChanged<int> onView;
  final bool female;
  final int? birthYear;
  final Day today;
  final VoidCallback? onStrength;
  final VoidCallback? onBody;
  final ValueChanged<ExerciseMeta> onSaveMeta;
  final VoidCallback onRecordMax;

  @override
  State<_Logged> createState() => _LoggedState();
}

class _LoggedState extends State<_Logged> {
  var _editingFactor = false;
  late var _factorInput = '${(_factor * 100).round()}';

  double get _factor =>
      widget.state.builtins.factor(
        widget.log.id,
        widget.state.exerciseMeta[widget.log.id],
      ) ??
      1.0;

  void _saveFactor() {
    if (!_editingFactor) return;
    final pct = int.tryParse(_factorInput);
    if (pct != null && pct > 0) {
      widget.onSaveMeta(
        ExerciseMeta(exercise: widget.log.id, bodyweightFactor: pct / 100.0),
      );
    }
    setState(() => _editingFactor = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = widget.state;
    final log = widget.log;
    final isBodyweight = state.builtins.calisthenics(log.id);
    final hold = state.builtins.hold(log.id);
    final own = [
      for (final b in log.bests)
        if (b.e1rm > 0) b,
    ];
    final bests = recentBests(own);
    final normLift = NormLift.of(log.id);
    final view = widget.view;
    final current = rated(log);
    final out = <Widget>[];
    if (hold) out.add(_HoldProgress(log, widget.today));
    if (bests.isNotEmpty) {
      out.addAll([
        const GroupHeader('Progress', inset: 0),
        Segmented(
          ['Weight', 'Per body weight', if (normLift != null) 'Percentile'],
          view,
          widget.onView,
        ),
      ]);
    }
    Widget? shown(int v) => switch (v) {
      2 when normLift != null && current != null => LiftStanding(
        lift: normLift,
        rated: current,
        peer: state.peer(widget.female, widget.birthYear, widget.today),
        onStrength: widget.onStrength,
        onBody: widget.onBody,
      ),
      1 when bests.isNotEmpty => _RelativeStrength(
        state,
        bests,
        own,
        widget.today,
      ),
      _ when bests.isNotEmpty => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _weight(context, log, bests, own, isBodyweight),
      ),
      _ => null,
    };
    if (shown(view) case final w?) {
      out.add(
        _Tallest(
          hidden: [
            for (var v = 0; v < (normLift == null ? 2 : 3); v++)
              if (v != view) ?shown(v),
          ],
          child: w,
        ),
      );
    }
    if (isBodyweight && !hold) {
      final pct = (_factor * 100).round();
      final def = ((state.builtins.baseFactor(log.id) ?? 1.0) * 100).round();
      out.addAll([
        const GroupHeader('Bodyweight factor'),
        Group(
          children: [
            if (_editingFactor) ...[
              GroupRow(
                first: true,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt('Factor (%)', TextStyles.headline),
                        Txt('Default $def%', TextStyles.footnote, color: p.fg2),
                      ],
                    ),
                  ),
                  NumberField(
                    _factorInput,
                    (v) => setState(
                      () => _factorInput = v.replaceAll(RegExp('[^0-9]'), ''),
                    ),
                    label: 'Factor (%)',
                    width: 60,
                    onCommit: _saveFactor,
                    autofocus: true,
                  ),
                ],
              ),
              GroupRow(
                first: false,
                onTap: _saveFactor,
                children: [
                  Txt('Save factor', TextStyles.body, color: p.accent),
                ],
              ),
            ] else
              GroupRow(
                first: true,
                onTap: () => setState(() {
                  _factorInput = '$pct';
                  _editingFactor = true;
                }),
                children: [
                  Expanded(
                    child: BesideOrUnder(
                      lead: Txt('Bodyweight factor', TextStyles.headline),
                      trail: Txt(
                        '$pct%',
                        TextStyles.tabularOf(TextStyles.subhead),
                        color: p.fg2,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: Space.xs),
                    child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                  ),
                ],
              ),
          ],
        ),
      ]);
    }
    final next = [
      ...nextTime(state, log.id),
      if (isBodyweight && !hold)
        (
          'Progression',
          calisthenicsProgression(
            log.id,
            log.last.$2,
            state.exerciseMeta[log.id],
          ).suggestion,
        ),
    ];
    if (next.isNotEmpty) {
      out.addAll([
        const GroupHeader('Next time'),
        Group(
          children: [
            for (final (i, (k, v)) in next.indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Expanded(
                    child: BesideOrUnder(
                      lead: Txt(k, TextStyles.body),
                      trail: Txt(
                        v,
                        TextStyles.tabularOf(TextStyles.body),
                        color: p.fg2,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ]);
    }
    final (session, sets) = log.last;
    final top = sets.length == 1 && sets.single.sets != null
        ? sets.single
        : null;
    out.add(
      GroupHeader(
        'Last workout · ${session.title}, '
        '${Fmt.date(session.startedAt.date, widget.today)}',
      ),
    );
    if (top == null) {
      out.add(
        SetList(
          sets: [...sets]
            ..sort(
              (a, b) => a.tier != b.tier
                  ? a.tier.compareTo(b.tier)
                  : a.setIndex.compareTo(b.setIndex),
            ),
        ),
      );
    } else {
      final tab = TextStyles.tabularOf(TextStyles.body);
      out.add(
        Group(
          children: [
            GroupRow(
              first: true,
              children: [
                Expanded(child: Txt('Top set', TextStyles.body)),
                Txt(loadTimes(top.weight, top.reps), tab, color: p.fg2),
              ],
            ),
            GroupRow(
              first: false,
              children: [
                Expanded(child: Txt('Sets', TextStyles.body)),
                Txt('${top.sets}', tab, color: p.fg2),
              ],
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: out,
    );
  }

  List<Widget> _weight(
    BuildContext context,
    ExerciseLog log,
    List<SessionBest> bests,
    List<SessionBest> own,
    bool isBodyweight,
  ) {
    final p = RepsilonTheme.of(context);
    final first = bests.first;
    final last = bests.last;
    final delta = last.e1rm - first.e1rm;
    final since = Fmt.shortDate(first.at.date, widget.today);
    final change = bests.length == 1
        ? null
        : delta > 0
        ? 'up $delta lb since $since'
        : delta < 0
        ? 'down ${-delta} lb since $since'
        : 'same as $since';
    final from = switch (log.recentBestSet()) {
      null => null,
      final s => 'from ${loadTimes(s.lb, s.text)}',
    };
    final tested = testedMax(log);
    final maxes = testedMaxes(log, [for (final b in bests) b.at]);
    return [
      const SizedBox(height: Space.lg),
      if (tested == null)
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: Space.sm,
          children: [
            Txt(lb(last.e1rm), TextStyles.title1),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Txt(
                ['estimated 1RM', ?from].join(' ') +
                    (change == null ? '' : ', $change'),
                TextStyles.subhead,
                color: p.fg2,
              ),
            ),
          ],
        )
      else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MaxStat(
                lb(last.e1rm),
                'Estimated 1RM',
                [?from, ?change].join(', '),
              ),
            ),
            Expanded(
              child: _MaxStat(
                lb(tested.lb),
                'Tested 1RM',
                'Heaviest single, ${Fmt.shortDate(tested.at.date, widget.today)}',
              ),
            ),
          ],
        ),
      const SizedBox(height: Space.md),
      LineChart(
        today: widget.today,
        series: [
          ([for (final b in bests) Pt(b.at, b.e1rm.toDouble())], p.accent),
          ([for (final b in bests) Pt(b.at, b.topWeight.toDouble())], p.fg2),
          if (maxes.isNotEmpty)
            ([for (final m in maxes) Pt(m.at, m.lb.toDouble())], p.fg),
        ],
        names: ['Est.', 'Top', if (maxes.isNotEmpty) 'Tested'],
        title: 'Estimated 1RM',
        rings: {
          for (final b in bests)
            if (b.topOnly) b.at,
        },
        note: (t) {
          final i = bests.indexWhere((b) => b.at == t);
          if (i < 0) return null;
          final (b, o) = (bests[i], own[i]);
          return b.e1rm == o.e1rm && b.topWeight == o.topWeight
              ? null
              : 'That workout: Est. ${lb(o.e1rm)}, Top ${lb(o.topWeight)}';
        },
      ),
      if (!isBodyweight) ...[
        const SizedBox(height: Space.lg),
        PillButton('Record a max', widget.onRecordMax, glyph: Glyph.plus),
      ],
    ];
  }
}

/// A hold's progress: its longest hold of each workout in seconds, a
/// one-sided hold's longer side, the weight held in each point's readout.
class _HoldProgress extends StatelessWidget {
  const _HoldProgress(this.log, this.today);

  final ExerciseLog log;
  final Day today;

  static int _longer(SetLogged s) =>
      math.max(s.seconds ?? 0, math.max(s.left ?? 0, s.right ?? 0));

  List<SessionBest> _holds() => [
    for (final (s, sets) in log.sessions)
      if (holdBest(s.startedAt, sets) case final h?)
        if (maxWithOrNull(
              sets,
              compareBy<SetLogged>([_longer, (x) => x.weight]),
            )
            case final top?)
          h.copyWith(topReps: _longer(top), topWeight: top.weight),
  ];

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final holds = _holds();
    if (holds.isEmpty) return const SizedBox.shrink();
    final last = holds.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupHeader('Progress', inset: 0),
        const SizedBox(height: Space.lg),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: Space.sm,
          children: [
            Txt('${last.topReps} s', TextStyles.title1),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Txt(
                'longest hold last workout${atLoad(last.topWeight)}',
                TextStyles.subhead,
                color: p.fg2,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        LineChart(
          today: today,
          series: [
            ([for (final h in holds) Pt(h.at, h.topReps.toDouble())], p.accent),
          ],
          names: const ['Held'],
          unit: '',
          value: (v) => '${roundToInt(v)} s',
          title: 'Longest hold',
          rings: {
            for (final h in holds)
              if (h.topOnly) h.at,
          },
          note: (t) {
            for (final h in holds) {
              if (h.at == t) {
                return h.topWeight == 0 ? null : 'At ${lb(h.topWeight)}';
              }
            }
            return null;
          },
        ),
      ],
    );
  }
}

/// One of the page's two maxes: its weight, what it is, and a line under
/// that. Read aloud as one, named first.
class _MaxStat extends StatelessWidget {
  const _MaxStat(this.value, this.what, this.note);

  final String value;
  final String what;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Semantics(
      label: ['$what $value', ?note].join(', '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(value, TextStyles.title1),
          Txt(what, TextStyles.subhead, color: p.fg2),
          if (note case final n?) Txt(n, TextStyles.footnote, color: p.fg2),
        ],
      ),
    );
  }
}

/// The lift's estimated 1RM as a multiple of body weight over time.
class _RelativeStrength extends StatelessWidget {
  const _RelativeStrength(this.state, this.bests, this.own, this.today);

  final AppState state;
  final List<SessionBest> bests;
  final List<SessionBest> own;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final daily = state.averageBodyWeight();
    final rs = ratios(bests, daily);
    final owns = {for (final o in ratios(own, daily)) o.at: o};
    if (rs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.lg),
        child: EmptyState(
          'No body weight yet',
          body: daily.isEmpty
              ? null
              : 'All before your first weigh-in on '
                    '${Fmt.shortDate(state.weighIns().first.at.date, today)}',
        ),
      );
    }
    final first = rs.first;
    final last = rs.last;
    final delta = ratioChange(first, last);
    final since = Fmt.shortDate(first.at.date, today);
    final left = bests.length - rs.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.lg),
        Txt(ratioText(last.ratio), TextStyles.title1),
        Txt(
          'body weight${switch (delta) {
            _ when rs.length == 1 => '',
            >= 0.005 => ', up ${javaFixed(delta, 2)} since $since',
            <= -0.005 => ', down ${javaFixed(-delta, 2)} since $since',
            _ => ', same as $since',
          }}',
          TextStyles.subhead,
          color: p.fg2,
        ),
        const SizedBox(height: Space.md),
        LineChart(
          today: today,
          series: [
            ([for (final r in rs) Pt(r.at, r.ratio)], p.accent),
          ],
          names: const [''],
          title: 'Estimated 1RM per body weight',
          unit: '×',
          minSpan: 0.3,
          value: ratioText,
          note: (t) {
            final o = owns[t];
            final r = rs.where((r) => r.at == t).firstOrNull;
            if (o == null || r == null) return null;
            return ratioText(o.ratio) == ratioText(r.ratio)
                ? null
                : 'That workout: ${ratioText(o.ratio)}';
          },
        ),
        GroupFooter(
          'Estimated 1RM ${lb(last.e1rm)} at ${lbTenths(last.bodyWeight)} '
          '7-day average body weight',
        ),
        if (left > 0)
          GroupFooter(
            '$left earlier ${left == 1 ? 'workout' : 'workouts'} before '
            'your first weigh-in',
          ),
      ],
    );
  }
}
