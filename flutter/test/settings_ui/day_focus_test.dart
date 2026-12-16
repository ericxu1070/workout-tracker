import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/settings_ui/rows.dart';

void main() {
  test('every preset day is marked by the muscles of all its lifts', () {
    const u = DayFocus.upper, l = DayFocus.lower, f = DayFocus.full;
    const want = {
      'gzclp': [f, f, f, f],
      'bro': [u, f, u, l, u],
      'ppl': [u, f, l, u, u, l],
      'upper_lower': [u, l, u, l],
      'full_body': [f, f, f],
      'chest_back_legs': [u, f, l],
      'chest_back_arms_legs': [u, u, l],
    };
    expect({
      for (final p in Programs.all)
        p.id: [for (final d in p.days) DayFocus.of(d)],
    }, want);
  });

  test('a day with no lift whose muscles are known trains nothing', () {
    ProgramDay day(List<String> ids) =>
        ProgramDay('d', 'D', [for (final id in ids) Slot(id, Tier.custom)]);
    expect(DayFocus.of(day([])), DayFocus.none);
    expect(DayFocus.of(day(['zorb'])), DayFocus.none);
    expect(DayFocus.of(day(['zorb', 'squat'])), DayFocus.lower);
    expect(DayFocus.of(day(['plank'])), DayFocus.none);
  });
}
