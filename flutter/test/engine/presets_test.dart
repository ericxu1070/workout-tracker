import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';

/// Everything wrong with [programs], a line each, naming the plan, its day
/// and the wrong value.
List<String> problems(List<Program> programs) {
  final known = {for (final m in Catalog.all) m.id};
  final out = <String>[];
  final ids = <String>{};
  for (final p in programs) {
    final plan = 'Plan "${p.name}" (${p.id})';
    if (p.id.trim().isEmpty) out.add('$plan: blank program ID');
    if (p.name.trim().isEmpty) out.add('$plan: blank name');
    if (!ids.add(p.id)) out.add('$plan: program ID "${p.id}" is used twice');
    if (p.days.isEmpty) out.add('$plan: no days');
    if (p.perWeek case final n? when n < 1 || n > 7) {
      out.add('$plan: $n workouts a week, not 1 to 7');
    }
    final days = <String>{};
    for (final d in p.days) {
      final day = '$plan, day "${d.id}"';
      if (d.id.trim().isEmpty) out.add('$day: blank day ID');
      if (d.title.trim().isEmpty) out.add('$day: blank title');
      if (!days.add(d.id)) out.add('$day: day ID "${d.id}" is used twice');
      if (d.slots.isEmpty) out.add('$day: no exercises');
      final slots = <(String, Tier)>{};
      for (final s in d.slots) {
        if (!known.contains(s.ex)) {
          out.add('$day: "${s.ex}" is not an exercise ID in Catalog');
        }
        if (!slots.add((s.ex, s.tier))) {
          out.add('$day: "${s.ex}" is listed twice');
        }
        if (s.wave case final w? when !w.valid) {
          out.add('$day, "${s.ex}": sets and reps ${w.display} are not valid');
        }
        final bottom = (s.wave ?? Wave.defaultWave).reps.firstOrNull ?? 0;
        final rule = switch (s.plan) {
          null => true,
          LinearPlan(:final lb, :final more) =>
            lb >= 0 && lb <= more && more <= Plans.lbMax,
          MaxPlan(:final percents) =>
            percents.length == Cycle.weeks.length &&
                percents.every((n) => n > 0 && n <= 100),
          final plan => Plans.valid(plan, bottom, Wave.repsMax),
        };
        if (!rule) out.add('$day, "${s.ex}": its progression is not valid');
      }
    }
  }
  return out;
}

void main() {
  test('every preset plan is valid', () {
    final bad = problems(Programs.all);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('a wrong plan is named with its wrong value', () {
    const bad = Program('x', 'Broken', [
      ProgramDay('a', 'A', [
        Slot('benhc', Tier.cycle),
        Slot('squat', Tier.custom, Wave(0, [5, 5, 5])),
        Slot('ohp', Tier.custom, Wave(3, [8, 8, 8]), RepsPlan(5, 5)),
      ]),
      ProgramDay('a', 'B', []),
    ]);
    expect(problems([bad, bad]).toSet(), {
      'Plan "Broken" (x), day "a": "benhc" is not an exercise ID in Catalog',
      'Plan "Broken" (x), day "a", "squat": sets and reps 0 × 5·5·5 are not '
          'valid',
      'Plan "Broken" (x), day "a", "ohp": its progression is not valid',
      'Plan "Broken" (x), day "a": day ID "a" is used twice',
      'Plan "Broken" (x), day "a": no exercises',
      'Plan "Broken" (x): program ID "x" is used twice',
    });
  });
}
