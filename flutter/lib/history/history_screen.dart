import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../cardio/cardio_math.dart';
import '../cardio/cardio_screen.dart';
import '../engine/activities.dart';
import '../engine/program.dart';
import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/cardio_kcal.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../stretch/stretch_routine.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/pick_time.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import '../workout/format.dart';
import '../workout/pickers.dart' show matches;
import 'charts.dart';
import 'deletes.dart';
import 'history_math.dart';
import 'month_grid.dart';
import 'week_view.dart';

enum HistoryView { week, month, all }

/// History: a large title over a Week, Month, All switch and three
/// swipeable pages, which keep their place while a page is pushed over
/// them. The pages run to the top of the screen: the title scrolls away with
/// the shown page and the switch stays at the top, on the page color. A workout row opens [onOpen], a lift [onExercise], and a cardio
/// session its edit sheet here.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.state,
    required this.now,
    required this.apply,
    required this.pickTime,
    required this.onOpen,
    required this.onExercise,
    this.meals = const [],
    this.initialView = HistoryView.week,
    this.onBack,
  });

  final AppState state;
  final Stamp Function() now;
  final Apply apply;
  final PickTime pickTime;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onExercise;
  final List<Stamp> meals;
  final HistoryView initialView;
  final VoidCallback? onBack;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with PendingUndo, Deletes<HistoryScreen> {
  late var _view = widget.initialView;
  late final _pages = PageController(initialPage: _view.index);
  final _scrolls = [for (final _ in HistoryView.values) ScrollController()];
  final _holds = ValueNotifier(0);
  var _taps = 0;
  var _gliding = false;
  var _top = 0.0;
  var _title = 0.0;
  Day? _monday;
  var _query = '';
  CardioDraft? _draft;
  CardioDraft? _lastDraft;
  var _changing = false;
  Day? _day;
  Day? _lastDay;

  @override
  AppState get deleteState => widget.state;

  @override
  Apply get deleteApply => widget.apply;

  @override
  void dispose() {
    _pages.dispose();
    for (final s in _scrolls) {
      s.dispose();
    }
    final holds = _holds;
    WidgetsBinding.instance.addPostFrameCallback((_) => holds.dispose());
    super.dispose();
  }

  /// Shows view [i]. The views passed on the way there are not the choice; a
  /// drag that stops the pages half way makes the nearest one it.
  Future<void> _select(int i) async {
    final tap = ++_taps;
    setState(() => _view = HistoryView.values[i]);
    _gliding = Motion.on(context);
    if (!_gliding) return _pages.jumpToPage(i);
    await _pages.animateToPage(
      i,
      duration: Motion.pagesSettle,
      curve: Motion.pagesCurve,
    );
    if (!mounted || tap != _taps) return;
    _gliding = false;
    _landed(_pages.page!.round());
  }

  void _landed(int i) {
    if (!_gliding) setState(() => _view = HistoryView.values[i]);
  }

  /// What was logged on [d]: its workout, else its quick log, else its
  /// cardio session, else its stretches in a sheet.
  void _openDay(Day d) {
    final state = widget.state;
    final records = [
      for (final s in state.records)
        if (s.startedAt.toLocalDate() == d) s,
    ];
    final s = records.where((s) => !s.quick).lastOrNull ?? records.lastOrNull;
    if (s != null) return widget.onOpen(s.id);
    final c = state.cardio.values
        .where((c) => c.startedAt.toLocalDate() == d)
        .lastOrNull;
    if (c != null) return _openCardio(c);
    setState(() => _day = _lastDay = d);
  }

  void _openCardio(Cardio c) => setState(() {
    _draft = cardioEdit(c, widget.now());
    _lastDraft = _draft;
  });

  void _update(CardioDraft d) => setState(() {
    _draft = d;
    _lastDraft = d;
  });

  void _saveCardio() {
    final d = _draft;
    if (d == null) return;
    widget.apply(
      Commands.logCardio(
        widget.state,
        d.run.id.isEmpty ? null : d.run.id,
        Activity(d.run.activity, d.run.name),
        d.run.startedAt,
        d.durationSec,
        d.distanceM,
        d.rpeValue,
        d.notes,
        widget.now(),
      ),
    );
    setState(() => _draft = null);
  }

  Future<void> _pickStart() async {
    final d = _draft;
    if (d == null) return;
    final t = await widget.pickTime((
      hour: d.run.startedAt.hour,
      minute: d.run.startedAt.minute,
    ));
    if (t == null || _draft == null || !mounted) return;
    _update(startingAt(_draft!, t.hour, t.minute));
  }

  Future<void> _pickEnd() async {
    final d = _draft;
    if (d == null) return;
    final end = d.run.startedAt.plusSeconds(d.durationSec);
    final t = await widget.pickTime((hour: end.hour, minute: end.minute));
    if (t == null || _draft == null || !mounted) return;
    final c = _draft!;
    _update(
      c.copyWith(
        durationSec: durationEndingAt(
          c.run.startedAt,
          t.hour,
          t.minute,
          c.maxSec,
        ),
      ),
    );
  }

  /// [header], dimmed and deaf to taps while an overlay holds the pages.
  Widget _dimmed(Widget header) => ValueListenableBuilder(
    valueListenable: _holds,
    builder: (context, holds, _) => Stack(
      children: [
        header,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: holds == 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () {},
              child: AnimatedOpacity(
                opacity: holds > 0 ? 1 : 0,
                duration: Motion.of(
                  context,
                  holds > 0 ? Motion.scrimIn : Motion.scrimOut,
                ),
                child: ColoredBox(color: RepsilonTheme.of(context).scrim),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _page(HistoryView view, Widget child) => _Kept(
    child: ListView(
      controller: _scrolls[view.index],
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        _top,
        Space.lg,
        Space.x3 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [child],
    ),
  );

  double _scrolled(int i) =>
      _scrolls[i].hasClients ? math.max(0, _scrolls[i].offset) : 0;

  /// How far the title has scrolled away: the shown page's scroll, blended
  /// between two pages through a swipe so the header never jumps.
  double get _shift {
    final at = _pages.hasClients && _pages.position.hasContentDimensions
        ? _pages.page ?? _view.index.toDouble()
        : _view.index.toDouble();
    final a = at.floor().clamp(0, HistoryView.values.length - 1);
    final b = at.ceil().clamp(0, HistoryView.values.length - 1);
    final off = lerpDouble(_scrolled(a), _scrolled(b), at - a)!;
    return off.clamp(0, math.max(0, _title - Space.lg));
  }

  void _measured(double top, double title) {
    if (mounted && (top != _top || title != _title)) {
      setState(() {
        _top = top;
        _title = title;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final today = widget.now().date;
    final shown = _draft ?? _lastDraft;
    return PageHolds(
      notifier: _holds,
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: p.bg,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ValueListenableBuilder(
                      valueListenable: _holds,
                      builder: (context, holds, _) => PageView(
                        controller: _pages,
                        pageSnapping: false,
                        physics: holds > 0
                            ? const NeverScrollableScrollPhysics()
                            : const SpringPages(),
                        onPageChanged: _landed,
                        children: [
                          _page(
                            HistoryView.week,
                            WeekView(
                              state: widget.state,
                              meals: widget.meals,
                              monday: _monday ?? today.monday,
                              today: today,
                              onWeek: (m) => setState(
                                () => _monday = m.isBefore(today.monday)
                                    ? m
                                    : null,
                              ),
                              onExercise: widget.onExercise,
                              onDay: _openDay,
                            ),
                          ),
                          _page(
                            HistoryView.month,
                            Padding(
                              padding: const EdgeInsets.only(top: Space.lg),
                              child: MonthGrid(
                                state: widget.state,
                                today: today,
                                onDay: _openDay,
                              ),
                            ),
                          ),
                          _Kept(
                            child: AllHistory(
                              state: widget.state,
                              query: _query,
                              onQuery: (q) => setState(() => _query = q),
                              onOpen: widget.onOpen,
                              onCardio: _openCardio,
                              deleting: deleting,
                              onDelete: askDelete,
                              today: today,
                              controller: _scrolls[HistoryView.all.index],
                              top: _top,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_pages, ..._scrolls]),
                      builder: (context, child) => Transform.translate(
                        offset: Offset(0, -_shift),
                        child: child,
                      ),
                      child: _dimmed(
                        ScrollEdge(
                          child: Measured(
                            onHeight: (h) => _measured(h, _title),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                Space.lg,
                                MediaQuery.paddingOf(context).top,
                                Space.lg,
                                0,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Measured(
                                    onHeight: (h) => _measured(_top, h),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (widget.onBack case final back?)
                                          NavRow(onBack: back)
                                        else
                                          const SizedBox(height: Space.sm),
                                        Semantics(
                                          header: true,
                                          child: FitTxt(
                                            'Progress',
                                            TextStyles.largeTitle,
                                          ),
                                        ),
                                        const SizedBox(height: Space.lg),
                                      ],
                                    ),
                                  ),
                                  Segmented(
                                    const ['Week', 'Month', 'All'],
                                    _view.index,
                                    _select,
                                    pager: _pages,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const StatusEdge(),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _draft != null,
              onDismiss: () => setState(() => _draft = null),
              children: [
                if (shown != null) ...[
                  SheetTitle(cardioSheetTitle(shown)),
                  Flexible(
                    child: SingleChildScrollView(
                      child: CardioStopSheet(
                        draft: shown,
                        state: widget.state,
                        update: _update,
                        onPickStart: _pickStart,
                        onPickEnd: _pickEnd,
                        onActivity: () => setState(() {
                          _draft = null;
                          _changing = true;
                        }),
                        onSave: _saveCardio,
                        onDelete: () {
                          setState(() => _draft = null);
                          askDelete(
                            CardioDeletion(shown.run.id),
                            undoable: false,
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _day != null,
              onDismiss: () => setState(() => _day = null),
              children: [
                if (_lastDay case final d?)
                  StretchDay(state: widget.state, day: d, today: today),
              ],
            ),
          ),
          if (_changing)
            Positioned.fill(
              child: ActivitiesScreen(
                state: widget.state,
                title: 'Activity',
                onBack: () => setState(() {
                  _changing = false;
                  _draft = _lastDraft;
                }),
                onPick: (a) => setState(() {
                  _changing = false;
                  if (_lastDraft case final d?) _update(d.withActivity(a));
                }),
              ),
            ),
          ...deleteLayers(context),
        ],
      ),
    );
  }
}

/// A day's stretches under its date: each routine, when it started and how
/// long it ran.
class StretchDay extends StatelessWidget {
  const StretchDay({
    super.key,
    required this.state,
    required this.day,
    required this.today,
  });

  final AppState state;
  final Day day;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final done = sortedWith([
      for (final s in state.stretches.values)
        if (Stamp.tryParse(s.at) case final at? when at.toLocalDate() == day)
          (s, at),
    ], (a, b) => a.$2.compareTo(b.$2));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        SheetTitle(Fmt.day(day, today)),
        Group(
          children: [
            for (final (i, (s, at)) in done.indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Expanded(
                    child: BesideOrUnder(
                      lead: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(
                            StretchRoutines.of(s.routine, state, day).name,
                            TextStyles.body,
                          ),
                          Txt(Fmt.time(at), TextStyles.footnote, color: p.fg2),
                        ],
                      ),
                      trail: Txt(
                        Fmt.minutes(s.durationSec),
                        TextStyles.tabularOf(TextStyles.body),
                        color: p.fg2,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Keeps a page and its scroll while the pager shows another.
class _Kept extends StatefulWidget {
  const _Kept({required this.child});

  final Widget child;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Every finished workout, cardio session and quick log, newest first, under
/// the average workout and the last 16 workouts' bars; a row swipes away. A
/// search matches a workout's title or any exercise in it, and a cardio
/// session's name or activity.
class AllHistory extends StatelessWidget {
  const AllHistory({
    super.key,
    required this.state,
    required this.query,
    required this.onQuery,
    required this.onOpen,
    required this.onCardio,
    required this.deleting,
    required this.onDelete,
    required this.today,
    this.controller,
    this.top = 0,
  });

  final AppState state;
  final Day today;
  final String query;
  final ValueChanged<String> onQuery;
  final ValueChanged<String> onOpen;
  final ValueChanged<Cardio> onCardio;
  final Deletion? deleting;
  final ValueChanged<Deletion> onDelete;
  final ScrollController? controller;
  final double top;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final daily = state.averageBodyWeight();
    final all = sortedWith(<Object>[
      ...state.sessions,
      ...state.oneOffs.values,
      ...state.cardio.values,
    ], (a, b) => _at(b).compareTo(_at(a)));
    final rows = query.trim().isEmpty
        ? all
        : [
            for (final s in all)
              if (switch (s) {
                Cardio c => matches(query, c.name, c.activity),
                SessionRecord w =>
                  matches(query, w.title, '') ||
                      w.sets.any(
                        (x) =>
                            matches(query, state.name(x.exercise), x.exercise),
                      ),
                _ => false,
              })
                s,
          ];
    final head = <Widget>[];
    if (all.isEmpty) {
      head.addAll(const [
        SizedBox(height: Space.xxl),
        EmptyState('No workouts yet'),
      ]);
    } else {
      final workouts = state.workouts;
      if (workouts.isNotEmpty) {
        final recent = workouts
            .skip(workouts.length - 16 < 0 ? 0 : workouts.length - 16)
            .toList();
        final avg =
            recent.fold(0, (s, w) => s + w.durationSec) ~/ recent.length;
        head.addAll([
          const SizedBox(height: Space.xxl),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.sm,
            children: [
              Txt(Fmt.minutes(avg), TextStyles.title1),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Txt(
                  workouts.length > recent.length
                      ? 'average of the last ${recent.length} workouts'
                      : 'average workout',
                  TextStyles.subhead,
                  color: p.fg2,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          BarChart(
            dates: [for (final w in recent) w.startedAt.date],
            secs: [for (final w in recent) w.durationSec],
            today: today,
            averageSec: avg,
          ),
        ]);
      }
      head.addAll([
        const SizedBox(height: Space.xl),
        SearchField(query, onQuery, label: 'Search workouts'),
      ]);
      if (rows.isEmpty) {
        head.addAll([
          const SizedBox(height: Space.xl),
          Txt(
            'No workouts match “${query.trim()}”',
            TextStyles.headline,
            align: TextAlign.center,
          ),
        ]);
      } else {
        final records = rows.whereType<SessionRecord>();
        final quick = records.where((s) => s.quick).length;
        final lifts = records.length - quick;
        final runs = rows.length - records.length;
        head.add(
          GroupHeader(
            [
              if (lifts > 0) counted(lifts, 'workout'),
              if (quick > 0) counted(quick, 'quick log'),
              if (runs > 0) counted(runs, 'cardio session'),
            ].join(' · '),
          ),
        );
      }
    }
    final shownRows = all.isEmpty ? const <Object>[] : rows;
    return ListView.builder(
      controller: controller,
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        top,
        Space.lg,
        Space.x3 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: 1 + shownRows.length,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: head,
          );
        }
        final k = i - 1;
        final s = shownRows[k];
        final target = switch (s) {
          Cardio c => CardioDeletion(c.id) as Deletion,
          SessionRecord w => WorkoutDeletion(w.id),
          _ => throw StateError('row'),
        };
        return GroupSlice(
          k,
          shownRows.length,
          key: ValueKey(switch (s) {
            Cardio c => 'cardio/${c.id}',
            SessionRecord w => 'workout/${w.id}',
            _ => '',
          }),
          child: SwipeToDelete(
            label: 'Delete',
            confirming: _same(deleting, target),
            onDelete: () => onDelete(target),
            child: switch (s) {
              Cardio c => _CardioRow(
                c,
                daily,
                today,
                k == 0,
                () => onCardio(c),
              ),
              SessionRecord w => _WorkoutRow(
                state,
                w,
                today,
                k == 0,
                () => onOpen(w.id),
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        );
      },
    );
  }
}

Stamp _at(Object s) => switch (s) {
  Cardio c => c.startedAt,
  SessionRecord w => w.startedAt,
  _ => throw StateError('row'),
};

bool _same(Deletion? a, Deletion b) => switch ((a, b)) {
  (WorkoutDeletion x, WorkoutDeletion y) => x.id == y.id,
  (CardioDeletion x, CardioDeletion y) => x.id == y.id,
  (WeighInDeletion x, WeighInDeletion y) => x.id == y.id,
  (ExerciseDeletion x, ExerciseDeletion y) =>
    x.sessionId == y.sessionId && x.exercise == y.exercise && x.tier == y.tier,
  _ => false,
};

Widget _chevron(Palette p) => Padding(
  padding: const EdgeInsets.only(left: Space.xs),
  child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
);

class _CardioRow extends StatelessWidget {
  const _CardioRow(this.c, this.daily, this.today, this.first, this.onTap);

  final Cardio c;
  final DayValues daily;
  final Day today;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final unit = Activities.of(c.activity)?.unit ?? DistanceUnit.mi;
    final kcal = cardioKcalText([c], daily);
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(c.name, TextStyles.headline, maxLines: 2),
              Txt(
                [
                  Fmt.date(c.startedAt.date, today),
                  Fmt.time(c.startedAt),
                  if (c.distanceM case final m?) ...[
                    distanceText(m, unit),
                    cardioPace(c.activity, unit, m, c.durationSec),
                  ],
                ].join(' · '),
                TextStyles.footnote,
                color: p.fg2,
              ),
              if (kcal != null) Txt(kcal, TextStyles.footnote, color: p.fg2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: Space.sm),
          child: Txt(
            Fmt.minutes(c.durationSec),
            TextStyles.tabularOf(TextStyles.subhead),
            color: p.fg2,
          ),
        ),
        _chevron(p),
      ],
    );
  }
}

class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow(this.state, this.s, this.today, this.first, this.onTap);

  final AppState state;
  final SessionRecord s;
  final Day today;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(s.title, TextStyles.headline, maxLines: 2),
              Txt(
                '${Fmt.date(s.startedAt.date, today)} · ${setsLine(state, s)}',
                TextStyles.footnote,
                color: p.fg2,
              ),
            ],
          ),
        ),
        if (!state.oneOffs.containsKey(s.id))
          Padding(
            padding: const EdgeInsets.only(left: Space.sm),
            child: Txt(
              Fmt.minutes(s.durationSec),
              TextStyles.tabularOf(TextStyles.subhead),
              color: p.fg2,
            ),
          ),
        _chevron(p),
      ],
    );
  }
}

/// A workout that ran on this long after its last set was probably left
/// running.
const longAfterLastSec = 15 * 60;

/// The workout time sheet's value: when it started and how long it ran.
typedef SessionTime = ({Stamp startedAt, int durationSec});

/// Ends at the first [hour]:[minute] after the start, which stays put.
SessionTime sessionEndingAt(SessionTime t, int hour, int minute) => (
  startedAt: t.startedAt,
  durationSec: durationEndingAt(
    t.startedAt,
    hour,
    minute,
    Commands.sessionDurationSec.last,
  ),
);

/// Starts at the last [hour]:[minute] before the end, which stays put.
SessionTime sessionStartingAt(SessionTime t, int hour, int minute) {
  final end = t.startedAt.plusSeconds(t.durationSec);
  var start = Stamp(
    end.date,
    hour * 3600 + minute * 60 + end.second,
    end.offset,
  );
  if (!start.isBefore(end)) start = start.minusDays(1);
  final r = Commands.sessionDurationSec;
  return (
    startedAt: start,
    durationSec: Stamp.secondsBetween(start, end).clamp(r.first, r.last),
  );
}

/// "", " next day", or " +2 days": how many days after [a] the time [b]
/// falls.
String dayAfter(Stamp a, Stamp b) =>
    switch (b.date.epochDay - a.date.epochDay) {
      0 => '',
      1 => ' next day',
      final d => ' +$d days',
    };

/// The time range, with the day it ends on when that is a later day.
String span(Stamp a, Stamp b) {
  final d = dayAfter(a, b);
  return d.isEmpty ? Fmt.timeRange(a, b) : '${Fmt.time(a)} – ${Fmt.time(b)}$d';
}

/// One finished workout: its time, which the Duration row corrects, then
/// every logged set; an exercise's card swipes away. A top-sets workout
/// lists each exercise's top set on one row, which [onExercise] opens.
/// [onGone] leaves once the workout is gone.
class SessionScreen extends StatefulWidget {
  const SessionScreen({
    super.key,
    required this.state,
    required this.session,
    required this.apply,
    required this.pickTime,
    required this.onBack,
    required this.onExercise,
    required this.today,
  });

  final AppState state;
  final SessionRecord session;
  final Day today;
  final Apply apply;
  final PickTime pickTime;
  final VoidCallback onBack;
  final ValueChanged<String> onExercise;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen>
    with PendingUndo, Deletes<SessionScreen> {
  SessionTime? _time;
  SessionTime? _lastTime;

  @override
  AppState get deleteState => widget.state;

  @override
  Apply get deleteApply => widget.apply;

  @override
  void deleted(Deletion target) {
    final s = widget.session;
    if (target case ExerciseDeletion(:final exercise, :final tier)
        when s.sets.every((x) => x.exercise == exercise && x.tier == tier)) {
      widget.onBack();
    }
  }

  void _openTime(SessionTime? t) => setState(() {
    _time = t;
    if (t != null) _lastTime = t;
  });

  Future<void> _pick(bool start) async {
    final t = _time;
    if (t == null) return;
    final at = start ? t.startedAt : t.startedAt.plusSeconds(t.durationSec);
    final got = await widget.pickTime((hour: at.hour, minute: at.minute));
    if (got == null || _time == null || !mounted) return;
    _openTime(
      start
          ? sessionStartingAt(_time!, got.hour, got.minute)
          : sessionEndingAt(_time!, got.hour, got.minute),
    );
  }

  void _saveTime() {
    final t = _time;
    if (t == null) return;
    widget.apply(
      Commands.editSession(
        widget.state,
        widget.session.id,
        t.durationSec,
        t.startedAt,
      ),
    );
    _openTime(null);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final s = widget.session;
    final state = widget.state;
    final shown = _time ?? _lastTime;
    final r = Commands.sessionDurationSec;
    return Stack(
      children: [
        Positioned.fill(
          child: PageFrame(
            children: [
              NavRow(onBack: widget.onBack),
              PageTitle(s.title, header: true),
              const SizedBox(height: Space.xs),
              Txt(
                Fmt.date(s.startedAt.date, widget.today),
                TextStyles.subhead,
                color: p.fg2,
              ),
              const SizedBox(height: Space.lg),
              if (!state.oneOffs.containsKey(s.id))
                Group(
                  children: [
                    GroupRow(
                      first: true,
                      onTap: () => _openTime((
                        startedAt: s.startedAt,
                        durationSec: s.durationSec,
                      )),
                      children: [
                        Expanded(
                          child: BesideOrUnder(
                            lead: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Txt('Duration', TextStyles.body),
                                Txt(
                                  span(
                                    s.startedAt,
                                    s.startedAt.plusSeconds(s.durationSec),
                                  ),
                                  TextStyles.tabularOf(TextStyles.footnote),
                                  color: p.fg2,
                                ),
                              ],
                            ),
                            trail: Txt(
                              Fmt.minutes(s.durationSec),
                              TextStyles.tabularOf(TextStyles.body),
                              color: p.fg2,
                            ),
                          ),
                        ),
                        _chevron(p),
                      ],
                    ),
                    if (!s.top && !s.quick)
                      if (s.afterLastSet case final after?)
                        GroupRow(
                          first: false,
                          children: [
                            Expanded(
                              child: BesideOrUnder(
                                lead: Txt(
                                  'After the last set',
                                  TextStyles.body,
                                ),
                                trail: Txt(
                                  Fmt.minutes(after),
                                  TextStyles.tabularOf(TextStyles.body),
                                  color: after >= longAfterLastSec
                                      ? p.red
                                      : p.fg2,
                                ),
                              ),
                            ),
                          ],
                        ),
                  ],
                ),
              if (s.top) ...[
                const SizedBox(height: Space.xxl),
                Group(
                  children: [
                    for (final (i, set) in s.sets.indexed)
                      SwipeToDelete(
                        key: ValueKey('${set.exercise}/${set.tier}'),
                        label: 'Delete ${state.name(set.exercise)}',
                        confirming: _same(
                          deleting,
                          ExerciseDeletion(s.id, set.exercise, set.tier),
                        ),
                        onDelete: () => askDelete(
                          ExerciseDeletion(s.id, set.exercise, set.tier),
                        ),
                        child: GroupRow(
                          first: i == 0,
                          onTap: () => widget.onExercise(set.exercise),
                          children: [
                            Expanded(
                              child: BesideOrUnder(
                                lead: Txt(
                                  state.name(set.exercise),
                                  TextStyles.body,
                                ),
                                trail: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (set.weight != 0)
                                      Txt(
                                        '${lb(set.weight)} × ',
                                        TextStyles.tabularOf(TextStyles.body),
                                        color: p.fg2,
                                      ),
                                    Txt(
                                      repsDrawn(set.reps),
                                      TextStyles.tabularOf(TextStyles.body),
                                      color: set.short ? p.red : p.fg,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            _chevron(p),
                          ],
                        ),
                      ),
                  ],
                ),
              ] else
                for (final MapEntry(key: (ex, tier), value: sets)
                    in _byExercise(s.sets).entries) ...[
                  GroupHeader(
                    s.quick
                        ? state.name(ex)
                        : '${state.name(ex)} · '
                              '${Tier.of(tier)?.label ?? tier} '
                              '${sets.first.stage.replaceAll('x', '×')}',
                  ),
                  SetList(
                    key: ValueKey('$ex/$tier'),
                    sets: sortedWith(
                      sets,
                      (a, b) => a.setIndex.compareTo(b.setIndex),
                    ),
                    gap: s.quick
                        ? (_) => null
                        : (x) => s.setGaps[(x.exercise, x.tier, x.setIndex)],
                    wrap: (rows) => SwipeToDelete(
                      label: 'Delete ${state.name(ex)}',
                      radius: Radii.lg,
                      confirming: _same(
                        deleting,
                        ExerciseDeletion(s.id, ex, tier),
                      ),
                      onDelete: () =>
                          askDelete(ExerciseDeletion(s.id, ex, tier)),
                      child: rows,
                    ),
                  ),
                ],
            ],
          ),
        ),
        Positioned.fill(
          child: Sheet(
            visible: _time != null,
            onDismiss: () => _openTime(null),
            children: [
              if (shown != null) ...[
                SheetTitle('Duration', body: Fmt.minutes(shown.durationSec)),
                _TimeRow(
                  'Start',
                  Fmt.time(shown.startedAt),
                  'Change start time',
                  () => _pick(true),
                ),
                _TimeRow(
                  'End',
                  Fmt.time(shown.startedAt.plusSeconds(shown.durationSec)),
                  'Change end time',
                  () => _pick(false),
                  after: dayAfter(
                    shown.startedAt,
                    shown.startedAt.plusSeconds(shown.durationSec),
                  ),
                ),
                PillButton(
                  'Save duration',
                  _saveTime,
                  primary: true,
                  enabled:
                      shown.durationSec >= r.first &&
                      shown.durationSec <= r.last,
                ),
              ],
            ],
          ),
        ),
        ...deleteLayers(context),
      ],
    );
  }
}

Map<(String, String), List<SetLogged>> _byExercise(List<SetLogged> sets) {
  final out = <(String, String), List<SetLogged>>{};
  for (final x in sets) {
    (out[(x.exercise, x.tier)] ??= []).add(x);
  }
  return out;
}

class _TimeRow extends StatelessWidget {
  const _TimeRow(
    this.what,
    this.time,
    this.label,
    this.onTap, {
    this.after = '',
  });

  final String what;
  final String time;
  final String label;
  final VoidCallback onTap;
  final String after;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
      child: Row(
        children: [
          Expanded(child: Txt(what, TextStyles.body)),
          Pressable(
            onTap: onTap,
            label: label,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
              child: Center(
                widthFactor: 1,
                child: Txt(
                  time,
                  TextStyles.tabularOf(TextStyles.headline),
                  color: p.accent,
                ),
              ),
            ),
          ),
          if (after.isNotEmpty) Txt(after, TextStyles.body, color: p.fg2),
        ],
      ),
    );
  }
}

/// Logged sets as rows: "Set 1", its rest before it as "4:48 rest", then
/// weight × reps, short sets in red. Sets that all match fold into one
/// "4 × 3 at 270 lb" row that a tap opens. [wrap] holds the rows' group (a
/// swipe to delete).
class SetList extends StatefulWidget {
  const SetList({super.key, required this.sets, this.gap, this.wrap});

  final List<SetLogged> sets;
  final int? Function(SetLogged)? gap;
  final Widget Function(Widget rows)? wrap;

  @override
  State<SetList> createState() => _SetListState();
}

class _SetListState extends State<SetList> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final sets = widget.sets;
    final s0 = sets.first;
    final same =
        sets.length > 1 &&
        sets.every(
          (x) =>
              x.weight == s0.weight &&
              x.count == s0.count &&
              x.left == s0.left &&
              x.right == s0.right &&
              !x.short &&
              x.rpe == null &&
              x.tier == s0.tier,
        );
    final tab = TextStyles.tabularOf(TextStyles.body);
    final group = Group(
      children: [
        if (same)
          GroupRow(
            first: true,
            onTap: () => setState(() => _open = !_open),
            children: [
              Expanded(
                child: Txt(
                  '${sets.length} × ${repsDrawn(s0.reps)}'
                  '${sets.any((x) => x.amrap) ? '+' : ''}${atLoad(s0.weight)}',
                  tab,
                  maxLines: 2,
                ),
              ),
              AnimatedRotation(
                turns: _open ? 0.25 : 0,
                duration: Motion.of(context, Motion.chevron),
                curve: Motion.easeOutQuart,
                child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
              ),
            ],
          ),
        Disclosed(
          open: !same || _open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, x) in sets.indexed)
                GroupRow(
                  first: i == 0 && !same,
                  children: [
                    Expanded(
                      child: BesideOrUnder(
                        lead: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 72),
                              child: Txt('Set ${x.setIndex}', TextStyles.body),
                            ),
                            if (widget.gap?.call(x) case final g?)
                              Txt(
                                '${Fmt.clock(g)} rest',
                                TextStyles.tabularOf(TextStyles.subhead),
                                color: p.fg2,
                              ),
                          ],
                        ),
                        trail: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (x.weight != 0)
                              Txt('${lb(x.weight)} × ', tab, color: p.fg2),
                            Txt(
                              repsDrawn(x.reps) + (x.amrap ? '+' : ''),
                              tab,
                              color: x.short ? p.red : p.fg,
                            ),
                            if (x.rpe case final rpe?)
                              Txt('  RPE ${Fmt.rpe(rpe)}', tab, color: p.fg2),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
    return widget.wrap?.call(group) ?? group;
  }
}
