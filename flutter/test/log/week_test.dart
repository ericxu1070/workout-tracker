import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/week.dart';

import '../history/fixtures.dart';

void main() {
  test('a week still open compares with the same days of the week before', () {
    final monday = now.date.monday;
    final s = recorder().state;
    final whole = s.week(monday);
    for (var days = 1; days <= 7; days++) {
      final w = s.week(monday, daysBefore: days);
      expect(w.gymSec, whole.gymSec);
      expect(
        w.prevGymSec,
        s.records
            .where(
              (r) => r.startedAt.toLocalDate().monday == monday.minusDays(7),
            )
            .where((r) => r.startedAt.toLocalDate().dayOfWeek <= days)
            .fold(0, (n, r) => n + r.durationSec),
        reason: '$days days',
      );
    }
    expect(s.week(monday, daysBefore: 7).prevGymSec, whole.prevGymSec);
    expect(
      s.week(monday, daysBefore: 1).prevGymSec,
      lessThan(whole.prevGymSec),
    );
  });
}
