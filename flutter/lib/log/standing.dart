import '../engine/norms.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'kotlin.dart';
import 'time.dart';

const standingDays = 90;

final class Standing {
  const Standing(this.lift, this.lb, this.percentile, this.peer);

  final NormLift lift;
  final int lb;
  final double percentile;
  final Peer peer;

  int get rank => (percentile * 100).toInt().clamp(1, 99);
}

extension Peers on AppState {
  /// Null before the first weigh-in; no age without [birthYear].
  Peer? peer(bool female, int? birthYear, Day today) {
    final average = sevenDayAverage(dailyBodyWeight());
    if (average.isEmpty) return null;
    final lb = average.values.last;
    return (
      female: female,
      bodyKg: lb * Norms.kgPerLb,
      bodyLb: lb,
      age: birthYear == null ? null : i32(today.year - birthYear).toDouble(),
    );
  }
}

Standing standing(NormLift lift, int lb, Peer peer) => Standing(
  lift,
  lb,
  Norms.of(peer.female, lift).percentile(lb * Norms.kgPerLb, peer),
  peer,
);

Standing? overall(Map<NormLift, int> lifts, Peer peer) =>
    NormLift.lifts.every(lifts.containsKey)
    ? standing(
        NormLift.total,
        NormLift.lifts.fold(0, (sum, l) => sum + lifts[l]!),
        peer,
      )
    : null;
