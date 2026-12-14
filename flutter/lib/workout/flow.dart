import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/program.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../platform/alarms.dart';
import '../settings/prefs.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'format.dart';
import 'lifting.dart';
import 'pickers.dart';
import 'session.dart';
import 'top_sets.dart';
import 'upcoming.dart';

/// Appends [events] to the log, stamped [at] or, when null, now; what it
/// wrote, which is nothing while another write is in flight.
typedef OnEvents = Future<List<Entry>> Function(
  List<Event> events, {
  Stamp? at,
});

/// Sets of the running workout's day not yet logged.
int unloggedSets(AppState state) => state.active == null
    ? 0
    : state.sessionExercises().fold(
        0,
        (n, ex) => n + Commands.reps(state, ex).where((r) => r == null).length,
      );

/// Whether logging the set at [key] starts a rest: it is not logged yet, and
/// another set is still to do after it.
bool startsRest(AppState state, SetKey key) =>
    state.active?.sets.containsKey(key) == false && unloggedSets(state) > 1;

/// The rest's words, on the rest bar and in its notification, the exercise
/// named as every other place writes it.
String restLabel(Exercise ex, int setIndex) =>
    'Rest after ${ex.name} '
    '${setIndex == ex.scheme.sets ? 'last set' : 'set $setIndex'}';

/// The rest running in the bottom bar.
typedef Rest = ({int remainingSec, int totalSec, String label});

sealed class _Ask {
  const _Ask();
}

final class _Weight extends _Ask {
  const _Weight(this.ex, this.weight, this.starting);
  final Exercise ex;
  final int weight;
  final bool starting;
}

final class _FiveRm extends _Ask {
  const _FiveRm(this.ex, this.fiveRm);
  final Exercise ex;
  final int fiveRm;
}

final class _EndConfirm extends _Ask {
  const _EndConfirm(this.unlogged);
  final int unlogged;
}

final class _Swap extends _Ask {
  const _Swap(this.ex, this.name, {this.create = false});
  final Exercise ex;
  final String name;
  final bool create;
}

final class _TopFinish extends _Ask {
  const _TopFinish(this.estimateSec, this.durationSec, this.unlogged);
  final int estimateSec;
  final int durationSec;
  final String? unlogged;
  int get maxSec => estimateSec * 2 > 3600 ? estimateSec * 2 : 3600;
}

final class _QuickLog extends _Ask {
  const _QuickLog(this.n);
  final int n;
}

/// What the workout page does as it opens from a Track sub-bubble: the
/// same as its own Start workout, Quick log or Log top sets.
enum WorkoutAction { program, quick, top }

/// The lifting part of the Workout tab: the next workout and the ways to
/// start or log one, or the workout in progress, with every sheet they ask.
/// It reads [state], [prefs] and [now], arms rests through [alarms], and
/// writes only through [onEvents].
class WorkoutFlow extends StatefulWidget {
  const WorkoutFlow({
    super.key,
    required this.state,
    required this.prefs,
    required this.alarms,
    required this.now,
    required this.onEvents,
    required this.stillLifting,
    required this.onKeepGoing,
    this.meals = const [],
    this.action,
    this.onBack,
  });

  final AppState state;
  final Prefs prefs;
  final Alarms alarms;
  final Stamp Function() now;
  final OnEvents onEvents;

  /// When the open workout was left open, as `AppModel.stillLifting` says:
  /// Still lifting? asks, and Finish ends it there (ADR 35).
  final Stamp? Function() stillLifting;
  final VoidCallback onKeepGoing;

  /// The meal photos' times, for the streak line.
  final List<Stamp> meals;

  /// Run once as the page opens.
  final WorkoutAction? action;

  /// Back to the page it was pushed over.
  final VoidCallback? onBack;

  @override
  State<WorkoutFlow> createState() => _WorkoutFlowState();
}

class _WorkoutFlowState extends State<WorkoutFlow> {
  _Ask? _sheet;
  _Ask? _last;
  String? _undo;
  VoidCallback? _undoRun;
  Timer? _undoTimer;
  Timer? _tick;
  Stamp? _endAt;
  Stamp? _lastIdle;
  bool _upcoming = false;
  int _quickLogs = 0;
  final _startWeights = <(String, String, Tier), int>{};

  AppState get _state => widget.state;
  Prefs get _prefs => widget.prefs;
  Stamp get _now => widget.now();

  Map<Tier, int> get _restTargets => {
    for (final t in Tier.values) t: _prefs.rest(t.id),
  };

  @override
  void initState() {
    super.initState();
    _ticking();
    if (widget.action case final a?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        switch (a) {
          case WorkoutAction.program:
            _startFlow(_state);
          case WorkoutAction.quick:
            _open(_QuickLog(++_quickLogs));
          case WorkoutAction.top:
            _startTop();
        }
      });
    }
  }

  @override
  void didUpdateWidget(WorkoutFlow old) {
    super.didUpdateWidget(old);
    _ticking();
  }

  void _ticking() {
    final on = _state.active != null;
    if (on == (_tick != null)) return;
    _tick?.cancel();
    _tick = on
        ? Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}))
        : null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    _undoTimer?.cancel();
    super.dispose();
  }

  void _open(_Ask s) => setState(() => _sheet = _last = s);

  void _close() => setState(() {
    _sheet = null;
    _endAt = null;
  });

  AppState _after(AppState s, List<Event> events) =>
      events.fold(s, (s, e) => s.apply(Entry(0, _now, e)));

  Future<List<Entry>> _emit(List<Event> events, {Stamp? at}) =>
      events.isEmpty ? Future.value(const []) : widget.onEvents(events, at: at);

  Rest? _rest() {
    final end = _prefs.restEndMillis;
    if (end == 0) return null;
    final left = (end - _now.epochSecond * 1000 + 999) ~/ 1000;
    return (
      remainingSec: left < 0 ? 0 : left,
      totalSec: _prefs.restTotalSec,
      label: _prefs.restLabel,
    );
  }

  void _startRest(Exercise ex, int setIndex) {
    final sec =
        Commands.restSec(ex.tier, ex.scheme.reps, _restTargets) ??
        ex.tier.defaultRestSec;
    final end = (_now.epochSecond + sec) * 1000;
    final label = restLabel(ex, setIndex);
    _prefs
      ..restEndMillis = end
      ..restTotalSec = sec
      ..restLabel = label;
    widget.alarms.startRest(DateTime.fromMillisecondsSinceEpoch(end), label);
  }

  void _cancelRest() {
    _prefs.restEndMillis = 0;
    widget.alarms.cancelRest();
    setState(() {});
  }

  void _cancelRestFor(Exercise ex, int setIndex) {
    if (_prefs.restEndMillis != 0 &&
        _prefs.restLabel == restLabel(ex, setIndex)) {
      _cancelRest();
    }
  }

  void _offerUndo(String label, VoidCallback run) {
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _undo = _undoRun = null);
    });
    setState(() {
      _undo = label;
      _undoRun = run;
    });
  }

  Map<(String, Tier), int> get _swapWeights => {
    for (final MapEntry(key: (id, ex, tier), :value) in _startWeights.entries)
      if (id == _state.active?.id) (ex, tier): value,
  };

  _Weight _weightSheet(AppState s, Exercise ex) => _Weight(
    ex,
    ex.weight ??
        _swapWeights[(ex.id, ex.tier)] ??
        Commands.estimate(s, ex, _prefs.plates) ??
        (s.builtins.factor(ex.id, s.exerciseMeta[ex.id]) != null ? 0 : 45),
    ex.weight == null && ex.swappedFrom == null,
  );

  void _startFlow(AppState s) {
    if (Commands.missingWeight(s) case final missing?) {
      _open(_weightSheet(s, missing));
      return;
    }
    _close();
    widget.alarms.requestNotifications();
    final adapt = _prefs.autoAdaptWeights
        ? s.adaptSessionStartEvents(s.nextDay)
        : const <Event>[];
    _emit([...adapt, ...Commands.start(_after(s, adapt), _now)]);
  }

  void _startTop() {
    _close();
    _emit(Commands.startTop(_state, _now));
  }

  Future<void> _log(
    Exercise ex,
    int i,
    int w,
    int r,
    double? rpe,
    int? right,
  ) async {
    final rest = startsRest(_state, (
      exercise: ex.id,
      tier: ex.tier,
      setIndex: i,
    ));
    final written = await _emit(
      Commands.logSet(
        _state,
        ex,
        i,
        r,
        w,
        _now,
        _restTargets,
        rpe: rpe,
        right: right,
      ),
    );
    if (rest && written.isNotEmpty && mounted) _startRest(ex, i);
  }

  void _logTop(Exercise ex, int w, int r, int n, int? right) => _emit(
    Commands.logSet(
      _state,
      ex,
      1,
      r,
      w,
      _now,
      _restTargets,
      sets: n,
      right: right,
    ),
  );

  Future<void> _clear(Exercise ex, int i) async {
    final saved =
        _state.active?.sets[(exercise: ex.id, tier: ex.tier, setIndex: i)];
    final top = _state.active?.clock == false;
    final written = await _emit(Commands.clearSet(_state, ex, i));
    if (written.isEmpty || !mounted) return;
    _cancelRestFor(ex, i);
    if (saved == null) return;
    _offerUndo(
      top ? 'Cleared ${ex.name}' : 'Cleared ${ex.name} set $i',
      () => _emit(Commands.restoreSet(_state, saved.event), at: saved.ts),
    );
  }

  void _end() {
    final n = unloggedSets(_state);
    if (n > 0) {
      _open(_EndConfirm(n));
    } else {
      _endFlow();
    }
  }

  void _endFlow() {
    if (Commands.pendingFiveRm(_state) case final pending?) {
      _open(_FiveRm(pending, pending.weight ?? 0));
    } else {
      _finish(null);
    }
  }

  void _finish(int? fiveRm) {
    final at = _endAt;
    _emit(Commands.end(_state, at ?? _now, fiveRm), at: at);
    _cancelRest();
    _close();
  }

  void _finishTop(List<String> added) {
    final lines = [
      for (final s in _state.active?.sets.values ?? const <LoggedSet>[])
        s.event,
    ];
    if (lines.isEmpty) {
      _emit(Commands.endTop(_state, _now, Commands.sessionDurationSec.first));
      return;
    }
    final est = Commands.topDurationSec(lines);
    _open(_TopFinish(est, est, topUnlogged(_state, added)));
  }

  void _finishAt(Stamp at) {
    final a = _state.active;
    if (a == null) return;
    _endAt = at;
    if (a.clock) {
      _endFlow();
      return;
    }
    _emit(
      Commands.endTop(
        _state,
        at,
        Commands.topDurationSec([for (final s in a.sets.values) s.event]),
      ),
      at: at,
    );
    _endAt = null;
  }

  Future<void> _confirm(_Ask c) async {
    switch (c) {
      case _Weight(:final ex, :final weight) when ex.swappedFrom != null:
        if (_state.active?.id case final id?) {
          _startWeights[(id, ex.id, ex.tier)] = weight;
        }
        _close();
      case _Weight(:final ex, :final weight, :final starting):
        final before = _state;
        final events = Commands.editWeight(before, ex, weight);
        final written = await _emit(events);
        if (!mounted || (events.isNotEmpty && written.isEmpty)) return;
        if (starting && before.active == null && !_upcoming) {
          _startFlow(_after(before, events));
        } else {
          _close();
        }
      case _FiveRm(:final fiveRm):
        _finish(fiveRm);
      case _EndConfirm():
        _endFlow();
      case _Swap(:final ex, :final name):
        _emit(Commands.swap(_state, ex, name));
        _close();
      case _TopFinish(:final durationSec):
        _emit(Commands.endTop(_state, _now, durationSec));
        _close();
      case _QuickLog():
        _close();
    }
  }

  List<Widget> _content(_Ask? s) => switch (s) {
    null => const [],
    _Weight(:final ex, :final weight, :final starting) => [
      SheetTitle(
        starting
            ? 'Starting weight for ${ex.name.toLowerCase()}'
            : '${ex.name} weight',
        body: detail(ex),
      ),
      Stepper(
        '$weight',
        () => _open(_Weight(ex, weight - 5 < 0 ? 0 : weight - 5, starting)),
        () => _open(_Weight(ex, weight + 5, starting)),
        unit: 'lb',
        label: '${ex.name.toLowerCase()} weight',
      ),
      PillButton(
        starting ? 'Save and continue' : 'Save ${lb(weight)}',
        () => _confirm(s),
        primary: true,
        enabled: starting || weight != ex.weight,
        writes: true,
      ),
    ],
    _FiveRm(:final ex, :final fiveRm) => [
      SheetTitle(
        'New 5RM for ${ex.name.toLowerCase()}',
        body:
            '${ex.name} missed 10×1+. It restarts at 5×3+ with 85% of this '
            '5RM: ${lb(Progression.t1FromFiveRm(fiveRm))}.',
      ),
      Stepper(
        '$fiveRm',
        () => _open(_FiveRm(ex, fiveRm - 5 < 5 ? 5 : fiveRm - 5)),
        () => _open(_FiveRm(ex, fiveRm + 5)),
        unit: 'lb',
        label: '5RM',
      ),
      PillButton('End workout', () => _confirm(s), primary: true, writes: true),
    ],
    _EndConfirm(:final unlogged) => [
      SheetTitle(
        'End workout?',
        body: '$unlogged ${unlogged == 1 ? 'set' : 'sets'} not logged',
      ),
      PillPair('Resume workout', _close, 'End workout', () => _confirm(s)),
    ],
    _Swap() => swapSheet(
      _state,
      s.ex,
      s.name,
      s.create,
      (name, create) => _open(_Swap(s.ex, name, create: create)),
      (name) => _confirm(_Swap(s.ex, name)),
    ),
    _TopFinish() => _topFinish(s),
    _QuickLog(:final n) => [
      QuickLogSheet(
        key: ValueKey(n),
        state: _state,
        now: _now,
        onClose: _close,
        onLog: (name, sets, reps, weight, right) async {
          _close();
          final before = _state;
          final written = await _emit(
            Commands.quickLog(
              before,
              name,
              sets,
              reps,
              weight,
              _now,
              right: right,
            ),
          );
          if (!mounted) return;
          if (quickLogged(before, written) case (final label, final undo)) {
            _offerUndo(label, () => _emit(undo(_state)));
          }
        },
      ),
    ],
  };

  List<Widget> _topFinish(_TopFinish s) {
    final p = RepsilonTheme.of(context);
    const step = Commands.topDurationStepSec;
    return [
      SheetTitle('How long?', body: s.unlogged),
      Txt(Fmt.minutes(s.durationSec), TextStyles.title1),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StepSlider(
            s.durationSec ~/ step - 1,
            s.maxSec ~/ step - 1,
            (i) {
              if ((i + 1) * step != s.durationSec) {
                HapticFeedback.selectionClick();
              }
              _open(_TopFinish(s.estimateSec, (i + 1) * step, s.unlogged));
            },
            description: 'Duration',
            say: (i) => Fmt.minutes((i + 1) * step),
            from: s.estimateSec ~/ step - 1,
          ),
          Row(
            children: [
              Expanded(
                child: Txt(Fmt.minutes(step), TextStyles.caption, color: p.fg2),
              ),
              Txt(Fmt.minutes(s.maxSec), TextStyles.caption, color: p.fg2),
            ],
          ),
        ],
      ),
      PillButton(
        'Save workout',
        () => _confirm(s),
        primary: true,
        writes: true,
      ),
    ];
  }

  Widget _page() {
    final s = _state;
    final plates = _prefs.plates;
    if (_upcoming) {
      return UpcomingScreen(
        state: s,
        today: _now.toLocalDate(),
        plates: plates,
        onBack: () => setState(() => _upcoming = false),
        onUseSuggestion: (ex, w) => _emit(Commands.editWeight(s, ex, w)),
      );
    }
    final undo = UndoBar(
      _undo,
      () {
        final run = _undoRun;
        _undoTimer?.cancel();
        setState(() => _undo = _undoRun = null);
        run?.call();
      },
      onDismiss: () {
        _undoTimer?.cancel();
        setState(() => _undo = _undoRun = null);
      },
    );
    final a = s.active;
    if (a == null) {
      return LiftingScreen(
        state: s,
        today: _now.toLocalDate(),
        plates: plates,
        onStart: () => _startFlow(_state),
        onEditWeight: (ex) => _open(_weightSheet(_state, ex)),
        onUseSuggestion: (ex, w) => _emit(Commands.editWeight(_state, ex, w)),
        onStartTop: _startTop,
        onQuickLog: () => _open(_QuickLog(++_quickLogs)),
        onUpcoming: () => setState(() => _upcoming = true),
        streakOf: (day) => streak(_state, widget.meals, day),
        now: widget.now,
        undo: undo,
        onBack: widget.onBack,
      );
    }
    if (!a.clock) {
      return TopSetsScreen(
        state: s,
        plates: plates,
        undo: undo,
        onLog: _logTop,
        onClear: (ex) => _clear(ex, 1),
        onFinish: _finishTop,
        onBack: widget.onBack,
      );
    }
    return SessionScreen(
      state: s,
      now: _now,
      rest: _rest(),
      plates: plates,
      showPlates: _prefs.showPlates,
      warmups: _prefs.warmups,
      undo: undo,
      onLog: _log,
      onClear: _clear,
      onEditWeight: (ex) => _open(_weightSheet(_state, ex)),
      onSwap: (ex) => _open(_Swap(ex, '')),
      onSkipRest: _cancelRest,
      onEnd: _end,
      onUseSuggestion: (ex, w) => _emit(Commands.editWeight(_state, ex, w)),
      startWeights: _swapWeights,
      onBack: widget.onBack,
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _state.active;
    final idle = widget.stillLifting();
    if (idle != null) _lastIdle = idle;
    final last = idle ?? _lastIdle;
    final keep = widget.onKeepGoing;
    return PopScope(
      canPop: !_upcoming,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _upcoming = false);
      },
      child: Stack(
        children: [
          Positioned.fill(child: _page()),
          Sheet(
            visible: _sheet != null,
            onDismiss: _close,
            children: _content(_sheet ?? _last),
          ),
          Sheet(
            visible: idle != null && _sheet == null,
            onDismiss: keep,
            children: [
              if (last != null) ...[
                SheetTitle(
                  'Still lifting?',
                  body:
                      '${a?.sets.isNotEmpty ?? true ? 'Last set' : 'Started, no sets logged'}: '
                      '${dayTimeText(last, _now.toLocalDate())}. '
                      'Finish the workout there, or keep going.',
                ),
                TwoUp(
                  fit: TwoUpFit.halvesOrStacked,
                  gap: Space.md,
                  children: [
                    PillButton('Keep going', keep, onSurface: true),
                    PillButton(
                      'Finish workout',
                      () => _finishAt(last),
                      primary: true,
                      writes: true,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
