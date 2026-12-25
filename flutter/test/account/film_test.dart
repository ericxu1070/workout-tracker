import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/film.dart';
import 'package:repsilon/log/time.dart';

void main() {
  const today = Day(2026, 12, 24);
  List<int?> frames(List<int> daysAgo) =>
      filmFrames([for (final d in daysAgo) today.minusDays(d)], today);

  test('no photo leaves only this week waiting', () {
    expect(frames([]), [null]);
  });
  test('a photo this week leaves no frame waiting', () {
    expect(frames([0]), [0]);
    expect(frames([3]), [0]);
  });
  test('last week waits for this week', () {
    expect(frames([4]), [0, null]);
  });
  test('a missed week is an empty frame', () {
    expect(frames([14, 0]), [0, null, 1]);
    expect(frames([21, 14]), [0, 1, null, null]);
  });
  test('two photos in a week each have a frame', () {
    expect(frames([2, 1, 0]), [0, 1, 2]);
  });
  test('a long gap shows no more than maxMissed empty frames', () {
    expect(frames([900, 0]), [0, for (var i = 0; i < maxMissed; i++) null, 1]);
  });
  test('a new year does not split a week', () {
    expect(
      filmFrames(const [
        Day(2026, 12, 30),
        Day(2027, 1, 2),
      ], const Day(2027, 1, 3)),
      [0, 1],
    );
  });
}
