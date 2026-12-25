import 'package:repsilon/remind/habit.dart';

import '../engine/cases.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _hhmm(LocalTime t) => '${_two(t.hour)}:${_two(t.minute)}';

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

DateTime _date(Object? s) {
  final [y, m, d] = (s as String).split('-').map(int.parse).toList();
  return DateTime.utc(y, m, d);
}

Zoned _zoned(Object? s) {
  final stamp = s as String;
  final at = DateTime.parse(stamp);
  if (stamp.endsWith('Z')) return (at: at, offset: Duration.zero);
  final sign = stamp[stamp.length - 6] == '-' ? -1 : 1;
  final [h, m] = stamp
      .substring(stamp.length - 5)
      .split(':')
      .map(int.parse)
      .toList();
  return (at: at, offset: Duration(minutes: sign * (h * 60 + m)));
}

List<DateTime> _dates(Input i) => [
  for (final d in i['predict'] as List<Object?>)
    _date(i['from']).add(Duration(days: d as int)),
];

List<T> _each<T>(Object? xs, T Function(Object?) f) => [
  for (final x in xs as List<Object?>) f(x),
];

const _weekdays = [1, 2, 3, 4, 5, 6, 7];

/// The reminder kinds the Kotlin app has, in its order.
const kotlinKinds = [
  HabitKind.weighIn,
  HabitKind.meal,
  HabitKind.stretch,
  HabitKind.water,
];

Map<String, Object?> _state(WeekdayEma e) => {
  'mean': e.mean,
  'n': e.n,
  'allMean': e.allMean,
};

Map<String, Object?> _ema(WeekdayEma e) => {
  ..._state(e),
  'allN': e.allN,
  'predict': [for (final d in _weekdays) e.predictMinutes(d)],
  'times': [
    for (final d in _weekdays)
      if (e.predictTime(d) case final t?) _hhmm(t) else null,
  ],
};

Map<String, Object?> _tracker(MealTracker t) => {
  'slots': {
    for (final MapEntry(key: d, value: slots) in t.slots.entries)
      '$d': [
        for (final s in slots) [s.mean, s.n, _day(s.lastDate)],
      ],
  },
  'totalCount': t.totalCount,
};

void main() {
  replay(
    'minutes_from_4am',
    0,
    (i) => timeToMinutesFrom4am((
      hour: i['hour'] as int,
      minute: i['minute'] as int,
    )),
  );

  replay('minutes_to_time', 0, (i) {
    try {
      return _hhmm(minutesFrom4amToTime(num_(i['minutes'])));
    } on ArgumentError {
      return 'throws';
    }
  });

  replay(
    'logical_date',
    0,
    (i) => _day(logicalDateOf(DateTime.parse('${i['at']}Z'))),
  );

  replay(
    'weekday_ema',
    0,
    (i) => _ema(
      (i['events'] as List<Object?>).fold(WeekdayEma(), (e, x) {
        final [d, m] = x as List<Object?>;
        return e.update(d as int, num_(m));
      }),
    ),
  );

  replay('meal_tracker', 0, (i) {
    final t = (i['events'] as List<Object?>).fold(
      const MealTracker(),
      (acc, e) => switch (e) {
        String _ => acc.addMealAt(localOf(_zoned(e))),
        [final d, final m] => acc.addMeal(_date(d), num_(m)),
        _ => throw ArgumentError.value(e),
      },
    );
    return {
      ..._tracker(t),
      'predict': [for (final d in _dates(i)) t.predict(d).map(_hhmm).toList()],
    };
  });

  replay('habit_model', 0, (i) {
    final model = HabitModel.of(
      weighIns: _each(i['weighIns'], _zoned),
      stretches: _each(i['stretches'], _zoned),
      meals: _each(i['meals'], _zoned),
    );
    return {
      'weighIn': _state(model.weighIn),
      'stretch': _state(model.stretch),
      'meals': _tracker(model.meals),
      'count': [for (final k in kotlinKinds) model.count(k)],
      'predict': [
        for (final d in _dates(i))
          [
            for (final k in kotlinKinds)
              [for (final t in model.predict(k, d)) _hhmm(t)],
          ],
      ],
    };
  });
}
