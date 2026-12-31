import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/notice_log.dart' show syncNotice;
import '../engine/plates.dart';
import '../engine/program.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/predict.dart';
import '../log/rhythm.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../platform/alarms.dart';
import '../platform/screen.dart';
import '../settings/prefs.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'format.dart';
import '../log/muscles.dart' show Muscle;
import 'pickers.dart';
import 'session.dart';
import 'top_sets.dart';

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
        (n, ex) =>
            n +
            [for (var i = 1; i <= ex.scheme.sets; i++) state.active!.at(ex, i)]
                .where((r) => r == null)
                .length,
      );

/// Whether logging the set at [key] starts a rest: it is not logged yet, and
/// another set is still to do after it.
bool startsRest(AppState state, SetKey key) =>
    state.active?.sets.containsKey(key) == false && unloggedSets(state) > 1;

/// Whether no set of exercise [id] was ever logged, this workout included.
bool neverLogged(AppState state, String id) =>
    !state.records.any((r) => r.sets.any((x) => x.exercise == id)) &&
    !(state.active?.sets.keys.any((k) => k.exercise == id) ?? false);

/// The rest's words, on the rest bar and in its notification, the exercise
/// named as every other place writes it.
String restLabel(Exercise ex, int setIndex) =>
    'Rest after ${ex.name} '
    '${setIndex == ex.scheme.sets ? 'last set' : 'set $setIndex'}';

/// How the first set of a new lift felt, and the plate steps it moves the
/// next set's weight.
enum Effort {
  easy('Easy', 1),
  good('Good', 0),
  hard('Hard', -1);

  const Effort(this.label, this.steps);

  final String label;
  final int steps;
}

/// Whether logging a set of [ex] in [state] asks how it felt: the workout
/// runs on a clock, no set of [ex] was ever logged, and its weight is a load
/// that moves in steps, not a body weight or a hold.
bool asksEffort(AppState state, Exercise ex) =>
    state.active?.clock == true &&
    neverLogged(state, ex.id) &&
    state.step(ex.id) != 0 &&
    state.builtins.factor(ex.id, state.exerciseMeta[ex.id]) == null;

/// The next set's weight after a set at [weight] felt [effort]: one step of
/// [ex] more or less, never below the empty bar on a barbell lift or below 0.
/// Where the plates cannot make that on a barbell lift, the next lower weight
/// they make, but never below [weight] after an easy set.
int effortWeight(
  AppState state,
  Exercise ex,
  int weight,
  Effort effort,
  Plates plates,
) {
  final barbell = state.builtins.barbell(ex.id);
  final floor = barbell ? plates.bar : 0;
  var w = math.max(
    math.min(floor, weight),
    weight + effort.steps * state.step(ex.id),
  );
  while (barbell && w > floor && w != weight && plates.perSide(w) == null) {
    w--;
  }
  return w;
}

/// The weight to offer for the sets left after [ex]'s last logged set missed
/// its target, as after a hard set; null when there is none.
int? lighterWeight(
  AppState state,
  Exercise ex,
  Efforts efforts,
  Plates plates,
) {
  final missed = missedSet(state, ex, efforts);
  if (missed == null) return null;
  final w = effortWeight(state, ex, missed.weight, Effort.hard, plates);
  return w < missed.weight ? w : null;
}

/// The rest running in the bottom bar.
typedef Rest = ({int remainingSec, int totalSec, String label});

/// The rest [prefs] hold at [now], or null when none was started.
Rest? restOf(Prefs prefs, Stamp now) {
  final end = prefs.restEndMillis;
  if (end == 0) return null;
  final left = (end - now.epochSecond * 1000 + 999) ~/ 1000;
  return (
    remainingSec: left < 0 ? 0 : left,
    totalSec: prefs.restTotalSec,
    label: prefs.restLabel,
  );
}

Rests _restsOf(AppState state, Prefs prefs) =>
    Rests(LearnedRests.of(state), prefs.restByHand);

/// What Log writes for set [i] of [ex], here and on the workout notice: the
/// set, after the lift's starting weight when its first set ever is at
/// another one.
List<Event> setEvents(
  AppState state,
  Prefs prefs,
  Exercise ex,
  int i,
  int w,
  int r,
  Stamp now, {
  double? rpe,
  int? right,
  bool maxAttempt = false,
}) {
  final rests = _restsOf(state, prefs);
  final set = Commands.logSet(
    state,
    ex,
    i,
    r,
    w,
    now,
    rests.targets,
    rpe: rpe,
    right: right,
    customRest: rests.custom,
    maxAttempt: maxAttempt,
  );
  return [
    if (set.isNotEmpty && w != ex.weight && neverLogged(state, ex.id))
      ...Commands.editWeight(state, ex, w),
    ...set,
  ];
}

/// The rest after set [i] of [ex], logged over [before] and now in [state]:
/// one starts when it was not logged yet and more are left, and none runs
/// after the workout's last.
void restAfterSet(
  Prefs prefs,
  Alarms alarms,
  AppState before,
  AppState state,
  Exercise ex,
  int i,
  Stamp now,
) {
  if (unloggedSets(state) == 0) return cancelRest(prefs, alarms);
  if (!startsRest(before, (exercise: ex.id, tier: ex.tier, setIndex: i))) {
    return;
  }
  final rests = _restsOf(state, prefs);
  final sec =
      Commands.restSec(
        ex.tier,
        ex.scheme.reps,
        rests.targets,
        exercise: ex.id,
        custom: rests.custom,
      ) ??
      ex.tier.defaultRestSec;
  prefs
    ..restEndMillis = (now.epochSecond + sec) * 1000
    ..restTotalSec = sec
    ..restLabel = restLabel(ex, i);
  armRest(prefs, alarms, now);
}

/// Shows the rest [prefs] hold on the phone, or none with its alerts off.
void armRest(Prefs prefs, Alarms alarms, Stamp now) {
  final end = prefs.restEndMillis;
  if (end <= now.epochSecond * 1000) return;
  if (!prefs.restAlerts) {
    alarms.cancelRest();
    return;
  }
  alarms.startRest(DateTime.fromMillisecondsSinceEpoch(end), prefs.restLabel);
}

void cancelRest(Prefs prefs, Alarms alarms) {
  prefs.restEndMillis = 0;
  alarms.cancelRest();
}

/// Ends the rest set [i] of [ex] started.
void cancelRestFor(Prefs prefs, Alarms alarms, Exercise ex, int i) {
  if (prefs.restEndMillis != 0 && prefs.restLabel == restLabel(ex, i)) {
    cancelRest(prefs, alarms);
  }
}

/// Drops the answer given for set [i] of [ex] when it was for another
/// weight than [w], or for a missed set that [reps] no longer misses.
void forgetEffort(
  Prefs prefs,
  AppState before,
  Exercise ex,
  int i,
  int w,
  int reps,
) {
  final a = before.active!;
  final answers = prefs.efforts(a.id);
  final key = (ex.id, ex.tier, i);
  if (!answers.containsKey(key)) return;
  final old = a.at(ex, i)?.event;
  final made =
      old != null && old.count < ex.scheme.reps && reps >= ex.scheme.reps;
  if (!made && (old?.weight ?? prefs.rated[(a.id, ex.id)]) == w) return;
  prefs.setEfforts(a.id, {...answers}..remove(key));
}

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
  const _Swap(this.ex, this.name, {this.create = false, this.filter});
  final Exercise ex;
  final String name;
  final bool create;
  final Set<Muscle>? filter;
}

final class _TopFinish extends _Ask {
  const _TopFinish(this.estimateSec, this.durationSec, this.unlogged);
  final int estimateSec;
  final int durationSec;
  final String? unlogged;
}

final class _Effort extends _Ask {
  const _Effort(this.ex, this.setIndex, this.weight, this.warm);
  final Exercise ex;
  final int setIndex;
  final int weight;
  final bool warm;
}

final class _Warm extends _Ask {
  const _Warm();
}

/// The workout in progress, with every sheet it asks; with no workout
/// running it leaves through [onBack]. It reads [state], [prefs] and [now],
/// arms rests through [alarms], and writes only through [onEvents].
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
    this.start = false,
    this.onBack,
    this.onLeave,
  });

  final AppState state;
  final Prefs prefs;
  final Alarms alarms;
  final Stamp Function() now;
  final OnEvents onEvents;

  /// When the open workout was left open, as `AppModel.stillLifting` says:
  /// Still lifting? asks, and Finish ends it there.
  final Stamp? Function() stillLifting;
  final VoidCallback onKeepGoing;

  /// Whether the page starts the next workout as it opens when none runs,
  /// as the Track menu's Program does.
  final bool start;

  /// Closes the page: its Back, and the way out once no workout runs.
  final VoidCallback? onBack;

  /// Called as the page closes, however it closes.
  final VoidCallback? onLeave;

  @override
  State<WorkoutFlow> createState() => _WorkoutFlowState();
}

class _WorkoutFlowState extends State<WorkoutFlow> {
  _Ask? _sheet;
  _Ask? _last;
  String? _undo;
  VoidCallback? _undoRun;
  Timer? _undoTimer;
  Timer? _justAsked;
  Timer? _tick;
  Stamp? _endAt;
  Stamp? _lastIdle;
  bool _askingIdle = false;
  bool _starting = false;
  bool _left = false;
  final _keep = KeepOn();
  late int _touchedSec = _now.epochSecond;
  final _startWeights = <(String, String, Tier), int>{};

  AppState get _state => widget.state;
  Prefs get _prefs => widget.prefs;
  Stamp get _now => widget.now();

  @override
  void initState() {
    super.initState();
    _ticking();
    if (widget.start && _state.active == null) {
      _starting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startFlow(_state);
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
        ? Timer.periodic(const Duration(seconds: 1), (_) {
            _holdScreen();
            setState(() {});
          })
        : null;
    if (!on) _keep(false);
  }

  /// Keeps the screen on while this page is in front and no rest runs, until
  /// 10 minutes after the last touch, logged set or rest.
  void _holdScreen() {
    final now = _now;
    final since = math.max(_touchedSec, _prefs.restEndMillis ~/ 1000);
    _keep(
      _prefs.keepScreenOn &&
          (ModalRoute.isCurrentOf(context) ?? true) &&
          (restOf(_prefs, now)?.remainingSec ?? 0) == 0 &&
          now.epochSecond - since < 600,
    );
  }

  void _touch() => _touchedSec = _now.epochSecond;

  @override
  void dispose() {
    _tick?.cancel();
    _undoTimer?.cancel();
    _justAsked?.cancel();
    _keep(false);
    super.dispose();
  }

  /// Starts the first second of a question, [byItself] when no tap asked for
  /// it: it then takes no tap, so one meant for Log cannot answer it.
  void _asked({required bool byItself}) {
    _justAsked?.cancel();
    _justAsked = byItself
        ? Timer(const Duration(seconds: 1), () => setState(() {}))
        : null;
  }

  void _open(_Ask s) {
    _asked(byItself: s is _Effort || s is _Warm);
    setState(() => _sheet = _last = s);
  }

  void _close() => setState(() {
    _sheet = null;
    _endAt = null;
  });

  AppState _after(AppState s, List<Event> events) =>
      events.fold(s, (s, e) => s.apply(Entry(0, _now, e)));

  Future<List<Entry>> _emit(List<Event> events, {Stamp? at}) {
    _touch();
    return events.isEmpty
        ? Future.value(const [])
        : widget.onEvents(events, at: at);
  }

  Future<bool> _warmDue() async =>
      _prefs.restAlerts &&
      !_prefs.restAsked &&
      !await widget.alarms.notificationsAllowed();

  void _rate(_Effort s, Effort effort) {
    if (_state.active case final a?) {
      _prefs.setEfforts(a.id, {
        ..._prefs.efforts(a.id),
        (s.ex.id, s.ex.tier, s.setIndex): effortWeight(
          _state,
          s.ex,
          s.weight,
          effort,
          _prefs.plates,
        ),
      });
      _syncNotice();
    }
    _afterEffort(s);
  }

  void _goLighter(Exercise ex, int w) {
    final a = _state.active;
    final missed = missedSet(_state, ex, _prefs.efforts(a?.id ?? ''));
    if (a == null || missed == null) return;
    setState(
      () => _prefs.setEfforts(a.id, {
        ..._prefs.efforts(a.id),
        (ex.id, ex.tier, missed.setIndex): w,
      }),
    );
    _syncNotice();
  }

  void _toggleWarmed(Exercise ex) {
    final id = _state.active?.id;
    if (id == null) return;
    final on = _prefs.warmed(id);
    setState(
      () => _prefs.setWarmed(
        id,
        on.contains(ex.key) ? ({...on}..remove(ex.key)) : {...on, ex.key},
      ),
    );
  }

  void _afterEffort(_Effort s) => s.warm ? _open(const _Warm()) : _close();

  void _notNow() {
    _prefs
      ..restAsked = true
      ..restAlerts = false;
    armRest(_prefs, widget.alarms, _now);
    _close();
  }

  Future<void> _allow() async {
    _prefs.restAsked = true;
    _close();
    if (!await widget.alarms.requestNotifications() || !mounted) return;
    _syncNotice();
    armRest(_prefs, widget.alarms, _now);
  }

  void _syncNotice() => unawaited(
    syncNotice(
      widget.alarms,
      _state,
      _prefs,
      idle: widget.stillLifting() != null,
    ),
  );

  void _dismiss() => switch (_sheet) {
    final _Effort e => _afterEffort(e),
    _Warm() => _notNow(),
    _ => _close(),
  };

  void _cancelRest() {
    cancelRest(_prefs, widget.alarms);
    setState(() {});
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
        Commands.nextWeight(s, ex, _prefs.plates),
    ex.swappedFrom == null && neverLogged(s, ex.id),
  );

  Future<void> _startFlow(AppState s) async {
    final light = s.started
        ? Commands.lightDay(s, _prefs.plates)
        : Commands.setupLight(s);
    final lit = _after(s, light);
    final adapt = _prefs.autoAdaptWeights
        ? lit.adaptSessionStartEvents(lit.nextDay)
        : const <Event>[];
    await _emit([
      ...light,
      ...adapt,
      ...Commands.start(_after(lit, adapt), _now),
    ]);
    if (mounted) setState(() => _starting = false);
  }

  void _leave() {
    if (_left) return;
    _left = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onBack?.call();
    });
  }

  Future<void> _log(
    Exercise ex,
    int i,
    int w,
    int r,
    double? rpe,
    int? right,
    bool maxAttempt,
  ) async {
    final before = _state;
    final rest = startsRest(before, (
      exercise: ex.id,
      tier: ex.tier,
      setIndex: i,
    ));
    final events = setEvents(
      before,
      _prefs,
      ex,
      i,
      w,
      r,
      _now,
      rpe: rpe,
      right: right,
      maxAttempt: maxAttempt,
    );
    if (events.isNotEmpty) {
      forgetEffort(_prefs, before, ex, i, w, math.min(r, right ?? r));
    }
    final written = await _emit(events);
    if (written.isEmpty || !mounted) return;
    if (before.active?.at(ex, i) == null) {
      _offerUndo('Logged ${ex.name} set $i', () => _unlog(ex, i));
    }
    setState(
      () => restAfterSet(
        _prefs,
        widget.alarms,
        before,
        _after(before, events),
        ex,
        i,
        _now,
      ),
    );
    final warm = rest && await _warmDue();
    if (!mounted) return;
    final id = before.active?.id;
    if (id != null &&
        asksEffort(before, ex) &&
        !_prefs.rated.containsKey((id, ex.id))) {
      _prefs.rated[(id, ex.id)] = w;
      _open(_Effort(ex, i, w, warm));
    } else if (warm) {
      _open(const _Warm());
    }
  }

  void _logTop(Exercise ex, int w, int r, int n, int? right) {
    final rests = _restsOf(_state, _prefs);
    _emit(
      Commands.logSet(
        _state,
        ex,
        1,
        r,
        w,
        _now,
        rests.targets,
        sets: n,
        right: right,
        customRest: rests.custom,
      ),
    );
  }

  /// Takes the set out of the log and stops its rest; whether it did.
  Future<bool> _unlog(Exercise ex, int i) async {
    final before = _state;
    final old = before.active?.at(ex, i)?.event;
    final written = await _emit(Commands.clearSet(before, ex, i));
    if (written.isEmpty || !mounted) return false;
    if (old != null) {
      forgetEffort(_prefs, before, ex, i, old.weight, ex.scheme.reps);
    }
    setState(() => cancelRestFor(_prefs, widget.alarms, ex, i));
    return true;
  }

  Future<void> _clear(Exercise ex, int i) async {
    final saved = _state.active?.at(ex, i);
    final top = _state.active?.clock == false;
    if (!await _unlog(ex, i) || saved == null) return;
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
      _open(_FiveRm(pending, Commands.fiveRmGuess(_state, pending)));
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
    final est = topEstimateSec(_state, lines);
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
        topEstimateSec(_state, [for (final s in a.sets.values) s.event]),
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
      case _Weight(:final ex, :final weight):
        final events = Commands.editWeight(_state, ex, weight);
        final written = await _emit(events);
        if (!mounted || (events.isNotEmpty && written.isEmpty)) return;
        _close();
      case _FiveRm(:final fiveRm):
        _finish(fiveRm);
      case _EndConfirm():
        _endFlow();
      case _Swap(:final ex, :final name):
        _emit(Commands.swap(_state, ex, name, keepSets: true));
        _close();
      case _TopFinish(:final durationSec):
        _emit(Commands.endTop(_state, _now, durationSec));
        _close();
      case _Effort() || _Warm():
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
        'Save ${lb(weight)}',
        () => _confirm(s),
        primary: true,
        enabled: weight != ex.weight,
        writes: true,
      ),
    ],
    _FiveRm(:final ex, :final fiveRm) => [
      SheetTitle(
        'New 5RM for ${ex.name.toLowerCase()}',
        body:
            '${ex.name} missed 10×1+. It restarts at 5×3+ with '
            '${fiveRm * 0.85 < Wendler.bar ? 'the empty bar' : '85% of this 5RM'}'
            ': ${lb(Progression.t1FromFiveRm(fiveRm))}.',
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
      s.filter,
      (name, create) =>
          _open(_Swap(s.ex, name, create: create, filter: s.filter)),
      (filter) => _open(_Swap(s.ex, s.name, filter: filter)),
      (name) => _confirm(_Swap(s.ex, name)),
    ),
    _TopFinish() => _topFinish(s),
    _Effort() => [
      const SheetTitle('How was that set?'),
      for (final e in Effort.values)
        PillButton(e.label, () => _rate(s, e), onSurface: true),
    ],
    _Warm() => [
      const SheetTitle('Get a buzz when rest is over'),
      PillPair('Not now', _notNow, 'Allow', _allow),
    ],
  };

  List<Widget> _topFinish(_TopFinish s) => howLong(
    context,
    estimateSec: s.estimateSec,
    durationSec: s.durationSec,
    unlogged: s.unlogged,
    usualMin: activeUsualMinutes(_state),
    onDuration: (sec) => _open(_TopFinish(s.estimateSec, sec, s.unlogged)),
    onSave: () => _confirm(s),
  );

  /// The workout's page, or null once none runs.
  Widget? _page() {
    final s = _state;
    final plates = _prefs.plates;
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
      if (_starting) return const SizedBox.expand();
      if (ModalRoute.isCurrentOf(context) ?? true) _leave();
      return null;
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
    final efforts = _prefs.efforts(a.id);
    return SessionScreen(
      state: s,
      now: _now,
      rest: restOf(_prefs, _now),
      plates: plates,
      showPlates: _prefs.showPlates,
      warmups: _prefs.warmups,
      warmed: _prefs.warmed(a.id),
      onWarmed: _toggleWarmed,
      undo: undo,
      onLog: _log,
      onClear: _clear,
      onEditWeight: (ex) => _open(_weightSheet(_state, ex)),
      onSwap: (ex) => _open(_Swap(ex, '')),
      onSkipRest: _cancelRest,
      onEnd: _end,
      onUseSuggestion: (ex, w) => _emit(Commands.editWeight(_state, ex, w)),
      startWeights: _swapWeights,
      efforts: efforts,
      lighter: (ex) => lighterWeight(s, ex, efforts, plates),
      onLighter: _goLighter,
      onBack: widget.onBack,
      formSeen: _prefs.level == 'noob' ? _prefs.formSeen : null,
      onFormSeen: (id) => _prefs.formSeen = {..._prefs.formSeen, id},
      onWheelHint: _prefs.wheelHinted ? null : () => _prefs.wheelHinted = true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _state.active;
    final idle = widget.stillLifting();
    if (idle != null) _lastIdle = idle;
    final last = idle ?? _lastIdle;
    final askIdle = idle != null && _sheet == null;
    if (askIdle && !_askingIdle) _asked(byItself: true);
    _askingIdle = askIdle;
    final keep = widget.onKeepGoing;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) widget.onLeave?.call();
      },
      child: Stack(
        children: [
          Positioned.fill(child: LastLook(child: _page())),
          AbsorbPointer(
            absorbing:
                (_sheet != null || askIdle) && (_justAsked?.isActive ?? false),
            child: Stack(
              children: [
                Sheet(
                  visible: _sheet != null && (a != null || _starting),
                  onDismiss: _dismiss,
                  children: _content(_sheet ?? _last),
                ),
                Sheet(
                  visible: askIdle,
                  onDismiss: keep,
                  children: [
                    if (last != null) ...[
                      SheetTitle(
                        'Still lifting?',
                        body:
                            '${a?.sets.isNotEmpty ?? true ? 'Last set' : 'Started, no sets logged'}: '
                            '${Fmt.weighInTime(last, _now.toLocalDate())}.',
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
          ),
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _touch(),
            ),
          ),
        ],
      ),
    );
  }
}
