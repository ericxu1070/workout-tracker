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

  test('a day with no lift whose muscles are known is known as nothing', () {
    ProgramDay day(List<String> ids) =>
        ProgramDay('d', 'D', [for (final id in ids) Slot(id, Tier.custom)]);
    expect(DayFocus.known(day([])), isNull);
    expect(DayFocus.known(day(['zorb'])), isNull);
    expect(DayFocus.of(day(['zorb'])), DayFocus.full);
    expect(DayFocus.known(day(['zorb', 'squat'])), DayFocus.lower);
    expect(DayFocus.known(day(['plank'])), DayFocus.full);
  });
}
