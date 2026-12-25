import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = Stamp.parse('2026-12-16T18:00:00Z');

AppState _after(AppState s, List<Event> events) =>
    events.fold(s, (s, e) => s.apply(Entry(0, _now, e)));

void main() {
  final empty = AppState.fold(const []);

  test('setup.light: every preset and a copied one start with no weight '
      'missing on any day', () {
    final copied = _after(
      empty,
      Commands.copySplit(empty, 'full_body', 'My full body'),
    );
    final mine = copied.customPrograms.keys.single;
    for (final (base, id) in [
      for (final p in Programs.all) (empty, p.id),
      (copied, mine),
    ]) {
      final chosen = _after(base, Commands.chooseProgram(base, id));
      final s = _after(chosen, Commands.setupLight(chosen));
      expect(s.started, isTrue, reason: id);
      expect(s.programId, id);
      for (final day in s.program.days) {
        expect(Commands.missingWeight(s, day), isNull, reason: '$id ${day.id}');
      }
      expect(Commands.start(s, _now), isNotEmpty, reason: id);
    }
  });

  test('setup.light: the empty bar, 95 lb on the deadlift, no added weight '
      'on a bodyweight move, 10 lb on the rest', () {
    final s = _after(empty, Commands.setupLight(empty));
    final a1 = s.exercisesOf(s.program.days.first);
    expect(
      [for (final e in a1) (e.id, e.tier, e.weight)],
      [
        ('squat', Tier.t1, 45),
        ('bench', Tier.t2, 45),
        ('lat_pulldown', Tier.t3, 10),
      ],
    );
    expect(s.fiveRm, {'squat': 45, 'bench': 45, 'deadlift': 95, 'ohp': 45});
    expect(Commands.firstWeight(s.builtins, 'pull_up'), 0);
    expect(Commands.firstWeight(s.builtins, 'lateral_raise'), 10);
  });

  test('setup.light: a program chosen after the start starts light too, '
      'and one chosen before writes only the choice', () {
    final s = _after(empty, Commands.setupLight(empty));
    final ppl = _after(s, Commands.chooseLight(s, 'ppl'));
    for (final day in ppl.program.days) {
      expect(Commands.missingWeight(ppl, day), isNull, reason: day.id);
    }
    expect(Commands.chooseLight(empty, 'ppl'), [
      isA<ProgramChosen>().having((e) => e.program, 'program', 'ppl'),
    ]);
    expect(Commands.chooseLight(ppl, 'ppl'), isEmpty);
  });
}
