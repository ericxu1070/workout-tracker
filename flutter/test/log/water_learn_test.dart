import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:test/test.dart';

final _today = Day(2030, 3, 14);

String _at(int daysAgo, int hour, int minute) => Stamp(
  _today.minusDays(daysAgo),
  hour * 3600 + minute * 60,
  -7 * 3600,
).format();

AppState _log(List<(String, int)> cups) {
  var state = AppState();
  for (final (i, (at, ml)) in cups.indexed) {
    state = state.apply(
      Entry(i + 1, Stamp.parse(at), WaterLogged(id: 'w$i', at: at, ml: ml)),
    );
  }
  return state;
}

void main() {
  group('usualCupMl', () {
    test('no water, or two cups, learn nothing', () {
      expect(WaterLog.usualCupMl(AppState(), _today), isNull);
      expect(
        WaterLog.usualCupMl(
          _log([(_at(0, 8, 0), 500), (_at(1, 8, 0), 500)]),
          _today,
        ),
        isNull,
      );
    });

    test('a week takes the commonest amount, pours aside', () {
      expect(
        WaterLog.usualCupMl(
          _log([
            for (var d = 0; d < 7; d++) ...[
              (_at(d, 8, 0), 500),
              (_at(d, 12, 0), 187 + d),
            ],
          ]),
          _today,
        ),
        500,
      );
    });

    test('a tie goes to the newest, and the amount lands on a stop', () {
      expect(
        WaterLog.usualCupMl(
          _log([
            (_at(3, 8, 0), 250),
            (_at(2, 8, 0), 330),
            (_at(1, 8, 0), 250),
            (_at(0, 8, 0), 330),
          ]),
          _today,
        ),
        350,
      );
    });

    test('only the 30 days to today count, and the stops hold at both '
        'ends', () {
      expect(
        WaterLog.usualCupMl(
          _log([
            for (var d = 31; d < 40; d++) (_at(d, 8, 0), 750),
            for (var d = 0; d < 3; d++) (_at(d, 8, 0), 60),
          ]),
          _today,
        ),
        100,
      );
      expect(
        WaterLog.usualCupMl(
          _log([for (var d = 0; d < 3; d++) (_at(d, 8, 0), 1500)]),
          _today,
        ),
        1000,
      );
    });
  });

  group('usualHours', () {
    test('no water, or two days of it, learn nothing', () {
      expect(WaterLog.usualHours(AppState(), _today), isNull);
      expect(
        WaterLog.usualHours(
          _log([
            for (final d in [1, 2]) ...[
              (_at(d, 7, 0), 250),
              (_at(d, 22, 0), 250),
            ],
          ]),
          _today,
        ),
        isNull,
      );
    });

    test('a day with one cup tells nothing, and today is left out', () {
      expect(
        WaterLog.usualHours(
          _log([
            for (final d in [1, 2]) ...[
              (_at(d, 7, 0), 250),
              (_at(d, 22, 0), 250),
            ],
            (_at(3, 9, 0), 250),
            (_at(0, 5, 0), 250),
            (_at(0, 23, 0), 250),
          ]),
          _today,
        ),
        isNull,
      );
    });

    test('a week takes the middle first and last cups, the hours rounded '
        'up', () {
      expect(
        WaterLog.usualHours(
          _log([
            for (var d = 1; d <= 7; d++) ...[
              (_at(d, 7, 20 + d), 250),
              (_at(d, 13, 0), 250),
              (_at(d, 21, d), 250),
            ],
          ]),
          _today,
        ),
        (wakeSec: 7 * 3600 + 24 * 60, hours: 14),
      );
    });

    test('irregular days, older than two weeks left out', () {
      expect(
        WaterLog.usualHours(
          _log([
            (_at(1, 10, 0), 250),
            (_at(1, 18, 0), 250),
            (_at(4, 6, 0), 250),
            (_at(4, 23, 0), 250),
            (_at(9, 9, 0), 250),
            (_at(9, 20, 0), 250),
            for (var d = 15; d < 20; d++) ...[
              (_at(d, 5, 0), 250),
              (_at(d, 23, 30), 250),
            ],
          ]),
          _today,
        ),
        (wakeSec: 9 * 3600, hours: 11),
      );
    });

    test('cups under two hours apart learn nothing', () {
      expect(
        WaterLog.usualHours(
          _log([
            for (var d = 1; d <= 5; d++) ...[
              (_at(d, 12, 0), 250),
              (_at(d, 13, 30), 250),
            ],
          ]),
          _today,
        ),
        isNull,
      );
    });
  });

  group('paceHours', () {
    final week = _log([
      for (var d = 1; d <= 5; d++) ...[
        (_at(d, 8, 0), 250),
        (_at(d, 20, 0), 250),
      ],
    ]);

    test('nothing learned keeps 14 hours from the wake time', () {
      expect(WaterLog.paceHours(AppState(), _today, wakeSec: 6 * 3600), (
        wakeSec: 6 * 3600,
        hours: 14,
      ));
    });

    test('the learned hours, then each end set by hand', () {
      expect(WaterLog.paceHours(week, _today, wakeSec: 6 * 3600), (
        wakeSec: 8 * 3600,
        hours: 12,
      ));
      expect(
        WaterLog.paceHours(week, _today, wakeSec: 6 * 3600, fromMin: 9 * 60),
        (wakeSec: 9 * 3600, hours: 11),
      );
      expect(
        WaterLog.paceHours(
          week,
          _today,
          wakeSec: 6 * 3600,
          untilMin: 22 * 60 + 30,
        ),
        (wakeSec: 8 * 3600, hours: 15),
      );
    });

    test('an end past midnight wraps, and the same time twice keeps two '
        'hours', () {
      expect(
        WaterLog.paceHours(
          AppState(),
          _today,
          wakeSec: 0,
          fromMin: 10 * 60,
          untilMin: 60,
        ),
        (wakeSec: 10 * 3600, hours: 15),
      );
      expect(
        WaterLog.paceHours(
          AppState(),
          _today,
          wakeSec: 0,
          fromMin: 10 * 60,
          untilMin: 10 * 60,
        ),
        (wakeSec: 10 * 3600, hours: 2),
      );
    });
  });
}
