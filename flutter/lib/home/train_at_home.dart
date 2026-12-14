import '../engine/programs.dart';
import '../log/builtins.dart';
import '../log/muscles.dart';
import '../log/recovery.dart';
import '../log/time.dart';

/// Days without training from which a muscle counts as untrained (ADR 54).
const untrainedAfter = 2;

/// The muscles Train at home names, at most.
const homeListed = 3;

/// The one move Train at home takes from outside the Bodyweight equipment:
/// a calf raise on one leg, logged with no weight.
const homeGearException = 'single_leg_calf_raise';

/// Each muscle's bodyweight moves for a few minutes at home, the most
/// common first, with the sets and reps (seconds for a hold) each suggests.
/// A muscle missing here has no move that needs only the floor, a wall or a
/// chair (ADR 54).
const homeMoves = <Muscle, List<(String, int, int)>>{
  Muscle.chest: [('push_up', 3, 10), ('knee_push_up', 3, 10)],
  Muscle.shoulders: [('pike_push_up', 3, 8)],
  Muscle.triceps: [('diamond_push_up', 3, 8), ('bench_dip', 3, 10)],
  Muscle.abs: [('crunch', 3, 15), ('plank', 3, 30)],
  Muscle.obliques: [('side_plank', 3, 30), ('bicycle_crunch', 3, 15)],
  Muscle.lowerBack: [('superman_hold', 3, 30), ('bird_dog', 3, 10)],
  Muscle.glutes: [('glute_bridge', 3, 15), ('single_leg_glute_bridge', 3, 10)],
  Muscle.quads: [('bodyweight_squat', 3, 15), ('wall_sit', 3, 30)],
  Muscle.hamstrings: [('nordic_curl', 2, 6), ('reverse_plank', 3, 30)],
  Muscle.adductors: [
    ('cossack_squat', 3, 10),
    ('copenhagen_side_plank', 3, 20),
  ],
  Muscle.calves: [(homeGearException, 3, 15)],
};

/// One row of Train at home: a muscle, its move and the suggested sets ×
/// reps (seconds for a hold).
typedef HomeMove = ({Muscle muscle, String id, int sets, int reps});

/// The muscles by days since each was last trained, never trained first,
/// ties in the body map's order.
List<Muscle> byDaysSince(Map<Muscle, int?> since) =>
    Muscle.values.toList()..sort(
      (a, b) => switch ((since[b] ?? 1 << 30).compareTo(since[a] ?? 1 << 30)) {
        0 => a.index.compareTo(b.index),
        final c => c,
      },
    );

/// [m]'s first move in [homeMoves] the catalog still holds with [m] as a
/// primary muscle and no equipment; null when none does.
HomeMove? homeMove(Builtins builtins, Muscle m) => [
  for (final (id, sets, reps) in homeMoves[m] ?? const <(String, int, int)>[])
    if ((builtins.targets(id)?.primary.contains(m) ?? false) &&
        (builtins.gear(id) == Equipment.bodyweight || id == homeGearException))
      (muscle: m, id: id, sets: sets, reps: reps),
].firstOrNull;

/// Up to [homeListed] muscles both untrained (as Untrained counts days) and
/// back (as Recovery counts them) at [now], longest untrained first, each
/// with its move; a muscle with none is passed over for the next.
List<HomeMove> trainAtHome(Builtins builtins, List<Hit> hits, Stamp now) {
  final since = daysSince(hits, now.toLocalDate());
  final f = fatigue(hits, now);
  return [
    for (final m in byDaysSince(since))
      if ((since[m] ?? untrainedAfter) >= untrainedAfter &&
          hoursUntilBack(m, f[m] ?? 0) == 0)
        ?homeMove(builtins, m),
  ].take(homeListed).toList();
}
