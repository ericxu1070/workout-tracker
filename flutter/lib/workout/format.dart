import '../engine/plates.dart';
import '../engine/program.dart';
import '../log/app_state.dart';
import '../log/builtins.dart';

String lb(int w) => '$w lb';

/// The weight a lift is set to: "225 lb", or "Body weight" with none added.
String targetText(int w) => w == 0 ? 'Body weight' : lb(w);

/// A set's load and reps, "225 lb × 5"; the reps alone, "20" or "57 s",
/// when it held no weight.
String loadTimes(int weight, String reps) =>
    weight == 0 ? repsDrawn(reps) : '${lb(weight)} × ${repsDrawn(reps)}';

/// " at 225 lb" after a count of sets; nothing when they held no weight.
String atLoad(int weight) => weight == 0 ? '' : ' at ${lb(weight)}';

/// The heaviest weight a wheel turns to; more can be typed.
const maxLb = 1500;

/// Reps or seconds as `repsText` prints them, each number kept with its
/// unit and side mark, so a drawn line breaks only after a comma.
String repsDrawn(String text) =>
    text.replaceAll(' ', ' ').replaceAll(', ', ', ');

/// "T1 · 5×3+", "Week 2 of 3 · 3×10" or "3×9 · Reps to 10, then +5 lb".
String detail(Exercise ex) => switch (ex.plan) {
  final plan? =>
    '${ex.scheme.display} · '
        '${planText(plan, hold: const Builtins().hold(ex.id))}',
  null when ex.tier.cyclic =>
    'Week ${(ex.week ?? 0) + 1} of ${ex.weeks.length} · ${ex.scheme.display}',
  null => '${ex.tier.label} · ${ex.scheme.display}',
};

/// Warm-ups go before a GZCLP T1 lift and before a split's barbell lift on a
/// week of 6 reps or fewer.
bool warmsUp(Exercise ex) =>
    ex.tier == Tier.t1 ||
    (ex.tier == Tier.custom &&
        const Builtins().barbell(ex.id) &&
        ex.scheme.reps <= 6);

extension Prescribe on Plates {
  /// A barbell lift's target rounded to the nearest weight the plates make;
  /// the log keeps the engine's weight.
  Exercise prescribe(Exercise ex) => switch (ex.weight) {
    final w? when const Builtins().barbell(ex.id) => Exercise(
      ex.id,
      ex.name,
      ex.tier,
      ex.scheme,
      round(w),
      week: ex.week,
      swappedFrom: ex.swappedFrom,
      wave: ex.wave,
      plan: ex.plan,
    ),
    _ => ex,
  };

  /// "45, 25, 2.5 a side", "Empty bar", or null when the plates cannot make
  /// [total].
  String? perSideLabel(int total) => switch (perSide(total)) {
    null => null,
    [] => 'Empty bar',
    final side => '${side.map(Plates.label).join(', ')} a side',
  };
}
