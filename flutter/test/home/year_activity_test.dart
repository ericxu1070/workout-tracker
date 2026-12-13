import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/week_numbers.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

var _seq = 0;

String _line(String ts, String type, String fields) =>
    '{"v":2,"seq":${++_seq},"ts":"$ts","type":"$type",$fields}';

/// A finished workout started at [ts] with [sets] done squat sets, one line
/// each, and one set left undone.
List<String> _workout(String id, String ts, int sets, {int? grouped}) => [
  _line(ts, 'session_start', '"session_id":"$id","program":"gzclp","day":"A1"'),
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
        '"duration_sec":3600',
  ),
];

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

  test('counts done sets by the day the workout started, grouped sets and '
      'one-off sets included', () {
    final state = _fold([
      ..._workout('a', '2030-03-11T18:00:00-08:00', 2),
      ..._workout('b', '2030-03-13T23:30:00-08:00', 1, grouped: 3),
      _line(
        '2030-03-13T08:00:00-08:00',
        'one_off',
        '"id":"o1","exercise":"curl","set_index":1,"actual_reps":10,'
            '"weight":30',
      ),
      _line(
        '2030-03-13T08:05:00-08:00',
        'one_off',
        '"id":"o1","exercise":"curl","set_index":2,"actual_reps":10,'
            '"weight":30',
      ),
      ..._workout('c', '2029-06-02T09:00:00-07:00', 4),
    ]);
    final sets = state.dailySets();
    expect(sets, {
      Day(2030, 3, 11): 2,
      Day(2030, 3, 13): 5,
      Day(2029, 6, 2): 4,
    });
    expect({
      for (var r = 0; r < 7; r++)
        if ((sets[yearDay(thursday, yearWeeks - 1, r)] ?? 0) > 0)
          yearDay(thursday, yearWeeks - 1, r),
    }, state.weekNumbers(thursday).days);
  });

  test('a day is its workout\'s own local date across a clock change', () {
    final state = _fold([
      ..._workout('pst', '2030-03-09T23:30:00-08:00', 1),
      ..._workout('pdt', '2030-03-10T23:30:00-07:00', 2),
      ..._workout('back', '2029-11-04T00:30:00-08:00', 3),
    ]);
    final sets = state.dailySets();
    expect(sets[Day(2030, 3, 9)], 1);
    expect(sets[Day(2030, 3, 10)], 2);
    expect(sets[Day(2029, 11, 4)], 3);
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
    expect(AppState().dailySets(), isEmpty);
    expect(yearStep(0), 0);
  });

  test('a day fills in four steps by its sets', () {
    expect(
      [
        for (final n in [0, 1, 5, 6, 11, 12, 17, 18, 40]) yearStep(n),
      ],
      [0, 1, 1, 2, 2, 3, 3, 4, 4],
    );
  });
}
