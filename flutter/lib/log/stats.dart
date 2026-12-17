import '../engine/strength.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'builtins.dart';
import 'events.dart';
import 'kotlin.dart';
import 'exact.dart';
import 'load.dart';
import 'time.dart';

int epley(double load, int reps) {
  if (reps <= 0 || load <= 0.0) return 0;
  if (reps == 1 || !load.isFinite) return roundToInt(load);
  final r = reps < e1rmMaxReps ? reps : e1rmMaxReps;
  return (Exact.of(load) * Exact.int(30 + r) / Exact.int(30)).round();
}

int epleyInt(int weight, int reps) => epley(weight.toDouble(), reps);

double epleyLoad(int e1rm, int reps) {
  if (reps <= 1) return e1rm.toDouble();
  final r = reps < e1rmMaxReps ? reps : e1rmMaxReps;
  return (Exact.int(30 * e1rm) / Exact.int(30 + r)).toDouble();
}

final class SessionBest {
  const SessionBest(
    this.at,
    this.topWeight,
    this.topReps,
    this.e1rm, {
    this.topOnly = false,
    this.left,
    this.right,
    this.hold = false,
    this.added,
  });

  final Stamp at;
  final int topWeight;
  final int topReps;
  final int e1rm;
  final bool topOnly;
  final int? left;
  final int? right;
  final bool hold;

  /// A bodyweight move's top set's load beyond the body, in whole lb
  /// (negative when assisted); null for any other move.
  final int? added;

  String get reps => repsText(topReps, left, right, hold);

  SessionBest copyWith({int? e1rm, int? topWeight, int? topReps, int? added}) =>
      SessionBest(
        at,
        topWeight ?? this.topWeight,
        topReps ?? this.topReps,
        e1rm ?? this.e1rm,
        topOnly: topOnly,
        left: left,
        right: right,
        hold: hold,
        added: added ?? this.added,
      );
}

SessionBest? holdBest(Stamp at, List<SetLogged> sets) {
  final h = longestHold(sets);
  if (h == null) return null;
  return SessionBest(
    at,
    h.weight,
    h.seconds!,
    0,
    topOnly: sets.every((s) => s.sets != null),
    left: h.left,
    right: h.right,
    hold: true,
  );
}

String repsText(int reps, int? left, int? right, [bool hold = false]) {
  final s = hold ? ' s' : '';
  return left != null && right != null ? '$left$s L, $right$s R' : '$reps$s';
}

extension SetStats on SetLogged {
  String get reps => repsText(count, left, right, seconds != null);

  int get count => seconds ?? actualReps;

  bool get short => count < (targetSeconds ?? targetReps);

  bool get done => count > 0;

  int? estimate(
    Builtins builtins,
    Map<String, ExerciseMeta> meta,
    double? dayBodyWeight,
  ) {
    final l = load(builtins, meta, dayBodyWeight);
    return l == null ? null : epley(l, actualReps);
  }

  SetLogged asHold(Builtins builtins) =>
      seconds != null || !builtins.hold(exercise)
      ? this
      : copyWith(
          seconds: actualReps,
          targetSeconds: targetReps,
          actualReps: 0,
          targetReps: 0,
        );
}

SetLogged? longestHold(List<SetLogged> sets) => maxWithOrNull([
  for (final s in sets)
    if ((s.seconds ?? 0) > 0) s,
], compareBy<SetLogged>([(s) => s.seconds, (s) => s.weight]));

bool holdRecord(List<SetLogged> earlier, int weight, int seconds) {
  final held = [
    for (final s in earlier)
      if ((s.seconds ?? 0) > 0) s,
  ];
  return seconds > 0 &&
      held.isNotEmpty &&
      !held.any((s) => s.weight >= weight && s.seconds! >= seconds);
}

List<(SetLogged, double)> _loaded(
  Iterable<SetLogged> sets,
  Builtins builtins,
  Map<String, ExerciseMeta> meta,
  double? dayBodyWeight,
) => [
  for (final s in sets)
    if (s.actualReps > 0)
      if (s.load(builtins, meta, dayBodyWeight) case final l?) (s, l),
];

int _byLoadThenReps((SetLogged, double) a, (SetLogged, double) b) {
  final c = a.$2.compareTo(b.$2);
  return c != 0 ? c : a.$1.actualReps.compareTo(b.$1.actualReps);
}

SessionBest? best(
  Stamp at,
  List<SetLogged> sets,
  Builtins builtins,
  Map<String, ExerciseMeta> meta,
  double? dayBodyWeight,
) {
  final done = _loaded(sets, builtins, meta, dayBodyWeight);
  final top = maxWithOrNull(done, _byLoadThenReps);
  if (top == null) return null;
  var e1rm = epley(done.first.$2, done.first.$1.actualReps);
  for (final (s, l) in done.skip(1)) {
    final e = epley(l, s.actualReps);
    if (e > e1rm) e1rm = e;
  }
  return SessionBest(
    at,
    roundToInt(top.$2),
    top.$1.actualReps,
    e1rm,
    topOnly: done.every((d) => d.$1.sets != null),
    left: top.$1.left,
    right: top.$1.right,
    added: _added(top.$1, builtins, meta[top.$1.exercise]),
  );
}

int? _added(SetLogged s, Builtins builtins, ExerciseMeta? meta) {
  if (builtins.factor(s.exercise, meta) == null) return null;
  final a = s.addedLb ?? s.weight.toDouble();
  return roundToInt(isAssisted(s.exercise, meta) ? -a.abs() : a);
}

const recentDays = 14;

List<SessionBest> recentBests(List<SessionBest> bests) => [
  for (var i = 0; i < bests.length; i++) _raised(bests, i),
];

SessionBest _raised(List<SessionBest> bests, int i) {
  final window = _recentWindow(bests, i);
  final top = maxWithOrNull(
    window,
    compareBy<SessionBest>([(b) => b.topWeight, (b) => b.topReps]),
  )!;
  var e1rm = window.first.e1rm;
  for (final b in window.skip(1)) {
    if (b.e1rm > e1rm) e1rm = b.e1rm;
  }
  return bests[i].copyWith(
    e1rm: e1rm,
    topWeight: top.topWeight,
    topReps: top.topReps,
    added: top.added,
  );
}

List<SessionBest> _recentWindow(List<SessionBest> bests, int i) {
  final from = bests[i].at.minusDays(recentDays);
  return [
    for (var k = 0; k <= i; k++)
      if (k >= i - 1 || !bests[k].at.isBefore(from)) bests[k],
  ];
}

final class NamedSet {
  const NamedSet(this.at, this.lb, this.reps, {this.left, this.right});

  final Stamp at;
  final int lb;
  final int reps;
  final int? left;
  final int? right;

  String get text => repsText(reps, left, right);
}

final class ExerciseLog {
  ExerciseLog(this.id, this.sessions, this.builtins, this.meta, this.daily)
    : bests = [
        for (final (s, sets) in sessions)
          ?best(
            s.startedAt,
            sets,
            builtins,
            meta,
            daily.inEffect(s.startedAt.toLocalDate()),
          ),
      ];

  final String id;
  final List<(SessionRecord, List<SetLogged>)> sessions;
  final Builtins builtins;
  final Map<String, ExerciseMeta> meta;
  final DayValues daily;
  final List<SessionBest> bests;

  (SessionRecord, List<SetLogged>) get last => sessions.last;

  List<SessionBest> holds() => [
    for (final (s, sets) in sessions) ?holdBest(s.startedAt, sets),
  ];

  NamedSet? recentBestSet() {
    if (bests.isEmpty) return null;
    final e1rm = recentBests(bests).last.e1rm;
    SessionBest? top;
    for (final b in _recentWindow(bests, bests.length - 1)) {
      if (b.e1rm == e1rm) top = b;
    }
    if (top == null) return null;
    final at = top.at;
    final sets = [
      for (final (s, xs) in sessions)
        if (s.startedAt == at) ...xs,
    ];
    final bw = daily.inEffect(at.toLocalDate());
    final pick = maxWithOrNull([
      for (final d in _loaded(sets, builtins, meta, bw))
        if (epley(d.$2, d.$1.actualReps) == top.e1rm) d,
    ], _byLoadThenReps);
    if (pick == null) return null;
    return NamedSet(
      at,
      roundToInt(pick.$2),
      pick.$1.actualReps,
      left: pick.$1.left,
      right: pick.$1.right,
    );
  }
}

extension Stats on AppState {
  List<ExerciseLog> exerciseLogs() {
    final daily = dailyBodyWeight();
    final all = records;
    final ids = <String>{
      for (final s in all)
        for (final x in s.sets) x.exercise,
    };
    return sortedByDescending([
      for (final id in ids)
        ExerciseLog(
          id,
          [
            for (final s in all)
              if ([
                    for (final x in s.sets)
                      if (x.exercise == id) x,
                  ]
                  case final sets when sets.isNotEmpty)
                (s, sets),
          ],
          builtins,
          exerciseMeta,
          daily,
        ),
    ], (l) => l.last.$1.startedAt);
  }

  int? pastBest(String exercise) {
    final daily = dailyBodyWeight();
    int? most;
    for (final s in records) {
      for (final x in s.sets) {
        if (x.exercise != exercise || x.actualReps <= 0) continue;
        final e = x.estimate(
          builtins,
          exerciseMeta,
          daily.inEffect(s.startedAt.toLocalDate()),
        );
        if (e != null && (most == null || e > most)) most = e;
      }
    }
    return most;
  }
}

int? bestSoFar(
  int? past,
  Map<SetKey, LoggedSet> sets,
  String exercise,
  SetKey except,
  Builtins builtins,
  Map<String, ExerciseMeta> meta,
  double? dayBodyWeight,
) {
  int? most;
  for (final e in sets.entries) {
    if (e.key == except) continue;
    final x = e.value.event;
    if (x.exercise != exercise || x.actualReps <= 0) continue;
    final v = x.estimate(builtins, meta, dayBodyWeight);
    if (v != null && (most == null || v > most)) most = v;
  }
  if (past != null && (most == null || past > most)) most = past;
  return most;
}

bool isRecord(int? best, double? load, int reps) =>
    best != null && load != null && reps > 0 && epley(load, reps) > best;
