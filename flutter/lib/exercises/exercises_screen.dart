import 'package:flutter/widgets.dart';

import '../engine/programs.dart';
import '../form/motions.dart';
import '../history/deletes.dart';
import '../log/app_state.dart';
import '../log/body_weight.dart';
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
import '../workout/pickers.dart' show matches;
import '../history/history_math.dart';
import 'library.dart';
import 'lift_math.dart';
import 'weigh_in.dart';

/// The Exercises tab: a search field and three filters (muscle, equipment,
/// and isometric or dynamic) that stay in reach as the page scrolls, the
/// muscle map of the day, week or month, body weight and Strength, then every
/// exercise the app knows: the ones logged first, most recent first with
/// their estimated 1RM, then the rest A to Z. Typing or filtering narrows
/// both and hides the rest of the tab; what was typed and filtered stays
/// for the next time the tab opens ([ExercisesFind]).
class ExercisesScreen extends StatefulWidget {
  const ExercisesScreen({
    super.key,
    required this.state,
    required this.now,
    required this.apply,
    required this.onOpen,
    required this.onBodyWeight,
    this.onStrength,
    this.female = false,
    this.birthYear,
    this.onBack,
  });

  final AppState state;
  final Stamp Function() now;
  final Apply apply;
  final ValueChanged<String> onOpen;
  final VoidCallback onBodyWeight;
  final VoidCallback? onStrength;
  final bool female;
  final int? birthYear;
  final VoidCallback? onBack;

  @override
  State<ExercisesScreen> createState() => _ExercisesScreenState();
}

/// What the Exercises tab searches for and filters by, kept while the app
/// runs, as `MainActivity.kt` keeps `exercisesQuery` and `exercisesFilter`.
abstract final class ExercisesFind {
  static var query = '';
  static var filter = const LibraryFilter();
}

class _ExercisesScreenState extends State<ExercisesScreen>
    with Deletes<ExercisesScreen>, WeighIns<ExercisesScreen> {
  var _picking = false;
  var _facet = FilterFacet.muscle;
  var _span = MuscleSpan.week;

  @override
  AppState get deleteState => widget.state;

  @override
  Apply get deleteApply => widget.apply;

  @override
  Stamp Function() get weighInNow => widget.now;

  void _setFilter(LibraryFilter f) => setState(() {
    ExercisesFind.filter = f;
    _picking = false;
  });

  String get _query => ExercisesFind.query;
  LibraryFilter get _filter => ExercisesFind.filter;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = widget.state;
    final today = widget.now().date;
    final seen = _Seen.of(state);
    final logs = seen.logs;
    final library = seen.library;
    final searching = _query.trim().isNotEmpty;
    final finding = searching || _filter.any;
    final mine = [
      for (final l in logs)
        if (!finding ||
            (_filter.keeps(l.id) &&
                (!searching || matches(_query, state.name(l.id), l.id))))
          l,
    ];
    final rest = [
      for (final m in library)
        if (!finding ||
            (_filter.keeps(m.id) &&
                (!searching || matches(_query, m.name, m.id))))
          m,
    ];
    final choices = seen.choices;
    final pad = EdgeInsets.symmetric(horizontal: Space.lg);
    Widget box(Widget child) => SliverPadding(
      padding: pad,
      sliver: SliverToBoxAdapter(child: child),
    );
    final slivers = <Widget>[
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.onBack case final back?)
              NavRow(onBack: back)
            else
              const SizedBox(height: 52),
            Semantics(
              header: true,
              child: Txt('Exercises', TextStyles.largeTitle),
            ),
            const SizedBox(height: Space.md),
          ],
        ),
      ),
      PinnedHeaderSliver(
        child: ScrollEdge(
          child: Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: pad,
                  child: SearchField(
                    _query,
                    (q) => setState(() => ExercisesFind.query = q),
                  ),
                ),
                const SizedBox(height: Space.sm),
                FilterPills(
                  filter: _filter,
                  onPick: (facet) => setState(() {
                    _facet = facet;
                    _picking = true;
                  }),
                  onClear: () => _setFilter(const LibraryFilter()),
                ),
              ],
            ),
          ),
        ),
      ),
      if (!finding)
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: Space.lg),
              _SpanMap(
                state,
                today,
                widget.female,
                _span,
                (s) => setState(() => _span = s),
              ),
              const SizedBox(height: Space.xxl),
              _BodyAndStrength(
                state: state,
                today: today,
                female: widget.female,
                birthYear: widget.birthYear,
                onBodyWeight: widget.onBodyWeight,
                onStrength: widget.onStrength,
              ),
            ],
          ),
        ),
      if (finding && mine.isEmpty && rest.isEmpty)
        box(
          Padding(
            padding: const EdgeInsets.only(top: Space.x4),
            child: Column(
              children: [
                Txt(
                  searching
                      ? 'No exercises match “${_query.trim()}”'
                      : 'No exercises match these filters',
                  TextStyles.headline,
                  align: TextAlign.center,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: Space.xs),
                  child: Txt(
                    !_filter.any
                        ? 'Check the spelling, or try part of the name.'
                        : searching
                        ? 'Clear the filters to search every exercise.'
                        : 'Clear them to see every exercise.',
                    TextStyles.subhead,
                    color: p.fg2,
                    align: TextAlign.center,
                  ),
                ),
                if (_filter.any) ...[
                  const SizedBox(height: Space.lg),
                  PillButton(
                    'Clear filters',
                    () => _setFilter(const LibraryFilter()),
                  ),
                ],
              ],
            ),
          ),
        ),
      if (mine.isNotEmpty) ...[
        box(
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.lg,
              end: Space.lg + Space.xs + Sizes.icon,
              top: Space.xxl,
              bottom: Space.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Txt('Lifts', TextStyles.footnote, color: p.fg2),
                ),
                Txt('Estimated 1RM', TextStyles.footnote, color: p.fg2),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: pad,
          sliver: SliverList.builder(
            itemCount: mine.length,
            itemBuilder: (context, i) => GroupSlice(
              i,
              mine.length,
              key: ValueKey('log/${mine[i].id}'),
              child: _LoggedRow(
                state: state,
                log: mine[i],
                first: i == 0,
                onTap: () => widget.onOpen(mine[i].id),
              ),
            ),
          ),
        ),
      ],
      if (rest.isNotEmpty) ...[
        box(GroupHeader(logs.isEmpty ? 'All exercises' : 'More exercises')),
        SliverPadding(
          padding: pad,
          sliver: SliverList.builder(
            itemCount: rest.length,
            itemBuilder: (context, i) => GroupSlice(
              i,
              rest.length,
              key: ValueKey('move/${rest[i].id}'),
              child: FigureRow(
                id: rest[i].id,
                name: rest[i].name,
                detail: primaryMuscles(rest[i].id),
                first: i == 0,
                onTap: () => widget.onOpen(rest[i].id),
              ),
            ),
          ),
        ),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: Space.x3)),
    ];
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: p.bg,
            child: OverBottom(
              body: (room) => Padding(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top,
                ),
                child: CustomScrollView(
                  slivers: [
                    ...slivers,
                    SliverToBoxAdapter(child: SizedBox(height: room)),
                  ],
                ),
              ),
              bottom: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  undoBar(),
                  BottomBar(
                    children: [
                      PillButton(
                        'Log weight',
                        openWeighIn,
                        primary: true,
                        glyph: Glyph.plus,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Sheet(
            visible: _picking,
            onDismiss: () => setState(() => _picking = false),
            children: switch (_facet) {
              FilterFacet.muscle => filterSheet<Muscle>(
                context,
                title: 'Muscle',
                all: 'All muscles',
                choices: [for (final m in choices.$1) (m, m.label)],
                set: _filter.muscle,
                onPick: (m) => _setFilter(_filter.withMuscle(m)),
              ),
              FilterFacet.equipment => filterSheet<Equipment>(
                context,
                title: 'Equipment',
                all: 'All equipment',
                choices: [for (final e in choices.$2) (e, e.label)],
                set: _filter.equipment,
                onPick: (e) => _setFilter(_filter.withEquipment(e)),
              ),
              FilterFacet.type => filterSheet<MoveType>(
                context,
                title: 'Type',
                body:
                    'Isometric exercises are holds you time, like a plank. '
                    'Dynamic ones are reps.',
                all: 'All types',
                choices: [for (final t in MoveType.values) (t, t.label)],
                set: _filter.type,
                onPick: (t) => _setFilter(_filter.withType(t)),
              ),
            },
          ),
        ),
        weighInLayer(context),
        ...deleteLayers(context, undo: false),
      ],
    );
  }
}

/// The moves of the figures in the rows the Exercises tab lists, in its
/// order, each once.
List<String> listedMoves(AppState state) {
  final seen = _Seen.of(state);
  return {
    for (final l in seen.logs) ?Motions.resolve(l.id),
    for (final m in seen.library) ?Motions.resolve(m.id),
  }.toList();
}

/// What the tab's first build works out, step by step, to be done ahead of
/// time ([ExercisesAhead]): the lists and filter choices, body weight,
/// Strength, each logged row's line, and the muscle map's paths.
List<void Function()> tabSteps(
  AppState state, {
  required bool female,
  required int? birthYear,
  required Day today,
}) {
  final seen = _Seen.of(state);
  return [
    () => seen.choices,
    () => seen.average,
    () => seen.lifts,
    () => seen.total(female, birthYear, today),
    () {
      for (final l in seen.logs) {
        seen.row(l);
      }
    },
    () {
      for (final v in bodyViews.values) {
        v.sides;
      }
    },
  ];
}

/// What the tab shows of a state that takes its whole history to work out,
/// worked out once per state: a write makes a new state.
final class _Seen {
  _Seen(this.state);

  static final _all = Expando<_Seen>();

  static _Seen of(AppState state) => _all[state] ??= _Seen(state);

  final AppState state;
  late final logs = state.exerciseLogs();
  late final library = libraryMoves(state, {for (final l in logs) l.id});
  late final choices = filterChoices([
    for (final id in state.moves.keys)
      if (!state.remappedFrom.contains(id)) id,
  ]);
  late final daily = state.dailyBodyWeight();
  late final average = sevenDayAverage(daily);
  late final lifts = ratedLifts(state);
  final _totals = <(bool, int?, Day), Standing?>{};
  final _rows = <String, (String, int?)>{};

  Standing? total(bool female, int? birthYear, Day today) =>
      _totals.putIfAbsent((female, birthYear, today), () {
        final peer = state.peer(female, birthYear, today);
        return peer == null
            ? null
            : overall({for (final e in lifts.entries) e.key: e.value.lb}, peer);
      });

  /// A logged row's line under its name and its estimated 1RM.
  (String, int?) row(ExerciseLog log) => _rows.putIfAbsent(log.id, () {
    final e1rm = log.bests.isEmpty ? null : recentBests(log.bests).last.e1rm;
    final set = log.recentBestSet();
    final holds = log.holds();
    final held = holds.isEmpty
        ? null
        : holds.reduce(
            (a, b) =>
                b.topReps > a.topReps ||
                    (b.topReps == a.topReps && b.topWeight > a.topWeight)
                ? b
                : a,
          );
    return (
      set != null
          ? 'Best ${lb(set.lb)} × ${repsDrawn(set.text)}, '
                '${Fmt.shortDate(set.at.date)}'
          : held != null
          ? 'Best ${lb(held.topWeight)} × ${repsDrawn(held.reps)}, '
                '${Fmt.shortDate(held.at.date)}'
          : Fmt.shortDate(log.last.$1.startedAt.date),
      e1rm,
    );
  });
}

class _BodyAndStrength extends StatelessWidget {
  const _BodyAndStrength({
    required this.state,
    required this.today,
    required this.female,
    required this.birthYear,
    required this.onBodyWeight,
    required this.onStrength,
  });

  final AppState state;
  final Day today;
  final bool female;
  final int? birthYear;
  final VoidCallback onBodyWeight;
  final VoidCallback? onStrength;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final seen = _Seen.of(state);
    final daily = seen.daily;
    final avg = seen.average;
    final lifts = seen.lifts;
    final total = seen.total(female, birthYear, today);
    final chevron = Padding(
      padding: const EdgeInsetsDirectional.only(start: Space.xs),
      child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
    );
    return Group(
      children: [
        GroupRow(
          first: true,
          onTap: onBodyWeight,
          children: [
            Expanded(
              child: BesideOrUnder(
                lead: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt('Body weight', TextStyles.headline),
                    Txt(
                      avg.isEmpty
                          ? 'No weigh-ins yet'
                          : '7-day average ${lbTenths(avg.values.last)}',
                      TextStyles.footnote,
                      color: p.fg2,
                    ),
                  ],
                ),
                trail: daily.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: Space.sm,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Txt(
                              lbTenths(daily.values.last),
                              TextStyles.tabularOf(TextStyles.subhead),
                            ),
                            Txt(
                              Fmt.shortDate(daily.keys.last),
                              TextStyles.caption,
                              color: p.fg2,
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            chevron,
          ],
        ),
        if (lifts.isNotEmpty)
          GroupRow(
            first: false,
            onTap: onStrength,
            children: [
              Expanded(
                child: BesideOrUnder(
                  lead: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt('Strength', TextStyles.headline),
                      Txt(
                        total == null
                            ? 'Your lifts among lifters like you'
                            : 'Total ${total.lb} lb among lifters like you',
                        TextStyles.footnote,
                        color: p.fg2,
                      ),
                    ],
                  ),
                  trail: total == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: Space.sm,
                          ),
                          child: Txt(
                            ordinal(total.rank),
                            TextStyles.tabularOf(TextStyles.subhead),
                          ),
                        ),
                ),
              ),
              if (onStrength != null) chevron,
            ],
          ),
      ],
    );
  }
}

class _LoggedRow extends StatelessWidget {
  const _LoggedRow({
    required this.state,
    required this.log,
    required this.first,
    required this.onTap,
  });

  final AppState state;
  final ExerciseLog log;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (detail, e1rm) = _Seen.of(state).row(log);
    return FigureRow(
      id: log.id,
      name: state.name(log.id),
      detail: detail,
      first: first,
      onTap: onTap,
      trailing: e1rm == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: Space.sm),
              child: Txt(lb(e1rm), TextStyles.tabularOf(TextStyles.subhead)),
            ),
    );
  }
}

String _sets(int n) => n == 0 ? 'No sets' : plural(n, 'set');

/// The muscle map shaded by the [span]'s sets, its key, and the switch
/// between spans.
class _SpanMap extends StatelessWidget {
  const _SpanMap(this.state, this.today, this.female, this.span, this.onSpan);

  final AppState state;
  final Day today;
  final bool female;
  final MuscleSpan span;
  final ValueChanged<MuscleSpan> onSpan;

  @override
  Widget build(BuildContext context) {
    final window = muscleWindow(today, span);
    final work = state.muscleWork(window.$1, window.$2);
    final days = baselineDays(span, window);
    final none = work.values.every((w) => w.sets <= 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BlurSwap(
          child: Column(
            key: ValueKey(span),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MuscleMap(
                levels: Muscles.levels(work, days),
                female: female,
                label: musclesWorked(work, _sets),
                height: Sizes.spanMap,
                say: (m) => _sets(work[m]?.sets ?? 0),
              ),
              const SizedBox(height: Space.sm),
              Center(
                child: MuscleKey(
                  none
                      ? _sets(0)
                      : '0 to ${_sets(Muscles.full(work, days).round().clamp(1, 1 << 30))}',
                  swatch: !none,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Segmented(
          const ['Day', 'Week', 'Month'],
          span.index,
          (i) => onSpan(MuscleSpan.values[i]),
        ),
      ],
    );
  }
}
