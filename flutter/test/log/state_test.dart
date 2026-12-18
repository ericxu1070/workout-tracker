import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/cardio_kcal.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/standing.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/remind/habit.dart';

import '../engine/cases.dart';
import '../remind/habit_test.dart' show kotlinKinds;

String _two(int n) => n.toString().padLeft(2, '0');

String _hhmm(LocalTime t) => '${_two(t.hour)}:${_two(t.minute)}';

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

DateTime _date(Day d) => DateTime.utc(d.year, d.month, d.day);

List<T> _each<T>(Object? xs, T Function(Object?) f) => [
  for (final x in xs as List<Object?>) f(x),
];

Map<String, Object?> _ema(WeekdayEma e) => {
  'mean': e.mean,
  'n': e.n,
  'allMean': e.allMean,
  'allN': e.allN,
};

Map<String, Object?> _tracker(MealTracker t) => {
  'slots': {
    for (final d in t.slots.keys.toList()..sort())
      '$d': [
        for (final s in t.slots[d]!) [s.mean, s.n, _day(s.lastDate)],
      ],
  },
  'totalCount': t.totalCount,
};

Map<String, Object?> _habits(
  AppState state,
  HabitModel model,
  List<Day> days,
  OffsetOf offsetOf,
) => {
  'weighIn': _ema(model.weighIn),
  'stretch': _ema(model.stretch),
  'meals': _tracker(model.meals),
  'count': [for (final k in kotlinKinds) model.count(k)],
  'predict': [
    for (final d in days)
      [
        for (final k in kotlinKinds)
          [for (final t in model.predict(k, _date(d))) _hhmm(t)],
      ],
  ],
  'hasStretch': [for (final d in days) state.hasStretch(d, offsetOf)],
  'wake': [for (final d in days) _hhmm(model.predictedWakeTime(d))],
};

Map<String, Object?> _water(
  Input i,
  AppState state,
  HabitModel model,
  List<Day> days,
  int lineCount,
) {
  final overrides = (i['overrides'] as List<Object?>).cast<int?>();
  return {
    'recommended': [for (final d in days) WaterLog.recommendedMlOn(state, d)],
    'goal': [
      for (final (n, d) in days.indexed)
        WaterLog.goalMl(state, d, overrides[n]),
    ],
    'entries': [
      for (final d in days)
        [for (final w in WaterLog.entriesForDay(state, d)) w.id],
    ],
    'all': [for (final w in WaterLog.entriesForDay(state)) w.id],
    'total': [for (final d in days) WaterLog.totalMlForDay(state, d)],
    'log': [
      for (final [ml, at, id] in _each(i['logs'], (l) => l as List<Object?>))
        [
          for (final e in WaterLog.logWater(
            state,
            ml as int,
            Stamp.parse(at as String),
            id as String?,
          ))
            switch (e) {
              WaterLogged(:final id, :final at, :final ml) => [id, at, ml],
              _ => e.kind,
            },
        ],
    ],
    'remind': [
      for (final [now, last] in _each(i['reminds'], (l) => l as List<Object?>))
        () {
          final at = Stamp.parse(now as String);
          final wake = model.predictedWakeTime(at.toLocalDate());
          return WaterLog.shouldRemindAt(
            state,
            at,
            wakeSec: wake.hour * 3600 + wake.minute * 60,
            lastRemindedAt: last == null ? null : Stamp.parse(last as String),
          );
        }(),
    ],
    'formatVolume': WaterLog.formatVolume(lineCount),
  };
}

Map<String, Object?> _body(Input i, AppState state) {
  final daily = state.dailyBodyWeight();
  final [from, to] = _each(i['week'], (d) => Day.parse(d as String));
  return {
    'peer': [
      for (final [female, year, today] in _each(
        i['peers'],
        (p) => p as List<Object?>,
      ))
        switch (state.peer(
          female as bool,
          year as int?,
          Day.parse(today as String),
        )) {
          final p? => {'female': p.female, 'bodyKg': p.bodyKg, 'age': p.age},
          null => null,
        },
    ],
    'kcal': [
      for (final MapEntry(key: id, value: c) in state.cardio.entries)
        [id, c.kcal(daily)],
    ],
    'kcalText': cardioKcalText(state.cardio.values, daily),
    'kcalTextWeek': cardioKcalText(
      state.cardio.values.where((c) {
        final d = c.startedAt.toLocalDate();
        return d.compareTo(from) >= 0 && d.compareTo(to) <= 0;
      }),
      daily,
    ),
  };
}

Object? _state(Input i) {
  final lines = (i['lines'] as List<Object?>).cast<String>();
  final state = AppState.fold([for (final l in lines) ?LogCodec.decode(l)]);
  final offsets = (i['offsets'] as Map<String, Object?>).cast<String, int>();
  int offsetOf(int s) => offsets['$s'] ?? (throw StateError('no offset at $s'));
  final days = _each(i['days'], (d) => Day.parse(d as String));
  final model = rebuildHabits(
    state,
    _each(i['meals'], (m) => Stamp.parse(m as String)),
    offsetOf,
  );
  return {
    'habits': _habits(state, model, days, offsetOf),
    'water': _water(i, state, model, days, lines.length),
    'body': _body(i, state),
  };
}

void main() => replay('state', 0, _state);
