import '../engine/norms.dart';

/// How far back a lift's best estimated 1RM still counts as current strength.
const standingDays = 90;

/// Where [lb] of [lift] falls among [peer]s: [percentile] is the share of them
/// who lift less, 0.001 to 0.999.
final class Standing {
  const Standing(this.lift, this.lb, this.percentile, this.peer);

  final NormLift lift;
  final int lb;
  final double percentile;
  final Peer peer;

  /// The whole percentile, 1 to 99, rounded down.
  int get rank => (percentile * 100).toInt().clamp(1, 99);
}

Standing standing(NormLift lift, int lb, Peer peer) => Standing(
  lift,
  lb,
  Norms.of(peer.female, lift).percentile(lb * Norms.kgPerLb, peer),
  peer,
);

/// The three lifts summed and ranked as a competition total; null until all
/// three are logged.
Standing? overall(Map<NormLift, int> lifts, Peer peer) =>
    NormLift.lifts.every(lifts.containsKey)
    ? standing(
        NormLift.total,
        NormLift.lifts.fold(0, (sum, l) => sum + lifts[l]!),
        peer,
      )
    : null;
