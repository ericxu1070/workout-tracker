/// What the log teaches about how the user trains (ADR 98): the weekdays
/// they lift on, how long each workout takes them, and how long they rest.
/// Everything is computed on the device from the log.
library;

import '../engine/cycle.dart';
import '../engine/program.dart';
import 'app_state.dart';
import 'commands.dart';
import 'events.dart';
import 'time.dart';

/// The weeks back [usualWeekdays] looks.
const usualWeeks = 4;

/// The weeks of [usualWeeks] a weekday needs a workout in to be usual.
const usualWeekMin = 2;

/// The share of the window's lifting days the usual weekdays must hold.
const usualShareMin = 0.75;

/// The sessions of one workout [usualMinutes] needs, and the most it reads.
const usualSessionsMin = 3;
const usualSessionsMax = 9;

/// The rests one key needs before it is learned, and the most it reads.
const usualRestsMin = 5;
const usualRestsMax = 30;

/// The longest rest a learned one may be, the Settings stepper's top.
const restMaxSec = 600;

/// The weekdays, 1 for Monday, the user lifted on in at least
/// [usualWeekMin] of the [usualWeeks] weeks before [today], [today]
/// included; empty when none, or when they hold less than [usualShareMin]
/// of those weeks' lifting days.
Set<int> usualWeekdays(AppState state, Day today) {
  final from = today.minusDays(usualWeeks * 7 - 1);
  final days = {
    for (final s in state.workouts)
      if (s.startedAt.toLocalDate() case final d
          when !d.isBefore(from) && !d.isAfter(today))
        d,
  };
  final weeks = <int, int>{};
  for (final d in days) {
    weeks[d.dayOfWeek] = (weeks[d.dayOfWeek] ?? 0) + 1;
  }
  final usual = {
    for (final MapEntry(:key, :value) in weeks.entries)
      if (value >= usualWeekMin) key,
  };
  final held = days.where((d) => usual.contains(d.dayOfWeek)).length;
  return held >= usualShareMin * days.length ? usual : const {};
}

/// The weekdays the next workouts fall on: the user's usual ones, else the
/// program's, else none.
Set<int> trainingWeekdays(AppState state, Day today) =>
    switch (usualWeekdays(state, today)) {
      final usual when usual.isNotEmpty => usual,
      _ => {...?state.program.weekdays},
    };

/// The day each of the next [n] workouts likely falls on, never before
/// today; a workout in progress is today's. On [trainingWeekdays] when
/// there are any, from today unless a workout was done today; else 7 /
/// [AppState.workoutsAWeek] days apart, rounded, counted on from the last
/// lifting day.
List<Day> likelyDays(AppState state, Day today, int n) {
  final last = [for (final s in state.workouts) s.startedAt.toLocalDate()]
      .fold<Day?>(null, (a, d) => a == null || d.isAfter(a) ? d : a);
  final weekdays = trainingWeekdays(state, today);
  if (weekdays.isNotEmpty) {
    final days = <Day>[if (state.active != null && n > 0) today];
    var d = state.active != null || last == today ? today.plusDays(1) : today;
    while (days.length < n) {
      if (weekdays.contains(d.dayOfWeek)) days.add(d);
      d = d.plusDays(1);
    }
    return days;
  }
  final gap = 7 / state.workoutsAWeek;
  var first = today;
  if (state.active == null && last != null) {
    final next = last.plusDays(gap.round());
    if (next.isAfter(today)) first = next;
  }
  return [for (var i = 0; i < n; i++) first.plusDays((i * gap).round())];
}

/// The seconds a finished workout took: its logged length, else the time
/// from its start to its last set; null when neither is known.
int? _seconds(SessionRecord s) {
  if (s.durationSec > 0) return s.durationSec;
  final last = s.setTimes.fold<Stamp?>(
    null,
    (a, t) => a == null || t.compareTo(a) > 0 ? t : a,
  );
  final span = last == null ? 0 : Stamp.secondsBetween(s.startedAt, last);
  return span > 0 ? span : null;
}

double _median(List<int> v) {
  final s = [...v]..sort();
  final n = s.length;
  return n.isOdd ? s[n ~/ 2].toDouble() : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

/// The median minutes of the last [usualSessionsMax] finished sessions of
/// [day] of the program [program], once there are [usualSessionsMin];
/// null before.
int? usualMinutes(AppState state, String program, String day) {
  final seconds = <int>[];
  for (final s in state.workouts.reversed) {
    if (s.program.id != program || s.day.id != day) continue;
    if (_seconds(s) case final sec?) seconds.add(sec);
    if (seconds.length == usualSessionsMax) break;
  }
  return seconds.length < usualSessionsMin
      ? null
      : (_median(seconds) / 60).round();
}

/// The key a custom-tier set's rest band goes by: its default rest
/// (`Wave.restSec`), 180, 120 or 90.
int restBand(int reps) => Wave.restSec(reps);

/// The shortest a learned rest may be: half the default it replaces, to
/// 15 s.
int restFloor(int defaultSec) => (defaultSec / 2 / 15).round() * 15;

/// What the user's rests teach: for each tier but custom, for each
/// custom-tier exercise and for each custom rep band, the median rest of
/// the last [usualRestsMax] second-or-later sets, less a set's work
/// (`Commands.topSetSec`), to 15 s and kept between [restFloor] and
/// [restMaxSec], once there are [usualRestsMin].
final class LearnedRests {
  const LearnedRests({
    this.tiers = const {},
    this.exercises = const {},
    this.bands = const {},
  });

  factory LearnedRests.of(AppState state) =>
      _learned[state] ??= LearnedRests._from(state);

  factory LearnedRests._from(AppState state) {
    final tiers = <Tier, List<int>>{};
    final exercises = <String, List<int>>{};
    final bands = <int, List<int>>{};
    void add<K>(Map<K, List<int>> to, K key, int sec) {
      final list = to.putIfAbsent(key, () => []);
      if (list.length < usualRestsMax) list.add(sec);
    }

    for (final s in state.sessions.reversed) {
      for (final x in s.sets.reversed) {
        final rest = x.restSec;
        final tier = Tier.of(x.tier);
        if (rest == null || x.setIndex < 2 || tier == null) continue;
        final sec = rest - Commands.topSetSec;
        if (tier == Tier.custom) {
          add(exercises, x.exercise, sec);
          add(bands, restBand(x.targetReps), sec);
        } else {
          add(tiers, tier, sec);
        }
      }
    }
    Map<K, int> learn<K>(Map<K, List<int>> from, int Function(K) fallback) => {
      for (final MapEntry(:key, :value) in from.entries)
        if (value.length >= usualRestsMin)
          key: ((_median(value) / 15).round() * 15).clamp(
            restFloor(fallback(key)),
            restMaxSec,
          ),
    };
    final custom = {
      for (final s in state.sessions)
        for (final x in s.sets)
          if (x.tier == Tier.custom.id) x.exercise: restBand(x.targetReps),
    };
    return LearnedRests(
      tiers: learn(tiers, (t) => t.defaultRestSec),
      exercises: learn(
        exercises,
        (e) => custom[e] ?? Tier.custom.defaultRestSec,
      ),
      bands: learn(bands, (b) => b),
    );
  }

  static final _learned = Expando<LearnedRests>();

  final Map<Tier, int> tiers;
  final Map<String, int> exercises;
  final Map<int, int> bands;
}

/// The rest each set gets: one set by hand in Settings ([byHand], keyed by
/// tier id or `custom_BAND`) wins; else the learned one; else the default.
/// A custom-tier set goes by its exercise before its rep band.
final class Rests {
  const Rests(this.learned, this.byHand);

  final LearnedRests learned;
  final int? Function(String key) byHand;

  static String bandKey(int band) => 'custom_$band';

  int tier(Tier t) => byHand(t.id) ?? learned.tiers[t] ?? t.defaultRestSec;

  int band(int band) => byHand(bandKey(band)) ?? learned.bands[band] ?? band;

  int custom(String exercise, int reps) {
    final b = restBand(reps);
    return byHand(bandKey(b)) ??
        learned.exercises[exercise] ??
        learned.bands[b] ??
        b;
  }

  Map<Tier, int> get targets => {for (final t in Tier.values) t: tier(t)};
}

/// Whether anything was trained on [day]: a workout or Quick log started,
/// a set logged (one-offs and top sets included), or cardio started or
/// logged.
bool trainedOn(AppState state, Day day) {
  bool on(Stamp t) => t.toLocalDate() == day;
  final a = state.active;
  return (a != null &&
          (on(a.startedAt) || a.sets.values.any((l) => on(l.ts)))) ||
      (state.cardioActive != null && on(state.cardioActive!.startedAt)) ||
      state.records.any((r) => on(r.startedAt) || r.setTimes.any(on)) ||
      state.cardio.values.any((c) => on(c.startedAt));
}

/// The length a top-sets session of [lines] likely took: the user's own
/// for its workout ([usualMinutes]) to 5 minutes, else
/// `Commands.topDurationSec`.
int topEstimateSec(AppState state, Iterable<SetLogged> lines) {
  final usual = activeUsualMinutes(state);
  if (usual == null) return Commands.topDurationSec(lines);
  const step = Commands.topDurationStepSec;
  return ((usual * 60 / step).round() * step).clamp(
    step,
    Commands.sessionDurationSec.last,
  );
}

/// [usualMinutes] for the workout in progress.
int? activeUsualMinutes(AppState state) => switch (state.active) {
  final a? => usualMinutes(state, a.program.id, a.day.id),
  null => null,
};
