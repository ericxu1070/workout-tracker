import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/activities.dart';
import '../history/deletes.dart';
import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/cardio_kcal.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/picks.dart';
import '../log/time.dart';
import '../log/week.dart';
import '../platform/alarms.dart';
import '../ui/pick_time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import 'cardio_math.dart';
import 'week_bars.dart';

/// The system time picker: the time chosen from [initial], or null.
enum _Picking { start, log, change }

/// The Workout tab's Cardio part with its activity picker and its sheets;
/// while a session runs, the big clock in its place (show it over the whole
/// Workout tab then, as the Kotlin app does).
class CardioScreen extends StatefulWidget {
  const CardioScreen({
    super.key,
    required this.state,
    required this.now,
    required this.apply,
    required this.alarms,
    required this.pickTime,
    this.goalMin = 150,
    this.lifting = false,
    this.onLifting,
    this.onSettings,
    this.onStarted,
    this.stop,
    this.draft,
    this.onDraft,
    this.onBack,
    this.onLeaveUndo,
  });

  final AppState state;
  final Stamp Function() now;
  final Apply apply;
  final Alarms alarms;
  final PickTime pickTime;
  final int goalMin;

  /// A lifting workout is open: Start cardio reads Back to workout.
  final bool lifting;
  final VoidCallback? onLifting;
  final VoidCallback? onSettings;

  /// A session started, so the app can show the Workout tab.
  final VoidCallback? onStarted;

  /// True asks the page on top for the stop sheet, its time frozen now,
  /// while a session runs; the page sets it back to false. A page under others
  /// closes, for a new one on top to take over its [draft].
  final ValueNotifier<bool>? stop;

  /// The sheet's draft that the page opens with, and each change to it.
  final CardioDraft? draft;
  final ValueChanged<CardioDraft?>? onDraft;

  /// Back to the page it was pushed over.
  final VoidCallback? onBack;

  /// Takes over an undo still offered as the page closes.
  final ValueChanged<(String, List<Event> Function(AppState))>? onLeaveUndo;

  @override
  State<CardioScreen> createState() => _CardioScreenState();
}

class _CardioScreenState extends State<CardioScreen>
    with PendingUndo, Deletes<CardioScreen> {
  _Picking? _picking;
  CardioDraft? _draft;
  CardioDraft? _lastDraft;
  CardioRun? _discard;
  (String, List<Event> Function(AppState))? _undo;

  @override
  AppState get deleteState => widget.state;

  @override
  Apply get deleteApply => widget.apply;

  @override
  void showUndo(
    (String, List<Event> Function(AppState)) undo, {
    VoidCallback? again,
  }) {
    _undo = undo;
    super.showUndo(undo, again: again);
  }

  @override
  void initState() {
    super.initState();
    _draft = _lastDraft = widget.draft;
    widget.stop?.addListener(_stopNow);
    _startStop();
  }

  @override
  void dispose() {
    widget.stop?.removeListener(_stopNow);
    super.dispose();
  }

  void _stopNow() {
    if (!widget.stop!.value) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent ?? true) return _startStop();
    if (route!.isActive) route.navigator!.removeRoute(route);
  }

  /// Opens the stop sheet when asked; one being filled in stays as it is.
  void _startStop() {
    final stop = widget.stop;
    if (stop == null || !stop.value) return;
    stop.value = false;
    final run = widget.state.cardioActive;
    if (run == null || _draft != null) return;
    _discard = null;
    _open(cardioStop(run, widget.now()));
  }

  void _open(CardioDraft d) {
    setState(() => _draft = _lastDraft = d);
    widget.onDraft?.call(d);
  }

  void _close() {
    setState(() => _draft = null);
    widget.onDraft?.call(null);
  }

  void _start(Activity a) {
    unawaited(widget.alarms.requestNotifications());
    widget.apply(Commands.startCardio(widget.state, a, widget.now()));
    widget.onStarted?.call();
  }

  void _picked(Activity? a) {
    final mode = _picking;
    setState(() => _picking = null);
    switch (mode) {
      case _Picking.log when a != null:
        _open(cardioPast(a, widget.now(), usualSec(widget.state, a.id)));
      case _Picking.change:
        if (_lastDraft case final d?) _open(a == null ? d : d.withActivity(a));
      case _Picking.start when a != null:
        _start(a);
      default:
    }
  }

  void _save() {
    final d = _draft;
    if (d == null) return;
    final s = widget.state;
    widget.apply(
      d.now == null
          ? Commands.stopCardio(
              s,
              widget.now(),
              d.durationSec,
              d.distanceM,
              d.rpeValue,
              d.notes,
            )
          : Commands.logCardio(
              s,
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
    _close();
  }

  void _confirmDiscard() {
    final run = _discard;
    if (run == null) return;
    widget.apply(Commands.clearCardio(widget.state, run.id));
    setState(() => _discard = null);
  }

  Future<void> _pickStart() async {
    final d = _draft;
    if (d == null) return;
    final t = await widget.pickTime((
      hour: d.run.startedAt.hour,
      minute: d.run.startedAt.minute,
    ));
    if (t == null || _draft == null || !mounted) return;
    _open(startingAt(_draft!, t.hour, t.minute));
  }

  Future<void> _pickEnd() async {
    final d = _draft;
    if (d == null) return;
    final end = d.run.startedAt.plusSeconds(d.durationSec);
    final t = await widget.pickTime((hour: end.hour, minute: end.minute));
    if (t == null || _draft == null || !mounted) return;
    final c = _draft!;
    _open(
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

  @override
  Widget build(BuildContext context) {
    final run = widget.state.cardioActive;
    final shown = _draft ?? _lastDraft;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && undoOffered) widget.onLeaveUndo?.call(_undo!);
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: run != null
                ? CardioRunScreen(
                    run: run,
                    now: () => cardioClock(run, _draft, widget.now()),
                    onSettings: widget.onSettings,
                    onBack: widget.onBack,
                    onDiscard: () => setState(() => _discard = run),
                    undo: undoBar(),
                    onStop: () => _open(cardioStop(run, widget.now())),
                  )
                : CardioPage(
                    state: widget.state,
                    today: widget.now().date,
                    goalMin: widget.goalMin,
                    lifting: widget.lifting,
                    onStart: () => setState(() => _picking = _Picking.start),
                    onLifting: widget.onLifting ?? () {},
                    onQuick: _start,
                    onLogPast: () => setState(() => _picking = _Picking.log),
                    onEdit: (c) => _open(cardioEdit(c, widget.now())),
                    undo: undoBar(),
                    onBack: widget.onBack,
                  ),
          ),
          if (_picking case final mode?)
            Positioned.fill(
              child: BlockSemantics(
                child: PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, _) {
                    if (!didPop) _picked(null);
                  },
                  child: ActivitiesScreen(
                    state: widget.state,
                    title: switch (mode) {
                      _Picking.log => 'Log past session',
                      _Picking.change => 'Activity',
                      _Picking.start => 'Start cardio',
                    },
                    onBack: () => _picked(null),
                    onPick: _picked,
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: Sheet(
              visible: _draft != null,
              onDismiss: _close,
              children: [
                if (shown != null) ...[
                  SheetTitle(cardioSheetTitle(shown)),
                  Flexible(
                    child: SingleChildScrollView(
                      child: CardioStopSheet(
                        draft: shown,
                        state: widget.state,
                        update: _open,
                        onPickStart: _pickStart,
                        onPickEnd: _pickEnd,
                        onActivity: () => setState(() {
                          _draft = null;
                          _picking = _Picking.change;
                        }),
                        onSave: _save,
                        onDelete: () {
                          _close();
                          askDelete(
                            CardioDeletion(shown.run.id),
                            afterCircle: true,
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
              visible: _discard != null,
              onDismiss: () => setState(() => _discard = null),
              children: [
                const SheetTitle('Discard this session?'),
                CancelOr(
                  'Discard session',
                  () => setState(() => _discard = null),
                  _confirmDiscard,
                  destructive: true,
                  afterCircle: true,
                ),
              ],
            ),
          ),
          ...deleteLayers(context, undo: false),
        ],
      ),
    );
  }
}

/// The Cardio part: this week's minutes against the goal, its calories, four
/// weeks of bars, quick starts, the week's sessions and Log past session.
class CardioPage extends StatelessWidget {
  const CardioPage({
    super.key,
    required this.state,
    required this.today,
    required this.goalMin,
    required this.onStart,
    required this.onQuick,
    required this.onLogPast,
    required this.onEdit,
    this.lifting = false,
    this.onLifting,
    this.onBack,
    this.undo,
  });

  final AppState state;
  final Day today;
  final int goalMin;
  final VoidCallback onStart;
  final ValueChanged<Activity> onQuick;
  final VoidCallback onLogPast;
  final ValueChanged<Cardio> onEdit;
  final bool lifting;
  final VoidCallback? onLifting;
  final VoidCallback? onBack;

  /// The undo bar, laid above the bottom button so it never covers it.
  final Widget? undo;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final monday = mondayOf(today);
    final summary = state.week(monday);
    final total = summary.cardioSec;
    final daily = state.averageBodyWeight();
    final sessions = cardioWeek(state, monday);
    final kcal = cardioKcalText(sessions, daily);
    final weeks = [for (var w = 3; w >= 0; w--) monday.minusDays(7 * w)];
    final mins = [
      for (final w in weeks)
        (w == monday ? total : state.week(w).cardioSec) / 60,
    ];
    final recent = lifting ? const <Activity>[] : usedActivities(state, 3);
    final tabular = TextStyles.tabularOf(TextStyles.subhead);
    return PageFrame(
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?undo,
          BottomBar(
            children: [
              PillButton(
                lifting ? 'Back to workout' : 'Start cardio',
                lifting ? (onLifting ?? () {}) : onStart,
                primary: true,
              ),
            ],
          ),
        ],
      ),
      children: [
        if (onBack case final back?)
          NavRow(onBack: back)
        else
          const SizedBox(height: Sizes.row),
        PageTitle('Cardio', header: true),
        const SizedBox(height: Space.lg),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: Space.sm,
          children: [
            Txt(Fmt.minutes(total), TextStyles.title1),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Txt(
                'of ${Fmt.minutes(goalMin * 60)}',
                TextStyles.subhead,
                color: p.fg2,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        ClipPath(
          clipper: const ShapeBorderClipper(shape: StadiumBorder()),
          child: SizedBox(
            height: 8,
            child: ColoredBox(
              color: p.fill,
              child: FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: (total / 60 / goalMin).clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: p.accent,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (kcal != null) ...[
          const SizedBox(height: Space.sm),
          Txt(kcal, TextStyles.footnote, color: p.fg2),
        ],
        if (mins.any((m) => m > 0)) ...[
          const SizedBox(height: Space.xl),
          WeekBars(
            [
              for (final w in weeks)
                w == monday ? 'This week' : Fmt.shortDate(w, today),
            ],
            mins,
            goalMin,
          ),
        ] else if (state.cardio.isEmpty) ...[
          const SizedBox(height: Space.lg),
          Txt('No sessions yet', TextStyles.subhead, color: p.fg2),
        ],
        if (recent.isNotEmpty) ...[
          const GroupHeader('Quick start'),
          Group(
            children: [
              for (final (i, a) in recent.indexed)
                GroupRow(
                  first: i == 0,
                  onTap: () => onQuick(a),
                  glyph: activityGlyph(a.id),
                  children: [Expanded(child: activityName(state, a))],
                ),
            ],
          ),
        ],
        if (summary.byActivity.isEmpty) ...[
          const SizedBox(height: Space.xl),
          Group(children: [AddRow('Log past session', onLogPast, first: true)]),
        ] else ...[
          const GroupHeader('Sessions'),
          Group(
            children: [
              for (final (i, c) in sessions.indexed)
                GroupRow(
                  first: i == 0,
                  onTap: () => onEdit(c),
                  children: [
                    Expanded(child: _SessionText(c, daily, today)),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: Space.sm,
                      ),
                      child: Txt(
                        Fmt.minutes(c.durationSec),
                        tabular,
                        color: p.fg2,
                      ),
                    ),
                  ],
                ),
              AddRow('Log past session', onLogPast, first: false),
            ],
          ),
        ],
      ],
    );
  }
}

/// Activity [id]'s picture: a runner, a bike, a swimmer, an oar, or else
/// the pulse.
Glyph activityGlyph(String id) => switch (id) {
  'running' || 'treadmill' || 'walking' || 'hiking' => Glyph.run,
  'cycling' || 'stationary_bike' => Glyph.bike,
  'swimming' || 'open_water_swim' => Glyph.swim,
  'rowing_machine' || 'rowing' || 'paddling' => Glyph.row,
  _ => Glyph.cardio,
};

class _SessionText extends StatelessWidget {
  const _SessionText(this.c, this.daily, this.today);

  final Cardio c;
  final DayValues daily;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final unit = Activities.of(c.activity)?.unit ?? DistanceUnit.mi;
    final kcal = cardioKcalText([c], daily);
    final meta = [
      '${Fmt.date(c.startedAt.date, today)}, ${Fmt.time(c.startedAt)}',
      if (c.distanceM case final m?) ...[
        distanceText(m, unit),
        cardioPace(c.activity, unit, m, c.durationSec),
      ],
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt(c.name, TextStyles.body),
        Txt(meta, TextStyles.footnote, color: p.fg2),
        if (kcal != null) Txt(kcal, TextStyles.footnote, color: p.fg2),
      ],
    );
  }
}

/// The Workout tab while a session runs: its name, a big clock counting up
/// from the logged start, and Discard cardio and Stop cardio.
class CardioRunScreen extends StatefulWidget {
  const CardioRunScreen({
    super.key,
    required this.run,
    required this.now,
    required this.onDiscard,
    required this.onStop,
    this.onSettings,
    this.onBack,
    this.undo,
  });

  final CardioRun run;
  final Stamp Function() now;
  final VoidCallback onDiscard;
  final VoidCallback onStop;
  final VoidCallback? onSettings;
  final VoidCallback? onBack;

  /// The undo bar, laid above the bottom buttons as on [CardioPage].
  final Widget? undo;

  @override
  State<CardioRunScreen> createState() => _CardioRunScreenState();
}

class _CardioRunScreenState extends State<CardioRunScreen> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final sec = Stamp.secondsBetween(widget.run.startedAt, widget.now());
    final size = sec >= 36000 ? 72.0 : 96.0;
    return PageFrame(
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?widget.undo,
          BottomBar(
            children: [
              PillWithRound(
                PillButton('Stop cardio', widget.onStop, primary: true),
                glyph: Glyph.trash,
                label: 'Discard cardio',
                onTap: widget.onDiscard,
                danger: true,
                onSurface: false,
              ),
            ],
          ),
        ],
      ),
      children: [
        NavRow(
          onBack: widget.onBack,
          trailing: IconButton(
            Glyph.settings,
            'Settings',
            widget.onSettings ?? () {},
            tint: p.fg2,
          ),
        ),
        PageTitle('Cardio', header: true),
        const SizedBox(height: Space.x4),
        Txt(widget.run.name, TextStyles.title2, align: TextAlign.center),
        const SizedBox(height: Space.sm),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Txt(
            Fmt.clock(sec),
            TextStyles.display.copyWith(fontSize: size, height: 1.12),
            maxLines: 1,
            fixed: true,
          ),
        ),
        Txt(
          'Started ${Fmt.time(widget.run.startedAt)}',
          TextStyles.subhead,
          color: p.fg2,
          align: TextAlign.center,
        ),
      ],
    );
  }
}

/// The activities Start cardio offers after the recent ones, before A to Z.
const commonActivities = ['running', 'walking', 'cycling'];

/// Picks an activity: recents, the common ones and all, or search results
/// with a row to add what was typed.
class ActivitiesScreen extends StatefulWidget {
  const ActivitiesScreen({
    super.key,
    required this.state,
    required this.onBack,
    required this.onPick,
    this.title = 'Start cardio',
  });

  final AppState state;
  final VoidCallback onBack;
  final ValueChanged<Activity> onPick;
  final String title;

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  var _q = '';

  Widget _list(List<Activity> items, [Activity? add, bool usual = false]) =>
      Group(
        children: [
          for (final (i, a) in items.indexed)
            GroupRow(
              first: i == 0,
              onTap: () => widget.onPick(a),
              children: [
                Expanded(
                  child: usual
                      ? activityName(widget.state, a)
                      : Txt(a.name, TextStyles.body),
                ),
              ],
            ),
          if (add != null)
            AddRow(
              'Add “${add.name}”',
              () => widget.onPick(add),
              first: items.isEmpty,
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final t = _q.trim();
    final s = widget.state;
    final custom = <String, Activity>{
      for (final c in s.cardio.values)
        if (Activities.of(c.activity) == null)
          c.activity: Activity(c.activity, c.name),
    };
    final found = [
      ...Activities.search(t),
      for (final a in custom.values)
        if (a.name.toLowerCase().contains(t.toLowerCase())) a,
    ];
    final typed = Activities.typed(t);
    final add =
        typed != null &&
            found.every((a) => a.name.toLowerCase() != typed.name.toLowerCase())
        ? typed
        : null;
    final recent = usedActivities(s, 5);
    final common = [
      for (final id in commonActivities)
        if (recent.every((r) => r.id != id)) ?Activities.of(id),
    ];
    return PageFrame(
      children: [
        NavRow(onBack: widget.onBack),
        PageTitle(widget.title),
        const SizedBox(height: Space.lg),
        SearchField(
          _q,
          (v) => setState(
            () => _q = v.length > Activities.nameMax
                ? v.substring(0, Activities.nameMax)
                : v,
          ),
          label: 'Search',
        ),
        if (t.isEmpty) ...[
          if (recent.isNotEmpty) ...[
            const GroupHeader('Recent'),
            _list(recent, null, true),
          ],
          if (common.isNotEmpty) ...[
            const GroupHeader('Common'),
            _list(common),
          ],
          const GroupHeader('All'),
          _list(Activities.search('')),
        ] else ...[
          const SizedBox(height: Space.lg),
          _list(found, add),
        ],
      ],
    );
  }
}

final _distanceMi = RegExp(r'^\d{0,3}(\.\d{0,2})?$');
final _distanceWhole = RegExp(r'^\d{0,6}$');

/// The stop sheet below its title: duration, start – end, distance, RPE,
/// notes and Save. Logging or editing a finished session adds the activity
/// and day above and makes the start time tappable; an edit puts Delete
/// beside Save.
class CardioStopSheet extends StatelessWidget {
  const CardioStopSheet({
    super.key,
    required this.draft,
    required this.state,
    required this.update,
    required this.onPickStart,
    required this.onPickEnd,
    required this.onActivity,
    required this.onSave,
    required this.onDelete,
  });

  final CardioDraft draft;
  final AppState state;
  final ValueChanged<CardioDraft> update;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;
  final VoidCallback onActivity;
  final VoidCallback onSave;
  final VoidCallback onDelete;

  Widget _accent(
    BuildContext context,
    String text,
    String label,
    VoidCallback onTap, {
    TextStyle? style,
  }) => Pressable(
    onTap: onTap,
    label: label,
    hit: 0,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
      child: Center(
        widthFactor: 1,
        child: Txt(
          text,
          style ?? TextStyles.tabularOf(TextStyles.subhead),
          color: RepsilonTheme.of(context).accent,
          maxLines: 1,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final s = draft;
    final now = s.now;
    final start = s.run.startedAt;
    final end = start.plusSeconds(s.durationSec);
    final startText = Fmt.timeRange(start, end).split(' – ').first;
    final sub = TextStyles.tabularOf(TextStyles.subhead);
    final unit = s.unit;
    final ok = s.canSave;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        if (now != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
                child: LayoutBuilder(
                  builder: (context, box) => BesideOrUnder(
                    lead: Txt('Activity', TextStyles.body),
                    trail: _accent(
                      context,
                      s.run.name,
                      'Change activity',
                      onActivity,
                      style: fitLabels(
                        context,
                        [s.run.name],
                        TextStyles.headline,
                        box.maxWidth,
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  MiniStep(
                    Glyph.chevronLeft,
                    'Day before',
                    () => update(shiftDay(s, -1)),
                  ),
                  Expanded(
                    child: Txt(
                      Fmt.day(start.date, now.date),
                      TextStyles.tabularOf(TextStyles.body),
                      align: TextAlign.center,
                    ),
                  ),
                  MiniStep(
                    Glyph.chevronRight,
                    'Day after',
                    () => update(shiftDay(s, 1)),
                    enabled: !start.minusDays(-1).isAfter(now),
                  ),
                ],
              ),
            ],
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stepper(
              s.durationSec < 60
                  ? '${s.durationSec}'
                  : Fmt.clock(s.durationSec),
              () => update(
                s.copyWith(
                  durationSec: math.max(
                    s.durationSec - 60,
                    math.min(60, s.maxSec),
                  ),
                ),
              ),
              () => update(
                s.copyWith(durationSec: math.min(s.durationSec + 60, s.maxSec)),
              ),
              unit: switch (s.durationSec) {
                < 60 => 'sec',
                < 3600 => 'min',
                _ => 'hr',
              },
              repeat: true,
              label: 'duration',
              canMinus: s.durationSec > math.min(60, s.maxSec),
              canPlus: s.durationSec < s.maxSec,
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (now == null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: Sizes.tapTarget,
                    ),
                    child: Center(
                      widthFactor: 1,
                      child: Txt(startText, sub, color: p.fg2),
                    ),
                  )
                else
                  _accent(context, startText, 'Change start time', onPickStart),
                Txt(' – ', sub, color: p.fg2),
                _accent(context, Fmt.time(end), 'Change end time', onPickEnd),
              ],
            ),
          ],
        ),
        if (unit != null) _distance(context, unit),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
              child: Row(
                children: [
                  Expanded(child: Txt('RPE', TextStyles.body)),
                  if (s.rpeValue case final r?)
                    Txt(
                      Fmt.rpe(r),
                      TextStyles.tabularOf(TextStyles.headline),
                      color: p.accent,
                    ),
                ],
              ),
            ),
            StepSlider(
              s.rpe,
              19,
              (v) => update(s.copyWith(rpe: v)),
              description: 'RPE',
              say: (v) => switch (s.copyWith(rpe: v).rpeValue) {
                final r? => Fmt.rpe(r),
                null => 'Not set',
              },
            ),
            Row(
              children: [
                Expanded(
                  child: Txt('Not set', TextStyles.caption, color: p.fg2),
                ),
                Txt('10', TextStyles.caption, color: p.fg2),
              ],
            ),
          ],
        ),
        NameField(
          s.notes,
          (v) => update(s.copyWith(notes: v)),
          placeholder: 'Notes (optional)',
          max: Commands.cardioNotesMax,
        ),
        if (now == null || s.run.id.isEmpty)
          PillButton(
            'Save cardio',
            onSave,
            primary: true,
            enabled: ok,
            writes: true,
          )
        else
          PillWithRound(
            PillButton(
              'Save cardio',
              onSave,
              primary: true,
              enabled: ok,
              writes: true,
            ),
            glyph: Glyph.trash,
            label: 'Delete cardio',
            onTap: onDelete,
            danger: true,
          ),
      ],
    );
  }

  Widget _distance(BuildContext context, DistanceUnit unit) {
    final p = RepsilonTheme.of(context);
    final s = draft;
    // Landing a turn calls onChanged and onCommit before a rebuild.
    var typed = s;
    final step = distanceStep(unit);
    final longest = [
      for (final c in state.cardio.values)
        if (c.activity == s.run.activity && c.distanceM != null) c.distanceM!,
    ].fold<int?>(null, (m, d) => m == null || d > m ? d : m);
    final max = distanceMax(
      unit,
      longest,
      s.reach > (s.distanceText != null ? s.distance : 0)
          ? s.reach
          : (s.distanceText != null ? s.distance : 0),
    );
    final pattern = unit == DistanceUnit.mi ? _distanceMi : _distanceWhole;
    final maxText = distanceValue(max, unit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
          child: Row(
            children: [
              Expanded(
                child: BesideOrUnder(
                  lead: Txt('Distance', TextStyles.body),
                  trail: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      NumberField(
                        s.distanceText ??
                            (s.distance > 0
                                ? distanceValue(
                                    s.distance,
                                    unit,
                                  ).replaceAll(',', '')
                                : ''),
                        (v) {
                          if (pattern.hasMatch(v)) {
                            update(
                              typed = typed.copyWith(
                                distanceText: () => v,
                                distance: double.tryParse(v) ?? 0,
                              ),
                            );
                          }
                        },
                        label: 'Distance in ${unit.label}',
                        placeholder: '',
                        decimal: unit == DistanceUnit.mi,
                        wheel: WheelRange(step, step * 1000, step: step),
                        onCommit: () => update(
                          typed = typed.copyWith(
                            distanceText: () => null,
                            reach: math.max(typed.reach, typed.distance),
                          ),
                        ),
                      ),
                      Txt(' ${unit.label}', TextStyles.body, color: p.fg2),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        StepSlider(
          (s.distance / step).round(),
          (max / step).round(),
          (v) => update(
            s.copyWith(
              distance: (v * step * 1000).round() / 1000,
              distanceText: () => null,
            ),
          ),
          description: 'Distance in ${unit.label}',
          say: (v) => v == 0
              ? 'Not set'
              : '${distanceValue(v * step, unit)} ${unit.label}',
        ),
        Row(
          children: [
            Expanded(child: Txt('0', TextStyles.caption, color: p.fg2)),
            Txt(
              '${maxText.endsWith('.0') ? maxText.substring(0, maxText.length - 2) : maxText} ${unit.label}',
              TextStyles.caption,
              color: p.fg2,
            ),
          ],
        ),
      ],
    );
  }
}

/// [a]'s name, with how long the user's sessions of it usually last beside
/// it once they have done it often enough to say ([usualSec]).
Widget activityName(AppState state, Activity a) =>
    switch (usualSec(state, a.id)) {
      final sec? => BesideOrUnder(
        lead: Txt(a.name, TextStyles.body),
        trail: Tag('Usually ${Fmt.minutes(sec)}'),
      ),
      null => Txt(a.name, TextStyles.body),
    };
