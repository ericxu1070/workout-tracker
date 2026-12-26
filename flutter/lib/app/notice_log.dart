import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/predict.dart';
import '../log/time.dart';
import '../workout/format.dart';
import '../platform/alarms.dart';
import '../settings/prefs.dart';
import '../workout/flow.dart';
import '../workout/session.dart';
import 'workout_bar.dart';

/// A set the workout notification logs or takes back, and its button.
typedef NoticeSet = ({Exercise ex, int i, int w, int r, NoticeButton button});

/// The next set of the workout on a clock as its row on the workout page is
/// filled in, and its weight and reps in words.
({Exercise ex, int i, int? w, int r, String what})? _nextUp(
  AppState state,
  Prefs prefs,
) {
  final a = state.active;
  if (a == null || !a.clock) return null;
  final next = nextSet(a, [
    for (final ex in state.sessionExercises()) prefs.plates.prescribe(ex),
  ]);
  if (next == null) return null;
  final (:ex, :key) = next;
  final i = key.setIndex;
  final (:weight, :reps) = predictSet(
    state,
    ex,
    i,
    efforts: prefs.efforts(a.id),
  );
  final what = setDetail(
    ex,
    i,
    hold: state.builtins.hold(ex.id),
    weight: weight,
    reps: _toLimit(ex, i) ? null : reps,
  );
  return (ex: ex, i: i, w: weight, r: reps, what: what);
}

bool _toLimit(Exercise ex, int i) => ex.scheme.amrap && i == ex.scheme.sets;

/// The next set as the workout notification gives it under the elapsed
/// time: "Bench press set 2 · 225 lb × 3", the day once every set is logged,
/// or null with no workout on a clock.
String? noticeNext(AppState state, Prefs prefs) {
  final a = state.active;
  if (a == null || !a.clock) return null;
  final next = _nextUp(state, prefs);
  if (next == null) return a.day.title;
  return '${next.ex.name} set ${next.i} · ${next.what}';
}

/// What Log on the workout notification logs: the set [noticeNext] names.
/// None for a set done to its limit, whose reps nobody knows yet, or one with
/// no weight, or with no workout on a clock.
NoticeSet? noticeLog(AppState state, Prefs prefs) {
  final next = _nextUp(state, prefs);
  if (next == null) return null;
  final (:ex, :i, :w, :r, :what) = next;
  if (w == null || _toLimit(ex, i)) return null;
  return (
    ex: ex,
    i: i,
    w: w,
    r: r,
    button: (
      label: 'Log $what',
      tap: ['log', state.active!.id, ex.id, ex.tier.name, i, w, r].join('|'),
    ),
  );
}

/// What Undo on the workout notification takes back: the workout's newest
/// set, while it stands as the notification logged it.
NoticeSet? noticeUndo(AppState state, Prefs prefs) {
  final a = state.active;
  if (a == null || !a.clock || a.sets.isEmpty) return null;
  final MapEntry(:key, value: set) = a.sets.entries.reduce(
    (x, y) => y.value.ts.compareTo(x.value.ts) >= 0 ? y : x,
  );
  final mark = noticeMark(a, key, set);
  if (!prefs.noticeSets.contains(mark)) return null;
  for (final ex in state.sessionExercises()) {
    if (ex.id != key.exercise || ex.tier != key.tier) continue;
    final i = key.setIndex;
    return (
      ex: ex,
      i: i,
      w: set.event.weight,
      r: set.event.actualReps,
      button: (label: 'Undo', tap: 'undo|$mark'),
    );
  }
  return null;
}

/// Names [set] at [key] of [a] as it was logged: any edit of its weight or
/// reps, or logging it anew, gives another name.
String noticeMark(ActiveSession a, SetKey key, LoggedSet set) => [
  a.id,
  key.exercise,
  key.tier.name,
  key.setIndex,
  set.event.weight,
  set.event.actualReps,
  set.event.right,
  set.ts.epochSecond,
].join('|');

/// What [step] writes over [state]: its set as Log on the page does, or the
/// set taken out.
List<Event> noticeEvents(
  AppState state,
  Prefs prefs,
  NoticeSet step,
  Stamp now, {
  required bool undo,
}) => undo
    ? Commands.clearSet(state, step.ex, step.i)
    : setEvents(
        state,
        prefs,
        step.ex,
        step.i,
        step.w,
        step.r,
        now,
        right: state.builtins.oneSided(step.ex.id) ? step.r : null,
      );

/// Shows the workout open in [state] on the phone's notification, with no
/// buttons while it is [idle].
Future<void> syncNotice(
  Alarms alarms,
  AppState state,
  Prefs prefs, {
  required bool idle,
}) => alarms.syncWorkout(
  state.active,
  noticeNext(state, prefs),
  idle ? null : noticeLog(state, prefs)?.button,
  idle ? null : noticeUndo(state, prefs)?.button,
);
