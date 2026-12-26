import 'package:flutter/widgets.dart';

import '../engine/programs.dart';
import '../form/motions.dart';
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
import '../workout/format.dart';
import '../workout/pickers.dart' show fold, matches;
import '../history/history_math.dart';
import 'library.dart';
import 'lift_math.dart';

/// The Exercises tab: a search field and three filters (muscle, equipment,
/// and isometric or dynamic) that stay in reach as the page scrolls, the
/// muscle map of the day, week or month, folded until opened, body weight and
/// Strength, then the lifter's own lifts (the ones logged, most recent first
/// with their estimated 1RM, then the program's others) and every other
/// exercise A to Z. Typing or filtering narrows both lists and hides the rest
/// of the tab; what was typed and filtered stays for the next time the tab
/// opens ([ExercisesFind]).
class ExercisesScreen extends StatefulWidget {
  const ExercisesScreen({
    super.key,
    required this.state,
    required this.now,
    required this.onOpen,
    this.rowKey,
    required this.onBodyWeight,
    this.onStrength,
    this.female = false,
    this.birthYear,
    this.onBack,
    this.mapOpen = false,
    this.onMapOpen,
  });

  final AppState state;
  final Stamp Function() now;
  final ValueChanged<String> onOpen;
  final GlobalKey Function(String)? rowKey;
  final VoidCallback onBodyWeight;
  final VoidCallback? onStrength;
  final bool female;
  final int? birthYear;
  final VoidCallback? onBack;

  /// Whether the muscle map starts open, and what keeps it as it is left.
  final bool mapOpen;
  final ValueChanged<bool>? onMapOpen;

  @override
  State<ExercisesScreen> createState() => _ExercisesScreenState();
}

/// What the Exercises tab searches for and filters by, kept while the app
/// runs, as `MainActivity.kt` keeps `exercisesQuery` and `exercisesFilter`.
abstract final class ExercisesFind {
  static var query = '';
  static var filter = const LibraryFilter();
}

class _ExercisesScreenState extends State<ExercisesScreen> {
  var _picking = false;
  var _facet = FilterFacet.muscle;
  var _span = MuscleSpan.week;
  late var _mapOpen = widget.mapOpen;

  void _toggleMap() {
    setState(() => _mapOpen = !_mapOpen);
    widget.onMapOpen?.call(_mapOpen);
  }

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
    final searching = _query.trim().isNotEmpty;
    final finding = searching || _filter.any;
    final mine = byMatch(_query, [
      for (final id in seen.own)
        if (!finding ||
            (_filter.keeps(id) &&
                (!searching || matches(_query, state.name(id), id))))
          id,
    ], state.name);
    final rest = byMatch(_query, [
      for (final m in seen.library)
        if (!finding ||
            (_filter.keeps(m.id) &&
                (!searching || matches(_query, m.name, m.id))))
          m,
    ], (m) => m.name);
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
              const SizedBox(height: Space.sm),
            Semantics(
              header: true,
              child: FitTxt('Exercises', TextStyles.largeTitle),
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
                FilterRow(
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
          Padding(
            padding: const EdgeInsets.only(top: Space.lg),
            child: _BodyAndStrength(
              state: state,
              today: today,
              female: widget.female,
              birthYear: widget.birthYear,
              onBodyWeight: widget.onBodyWeight,
              onStrength: widget.onStrength,
              mapOpen: _mapOpen,
              onMap: _toggleMap,
              map: () => _SpanMap(
                state,
                today,
                widget.female,
                _span,
                (s) => setState(() => _span = s),
              ),
            ),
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
                if (mine.any(logs.containsKey))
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
              key: ValueKey('own/${mine[i]}'),
              child: _OwnRow(
                source: widget.rowKey?.call(mine[i]),
                state: state,
                id: mine[i],
                today: today,
                first: i == 0,
                onTap: () => widget.onOpen(mine[i]),
              ),
            ),
          ),
        ),
      ],
      if (rest.isNotEmpty) ...[
        box(
          GroupHeader(
            mine.isNotEmpty
                ? 'More exercises'
                : finding
                ? 'Exercises'
                : 'All exercises',
          ),
        ),
        SliverPadding(
          padding: pad,
          sliver: SliverList.builder(
            itemCount: rest.length,
            itemBuilder: (context, i) => GroupSlice(
              i,
              rest.length,
              key: ValueKey('move/${rest[i].id}'),
              child: FigureRow(
                source: widget.rowKey?.call(rest[i].id),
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
      SliverToBoxAdapter(
        child: SizedBox(
          height: Space.x3 + MediaQuery.paddingOf(context).bottom,
        ),
      ),
    ];
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: p.bg,
            child: Padding(
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              child: CustomScrollView(slivers: slivers),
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
                all: 'All types',
                choices: [for (final t in MoveType.values) (t, t.label)],
                set: _filter.type,
                onPick: (t) => _setFilter(_filter.withType(t)),
                glyph: (t) => switch (t) {
                  MoveType.hold => Glyph.hold,
                  MoveType.reps => Glyph.repeat,
                },
                hint: (t) => switch (t) {
                  MoveType.hold => 'Holds you time, like a plank',
                  MoveType.reps => 'Moves you count in reps',
                },
              ),
            },
          ),
        ),
      ],
    );
  }
}

/// [items] with the ones named [query] exactly first, then the ones whose
/// name starts with it, each kept in its own order.
List<T> byMatch<T>(String query, List<T> items, String Function(T) name) {
  final q = fold(query);
  if (q.isEmpty) return items;
  int rank(T t) => switch (fold(name(t))) {
    final n when n == q => 0,
    final n when n.startsWith(q) => 1,
    _ => 2,
  };
  return [for (var r = 0; r < 3; r++) ...items.where((t) => rank(t) == r)];
}

/// The moves of the figures in the rows the Exercises tab lists, in its
/// order, each once.
List<String> listedMoves(AppState state) {
  final seen = _Seen.of(state);
  return {
    for (final id in seen.own) ?Motions.resolve(id),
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
      for (final l in seen.logs.values) {
        seen.row(l, today);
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
  late final logs = {for (final l in state.exerciseLogs()) l.id: l};

  /// The lifter's own lifts: the ones logged, most recent first, then the
  /// others in the program, in its order.
  late final own = <String>{
    ...logs.keys,
    if (state.started)
      for (final d in state.program.days)
        for (final s in state.slots(state.program, d)) s.ex,
  }.toList();
  late final library = libraryMoves(state, own.toSet());
  late final choices = filterChoices([
    for (final id in state.moves.keys)
      if (!state.remappedFrom.contains(id)) id,
  ]);
  late final daily = state.dailyBodyWeight();
  late final average = sevenDayAverage(daily);
  late final lifts = ratedLifts(state);
  final _totals = <(bool, int?, Day), Standing?>{};
  final _rows = <(String, Day), (String, int?)>{};

  Standing? total(bool female, int? birthYear, Day today) =>
      _totals.putIfAbsent((female, birthYear, today), () {
        final peer = state.peer(female, birthYear, today);
        return peer == null
            ? null
            : overall({for (final e in lifts.entries) e.key: e.value.lb}, peer);
      });

  /// A logged row's line under its name and its estimated 1RM.
  (String, int?) row(ExerciseLog log, Day today) =>
      _rows.putIfAbsent((log.id, today), () {
        final e1rm = log.bests.isEmpty ? 0 : recentBests(log.bests).last.e1rm;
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
              ? 'Best ${loadTimes(set.lb, set.text)}, '
                    '${Fmt.shortDate(set.at.date, today)}'
              : held != null
              ? 'Best ${loadTimes(held.topWeight, held.reps)}, '
                    '${Fmt.shortDate(held.at.date, today)}'
              : Fmt.shortDate(log.last.$1.startedAt.date, today),
          e1rm == 0 ? null : e1rm,
        );
      });
}

/// The muscle map under its row, which folds it, then body weight and
/// Strength.
class _BodyAndStrength extends StatefulWidget {
  const _BodyAndStrength({
    required this.state,
    required this.today,
    required this.female,
    required this.birthYear,
    required this.onBodyWeight,
    required this.onStrength,
    required this.mapOpen,
    required this.onMap,
    required this.map,
  });

  final AppState state;
  final Day today;
  final bool female;
  final int? birthYear;
  final VoidCallback onBodyWeight;
  final VoidCallback? onStrength;
  final bool mapOpen;
  final VoidCallback onMap;
  final Widget Function() map;

  @override
  State<_BodyAndStrength> createState() => _BodyAndStrengthState();
}

class _BodyAndStrengthState extends State<_BodyAndStrength> {
  /// The map is worked out only once it is first opened.
  late var _drawn = widget.mapOpen;

  @override
  void didUpdateWidget(_BodyAndStrength old) {
    super.didUpdateWidget(old);
    _drawn |= widget.mapOpen;
  }

  @override
  Widget build(BuildContext context) {
    final _BodyAndStrength(
      :state,
      :today,
      :female,
      :birthYear,
      :onBodyWeight,
      :onStrength,
      :mapOpen,
      :onMap,
    ) = widget;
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
        MergeSemantics(
          child: Semantics(
            value: mapOpen ? 'Open' : 'Folded',
            child: GroupRow(
              first: true,
              onTap: onMap,
              children: [
                Expanded(child: Txt('Muscles worked', TextStyles.headline)),
                AnimatedRotation(
                  turns: mapOpen ? 0.25 : 0,
                  duration: Motion.of(context, Motion.chevron),
                  curve: Motion.easeOutQuart,
                  child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                ),
              ],
            ),
          ),
        ),
        Disclosed(
          open: mapOpen,
          child: _drawn
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.sm,
                    Space.lg,
                    Space.lg,
                  ),
                  child: widget.map(),
                )
              : const SizedBox(width: double.infinity),
        ),
        GroupRow(
          first: false,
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
                              Fmt.shortDate(daily.keys.last, today),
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
                      if (total != null)
                        Txt(
                          'Total ${total.lb} lb among lifters like you',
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

class _OwnRow extends StatelessWidget {
  const _OwnRow({
    required this.source,
    required this.state,
    required this.id,
    required this.today,
    required this.first,
    required this.onTap,
  });

  final AppState state;
  final GlobalKey? source;
  final String id;
  final Day today;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final seen = _Seen.of(state);
    final (detail, e1rm) = switch (seen.logs[id]) {
      final log? => seen.row(log, today),
      null => (primaryMuscles(id), null),
    };
    return FigureRow(
      source: source,
      id: id,
      name: state.name(id),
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

String _sets(double n) => n == 0 ? 'No sets' : halfSets(n);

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
    final none = work.values.every((w) => w.load <= 0);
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
                say: (m) => _sets(work[m]?.load ?? 0),
              ),
              const SizedBox(height: Space.sm),
              Center(
                child: MuscleKey(
                  none
                      ? _sets(0.0)
                      : '0 to ${plural(Muscles.full(work, days).round().clamp(1, 1 << 30), 'set')}',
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
