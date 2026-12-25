import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/picks.dart';
import 'package:repsilon/log/time.dart';

final d0 = Day(2030, 3, 11);
Stamp at(int m) => Stamp(d0, 8 * 3600 + m * 60, -8 * 3600);
AppState put(AppState s, List<Event> es, int m) {
  for (final e in es) {
    s = s.apply(Entry(0, at(m), e));
  }
  return s;
}

AppState begin(int rm) {
  var s = AppState.fold([]);
  s = put(s, Commands.chooseProgram(s, 'gzclp'), 0);
  return put(
    s,
    Commands.startProgram(s, {for (final l in Lift.values) l: rm}),
    0,
  );
}

void main() {
  test('a barbell lift taken from a lighter similar one starts at the bar', () {
    var pairs = 0, others = 0;
    final base = begin(100);
    final ids = [for (final m in Catalog.all) m.id];
    for (final from in ids) {
      if (base.builtins.hold(from) ||
          base.builtins.factor(from, null) != null) {
        continue;
      }
      final light = put(
        base,
        Commands.quickLog(base, base.name(from), 3, 5, 20, at(1)),
        1,
      );
      final heavy = put(
        base,
        Commands.quickLog(base, base.name(from), 3, 5, 100, at(1)),
        1,
      );
      for (final to in ids) {
        if (from == to || !alike(base.builtins, from, to)) continue;
        final ex = Exercise(to, base.name(to), Tier.t3, Schemes.t3.first, null);
        final raw = relatedWeight(light, ex, Plates());
        if (raw == null) continue;
        final w = Commands.lightWeight(light, ex);
        if (base.builtins.gear(to) == Equipment.barbell) {
          pairs++;
          expect(w, 45, reason: '$from -> $to');
          final h = relatedWeight(heavy, ex, Plates())!;
          expect(
            Commands.lightWeight(heavy, ex),
            h < 45 ? 45 : h,
            reason: '$from -> $to',
          );
        } else {
          others++;
          expect(w, raw, reason: '$from -> $to');
        }
      }
    }
    expect(pairs, greaterThan(0));
    expect(others, greaterThan(0));
  });

  for (final rm in [5, 20, 30, 50, 55, 100, 225]) {
    test('a T1 restart from a 5RM of $rm', () {
      var s = begin(60);
      var m = 0;
      Exercise t1() => s.program.days
          .expand(s.exercisesOf)
          .firstWhere((e) => e.id == 'squat' && e.tier == Tier.t1);
      var restarted = false;
      for (var i = 0; i < 40 && !restarted; i++) {
        s = put(s, Commands.start(s, at(m += 60)), m);
        final day = s.active!.day;
        final others = {
          for (final x in s.exercisesOf(day)) '${x.id} ${x.tier}': x.weight,
        };
        for (final ex in s.exercisesOf(day)) {
          for (var n = 1; n <= ex.scheme.sets; n++) {
            s = put(
              s,
              Commands.logSet(
                s,
                ex,
                n,
                0,
                ex.weight ?? 45,
                at(m += 1),
                const {},
              ),
              m,
            );
          }
        }
        final had = s
            .exercisesOf(day)
            .any((e) => e.id == 'squat' && e.tier == Tier.t1);
        final last = had && t1().scheme.label.startsWith('10x');
        s = put(s, Commands.end(s, at(m += 1), last ? rm : null), m);
        expect(others, isNotEmpty);
        if (last) restarted = true;
      }
      expect(restarted, isTrue);
      expect(
        t1().weight,
        Progression.t1FromFiveRm(rm),
        reason: 'the sheet shows what is logged',
      );
      expect(t1().weight, greaterThanOrEqualTo(45));
      if (rm == 100) expect(t1().weight, 85);
      if (rm == 225) expect(t1().weight, 190);
    });
  }

  test('a weight already in the program stays', () {
    var s = begin(100);
    s = put(s, [
      ProgressionEvent(
        exercise: 'squat',
        tier: Tier.t1.id,
        kindId: ChangeKind.manualEdit.id,
        fromWeight: 85,
        toWeight: 20,
        fromStage: Schemes.t1[0].label,
        toStage: Schemes.t1[0].label,
      ),
    ], 1);
    for (final e in s.program.days.expand(s.exercisesOf)) {
      if (e.id == 'squat' && e.tier == Tier.t1) {
        expect(Commands.nextWeight(s, e, Plates()), 20);
      }
    }
    expect(
      Commands.lightWeights(s)
          .where((e) => e is ProgressionEvent && e.exercise == 'squat'),
      isEmpty,
    );
  });
}
