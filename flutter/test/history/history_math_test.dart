import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/history/charts.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';

void main() {
  test('history.all.chart: every tick but 0 says min, and two workouts on '
      'one day put that date under the axis once', () {
    const nb = '\u00a0';
    final day = Day(2030, 12, 14);
    final same = barLabels([day, day], 20, 40, day);
    expect(same.ticks, ['0', '20 min', '40 min']);
    expect(same.ends, ['Dec${nb}14']);
    expect(barLabels([Day(2030, 12, 1), day], 50, 100, day).ends, [
      'Dec${nb}1',
      'Dec${nb}14',
    ]);
  });

  test('niceStep: about three gridlines on a 1, 2, 2.5 or 5 step', () {
    expect(niceStep(15), 5);
    expect(niceStep(30), 10);
    expect(niceStep(6), 2);
    expect(niceStep(7), 2.5);
    expect(niceStep(4), 2);
    expect(niceStep(40), 20);
    expect(niceStep(100), 50);
    expect(niceStep(0.6), toFloat(0.2));
  });

  test('weekLabel: this week, last week, and a span in one or two months', () {
    final thisWeek = Day(2030, 3, 11);
    expect(weekLabel(thisWeek, thisWeek), 'This week');
    expect(weekLabel(Day(2030, 3, 4), thisWeek), 'Last week');
    expect(weekLabel(Day(2030, 2, 18), thisWeek), 'Feb 18–24');
    expect(weekLabel(Day(2030, 2, 25), thisWeek), 'Feb 25–Mar 3');
  });

  test('muscle groups are named by body part: a deadlift and a row count '
      'toward Back, not Pull', () {
    expect(
      [for (final g in MuscleGroup.values) g.label],
      ['Chest', 'Back', 'Shoulders', 'Legs', 'Arms', 'Core'],
    );
    expect(MuscleGroup.of('deadlift').label, 'Back');
    expect(MuscleGroup.of('barbell_row').label, 'Back');
  });
}
