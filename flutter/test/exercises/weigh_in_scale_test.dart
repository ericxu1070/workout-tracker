import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/exercises/weigh_in.dart';

final today = Day(2030, 3, 11);

BodyWeight weighed(int daysAgo, double lb) =>
    BodyWeight('w', Stamp(today.minusDays(daysAgo), 7 * 3600, -7 * 3600), lb);

(double, double, int, int, bool) of(WeighInScale s) =>
    (s.min, s.step, s.count, s.start, s.centered);

void main() {
  test('no weigh-in: 80 to 400 lb in whole pounds from 170', () {
    final s = weighInScale(null, today);
    expect(of(s), (80.0, 1.0, 320, 90, false));
    expect(scaleLb(s, s.start), 170.0);
  });

  test('within 3 days: 5 lb either side in tenths', () {
    for (final days in [0, 3]) {
      final s = weighInScale(weighed(days, 181.4), today);
      expect((s.step, s.count, s.start, s.centered), (0.1, 100, 50, true));
      expect(scaleLb(s, s.start), 181.4);
      expect(scaleLb(s, 0), 176.4);
      expect(scaleLb(s, s.count), 186.4);
    }
  });

  test('older: 25 lb either side in halves, and stops clamp', () {
    final s = weighInScale(weighed(4, 181.4), today);
    expect((s.step, s.count, s.start), (0.5, 100, 50));
    expect(scaleLb(s, 51), 181.9);
    expect(scaleLb(s, -5), 156.4);
    expect(scaleLb(s, 500), 206.4);
  });

  test('near the 50 lb floor the scale starts at the floor', () {
    final near = weighInScale(weighed(1, 52.3), today);
    expect((near.count, near.start), (73, 23));
    expect(scaleLb(near, 0), 50.0);
    expect(scaleLb(near, near.start), 52.3);
    final at = weighInScale(weighed(1, 50), today);
    expect((at.min, at.count, at.start), (50.0, 50, 0));
  });
}
