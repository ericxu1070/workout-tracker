import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/day_mix.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/theme.dart';

var _seq = 0;

String _line(String ts, String type, String fields) =>
    '{"v":2,"seq":${++_seq},"ts":"$ts","type":"$type",$fields}';

/// A finished workout started at [ts] with [sets] done squat sets, one line
/// each, and one set left undone.
List<String> _workout(
  String id,
  String ts,
  int sets, {
  int? grouped,
  int durationSec = 3600,
  String? mode,
}) => [
  _line(
    ts,
    'session_start',
    '"session_id":"$id","program":"gzclp","day":"A1"'
        '${mode == null ? '' : ',"mode":"$mode"'}',
  ),
  for (var i = 0; i < sets; i++)
    _line(
      ts,
      'set',
      '"session_id":"$id","exercise":"squat","tier":"t1","stage":"5x3",'
          '"set_index":$i,"target_reps":3,"actual_reps":3,'
          '"target_weight":200,"weight":200,"amrap":false'
          '${grouped == null ? '' : ',"sets":$grouped'}',
    ),
  _line(
    ts,
    'set',
    '"session_id":"$id","exercise":"squat","tier":"t1","stage":"5x3",'
        '"set_index":$sets,"target_reps":3,"actual_reps":0,'
        '"target_weight":200,"weight":200,"amrap":false',
  ),
  _line(
    ts,
    'session_end',
    '"session_id":"$id","program":"gzclp","day":"A1","started_at":"$ts",'
        '"duration_sec":$durationSec',
  ),
];

String _stretch(String id, String at, int sec) => _line(
  at,
  'stretch',
  '"id":"$id","at":"$at","routine":"after_workout","duration_sec":$sec,'
      '"moves":[]',
);

String _cardio(String id, String start, int sec) => _line(
  start,
  'cardio',
  '"entry_id":"$id","activity":"running","name":"Running",'
      '"started_at":"$start","duration_sec":$sec',
);

/// Each day's minutes in [view] at [now].
Map<Day, int> _minutes(AppState s, YearView view, Stamp now) => {
  for (final MapEntry(key: d, value: v) in s.dailySeconds(now).entries)
    if (view.minutes(v) case final m when m > 0) d: m,
};

final _noon = Stamp.parse('2030-03-14T12:00:00-08:00');

AppState _fold(List<String> lines) =>
    AppState.fold([for (final l in lines) ?LogCodec.decode(l)]);

void main() {
  final thursday = Day(2030, 3, 14);

  test('a column is a week from Monday to Sunday, the last one this week', () {
    expect(yearStart(thursday), Day(2029, 3, 12));
    expect(yearStart(thursday).dayOfWeek, 1);
    expect(yearDay(thursday, yearWeeks - 1, 0), Day(2030, 3, 11));
    expect(yearDay(thursday, yearWeeks - 1, 3), thursday);
    expect(yearDay(thursday, yearWeeks - 1, 6), Day(2030, 3, 17));
    expect(yearDay(thursday, 1, 0), Day(2029, 3, 19));
    final sunday = Day(2030, 3, 17);
    expect(yearDay(sunday, yearWeeks - 1, 6), sunday);
    final monday = Day(2030, 3, 18);
    expect(yearDay(monday, yearWeeks - 1, 0), monday);
    expect(yearStart(monday), Day(2029, 3, 19));
  });

  test('a workout counts from its start to its end on the day it started, '
      'across midnight too, and two on one day add up', () {
    final state = _fold([
      ..._workout('a', '2030-03-11T18:00:00-08:00', 2, durationSec: 2700),
      ..._workout('b', '2030-03-11T20:00:00-08:00', 1, durationSec: 1500),
      ..._workout('c', '2030-03-12T23:30:00-08:00', 1, durationSec: 5400),
    ]);
    expect(_minutes(state, YearView.lifting, _noon), {
      Day(2030, 3, 11): 70,
      Day(2030, 3, 12): 90,
    });
  });

  test('an open workout counts until now', () {
    final state = _fold([
      _line(
        '2030-03-14T11:15:00-08:00',
        'session_start',
        '"session_id":"o","program":"gzclp","day":"A1"',
      ),
    ]);
    expect(_minutes(state, YearView.lifting, _noon), {Day(2030, 3, 14): 45});
    final late = Stamp.parse('2030-03-15T00:30:00-08:00');
    expect(_minutes(state, YearView.lifting, late), {
      Day(2030, 3, 14): 13 * 60 + 15,
    });
  });

  test('a workout without a clock counts minutesPerSet for each done set, '
      'grouped sets and one-off sets included', () {
    final state = _fold([
      ..._workout(
        't',
        '2030-03-13T18:00:00-08:00',
        1,
        grouped: 3,
        mode: 'top',
        durationSec: 9000,
      ),
      _line(
        '2030-03-13T08:00:00-08:00',
        'one_off',
        '"id":"o1","exercise":"curl","set_index":1,"actual_reps":10,'
            '"weight":30',
      ),
      _line(
        '2030-03-13T08:00:00-08:00',
        'one_off',
        '"id":"o1","exercise":"curl","set_index":2,"actual_reps":10,'
            '"weight":30',
      ),
      _line(
        '2030-03-14T09:00:00-08:00',
        'session_start',
        '"session_id":"q","program":"gzclp","day":"A1","mode":"top"',
      ),
      _line(
        '2030-03-14T09:00:00-08:00',
        'set',
        '"session_id":"q","exercise":"squat","tier":"t1","stage":"5x3",'
            '"set_index":0,"target_reps":3,"actual_reps":3,'
            '"target_weight":200,"weight":200,"amrap":false,"sets":2',
      ),
    ]);
    expect(_minutes(state, YearView.lifting, _noon), {
      Day(2030, 3, 13): 5 * minutesPerSet,
      Day(2030, 3, 14): 2 * minutesPerSet,
    });
  });

  test('stretching counts its routine\'s duration on the day it began', () {
    final state = _fold([
      _stretch('s1', '2030-03-12T21:10:00-08:00', 600),
      _stretch('s2', '2030-03-12T07:20:00-08:00', 1200),
      _stretch('s3', '2030-03-14T00:10:00-08:00', 1500),
      _stretch('s4', '2030-03-11T08:00:30-08:00', 30),
    ]);
    expect(_minutes(state, YearView.stretching, _noon), {
      Day(2030, 3, 11): 1,
      Day(2030, 3, 12): 30,
      Day(2030, 3, 13): 25,
    });
  });

  test('cardio counts its activity\'s duration on the day it began, the '
      'one under way until now', () {
    final state = _fold([
      _cardio('c1', '2030-03-09T09:00:00-08:00', 1800),
      _cardio('c2', '2030-03-09T17:00:00-08:00', 2400),
      _cardio('c3', '2030-03-10T23:40:00-08:00', 3000),
      _line(
        '2030-03-14T11:40:00-08:00',
        'cardio_start',
        '"entry_id":"c4","activity":"running","name":"Running"',
      ),
    ]);
    expect(_minutes(state, YearView.cardio, _noon), {
      Day(2030, 3, 9): 70,
      Day(2030, 3, 10): 50,
      Day(2030, 3, 14): 20,
    });
  });

  test('All adds up a day\'s lifting, stretching and cardio', () {
    final state = _fold([
      ..._workout('a', '2030-03-11T18:00:00-08:00', 2, durationSec: 2700),
      _stretch('s1', '2030-03-11T19:10:00-08:00', 600),
      _cardio('c1', '2030-03-11T07:00:00-08:00', 1200),
      _cardio('c2', '2030-03-12T07:00:00-08:00', 1200),
    ]);
    expect(_minutes(state, YearView.all, _noon), {
      Day(2030, 3, 11): 75,
      Day(2030, 3, 12): 20,
    });
    expect(_minutes(state, YearView.stretching, _noon), {Day(2030, 3, 11): 10});
  });

  test('a day is its workout\'s own local date across a clock change', () {
    final state = _fold([
      ..._workout('pst', '2030-03-09T23:30:00-08:00', 1, durationSec: 60),
      ..._workout('pdt', '2030-03-10T23:30:00-07:00', 2, durationSec: 120),
      ..._workout('back', '2029-11-04T00:30:00-08:00', 3, durationSec: 180),
    ]);
    final minutes = _minutes(state, YearView.lifting, _noon);
    expect(minutes[Day(2030, 3, 9)], 1);
    expect(minutes[Day(2030, 3, 10)], 2);
    expect(minutes[Day(2029, 11, 4)], 3);
    expect(yearDay(thursday, yearWeeks - 2, 6), Day(2030, 3, 10));
    expect(yearDay(thursday, yearWeeks - 2, 5), Day(2030, 3, 9));
    final fallBack = Day(2029, 11, 4);
    final column = (fallBack.epochDay - yearStart(thursday).epochDay) ~/ 7;
    expect(yearDay(thursday, column, 6), fallBack);
  });

  test('a month is labelled over the first column whose Monday is in it', () {
    expect(monthLabels(thursday), [
      (0, 3),
      (3, 4),
      (8, 5),
      (12, 6),
      (16, 7),
      (21, 8),
      (25, 9),
      (29, 10),
      (34, 11),
      (38, 12),
      (43, 1),
      (47, 2),
      (51, 3),
    ]);
    for (final (c, m) in monthLabels(thursday)) {
      expect(yearDay(thursday, c, 0).month, m);
      if (c > 0) expect(yearDay(thursday, c - 1, 0).month, isNot(m));
    }
    final april = Day(2030, 4, 3);
    expect(monthLabels(april).last, (yearWeeks - 1, 4));
  });

  test('the first column\'s month is dropped when the next label is closer '
      'than labelGap', () {
    final today = Day(2030, 1, 9);
    expect(yearStart(today), Day(2029, 1, 8));
    expect(monthLabels(today).first, (0, 1));
    final tight = Day(2030, 3, 27);
    expect(yearDay(tight, 0, 0), Day(2029, 3, 26));
    expect(monthLabels(tight).first, (1, 4));
    expect(monthLabels(tight).every((l) => l.$1 >= 1), isTrue);
  });

  test(
    'a year of 53 weeks fits whole: 2026 from its first Monday to today',
    () {
      final today = Day(2026, 12, 31);
      expect(yearStart(today), Day(2025, 12, 29));
      expect(yearDay(today, 0, 3), Day(2026, 1, 1));
      expect(yearDay(today, yearWeeks - 1, 3), today);
      expect(monthLabels(today).first, (1, 1));
      expect(monthLabels(today).last, (49, 12));
      expect(monthLabels(today), hasLength(12));
    },
  );

  test('an empty log fills no day', () {
    expect(AppState().dailySeconds(_noon), isEmpty);
    expect(yearStep(0), 0);
  });

  test('a day\'s shade steps at 15, 30, 60 and 90 minutes', () {
    expect(
      [
        for (final n in [0, 1, 14, 15, 29, 30, 59, 60, 89, 90, 240])
          yearStep(n),
      ],
      [0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5],
    );
    expect(yearStep(1 << 20), yearShadeCount);
  });

  test('a view\'s minutes round to the nearest, with any time at least 1', () {
    expect(
      [
        for (final sec in [0, 1, 89, 90, 2699, 2700])
          YearView.stretching.minutes({Kind.stretch: sec}),
      ],
      [0, 1, 1, 2, 45, 45],
    );
    expect(YearView.cardio.minutes({Kind.stretch: 600}), 0);
    expect(YearView.all.minutes(null), 0);
  });
}
