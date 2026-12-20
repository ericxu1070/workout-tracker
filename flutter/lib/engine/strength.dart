import '../log/exact.dart';
import 'program.dart';

const e1rmMaxReps = 12;

const manualAlpha = 0.6;

double e1rm(double loadLb, int reps, [double rir = 0.0]) {
  if (reps > e1rmMaxReps || reps <= 0 || loadLb <= 0.0) return 0.0;
  if (reps + rir <= 1.0) return loadLb;
  return loadLb * (1.0 + (reps + rir) / 30.0);
}

int suggestLoad(double e1rm, int reps, double targetRir) {
  if (reps <= 0 || e1rm <= 0.0) return 0;
  if (reps + targetRir <= 1.0) return round5(e1rm);
  if (!e1rm.isFinite || !targetRir.isFinite) {
    return round5(e1rm / (1.0 + (reps + targetRir) / 30.0));
  }
  return round5Of(
    Exact.of(e1rm) *
        Exact.int(30) /
        (Exact.int(30 + reps) + Exact.of(targetRir)),
  );
}

double targetRir(Tier tier) => switch (tier) {
  Tier.t1 || Tier.t2 => 2.0,
  Tier.t3 || Tier.cycle || Tier.custom => 3.0,
};

double updateEma(
  double? current,
  double observation, [
  double alphaUp = 0.4,
  double alphaDown = 0.15,
]) {
  if (observation <= 0.0) return current ?? 0.0;
  if (current == null || current <= 0.0) return observation;
  final alpha = observation >= current ? alphaUp : alphaDown;
  return current + alpha * (observation - current);
}

double rirForSet(double? rpe, bool amrap, [bool missed = false]) {
  if (rpe != null) {
    final r = 10.0 - rpe;
    return r < 0.0 ? 0.0 : r;
  }
  return amrap || missed ? 0.0 : 2.0;
}
