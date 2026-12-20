import '../engine/programs.dart';
import 'app_state.dart';
import 'events.dart';
import 'kotlin.dart';
import 'stats.dart';
import 'time.dart';
import 'week.dart';

enum Muscle {
  chest('CHEST', 'Chest'),
  shoulders('SHOULDERS', 'Front and side delts'),
  rearDelts('REAR_DELTS', 'Rear delts'),
  biceps('BICEPS', 'Biceps'),
  triceps('TRICEPS', 'Triceps'),
  forearms('FOREARMS', 'Forearms'),
  abs('ABS', 'Abs'),
  obliques('OBLIQUES', 'Obliques'),
  traps('TRAPS', 'Traps'),
  upperBack('UPPER_BACK', 'Lats and upper back'),
  lowerBack('LOWER_BACK', 'Lower back'),
  glutes('GLUTES', 'Glutes'),
  quads('QUADS', 'Quads'),
  hamstrings('HAMSTRINGS', 'Hamstrings'),
  adductors('ADDUCTORS', 'Adductors'),
  calves('CALVES', 'Calves');

  const Muscle(this.constant, this.label);

  final String constant;
  final String label;
}

final class Targets {
  const Targets(this.primary, [this.secondary = const []]);

  final List<Muscle> primary;
  final List<Muscle> secondary;
}

final class MuscleWork {
  const MuscleWork(this.sets, this.load);

  final int sets;
  final double load;
}

abstract final class Muscles {
  static const catalog = <String, Targets>{
    'squat': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.adductors, Muscle.lowerBack],
    ),
    'bench': Targets([Muscle.chest], [Muscle.shoulders, Muscle.triceps]),
    'deadlift': Targets(
      [Muscle.lowerBack, Muscle.hamstrings, Muscle.glutes],
      [Muscle.quads, Muscle.traps, Muscle.upperBack, Muscle.forearms],
    ),
    'ohp': Targets([Muscle.shoulders], [Muscle.triceps, Muscle.traps]),
    'barbell_row': Targets(
      [Muscle.upperBack],
      [Muscle.rearDelts, Muscle.biceps, Muscle.lowerBack],
    ),
    'lat_pulldown': Targets([Muscle.upperBack], [Muscle.biceps]),
    'dumbbell_row': Targets(
      [Muscle.upperBack],
      [Muscle.rearDelts, Muscle.biceps],
    ),
    'seated_cable_row': Targets(
      [Muscle.upperBack],
      [Muscle.rearDelts, Muscle.biceps],
    ),
    'incline_db_press': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps],
    ),
    'chest_fly': Targets([Muscle.chest], [Muscle.shoulders]),
    'lateral_raise': Targets([Muscle.shoulders], [Muscle.traps]),
    'rear_delt_fly': Targets([Muscle.rearDelts], [Muscle.upperBack]),
    'face_pull': Targets([Muscle.rearDelts], [Muscle.traps, Muscle.upperBack]),
    'barbell_curl': Targets([Muscle.biceps], [Muscle.forearms]),
    'hammer_curl': Targets([Muscle.biceps, Muscle.forearms]),
    'tricep_pushdown': Targets([Muscle.triceps]),
    'overhead_tricep_extension': Targets([Muscle.triceps]),
    'romanian_deadlift': Targets(
      [Muscle.hamstrings, Muscle.glutes],
      [Muscle.lowerBack],
    ),
    'leg_press': Targets([Muscle.quads], [Muscle.glutes]),
    'leg_curl': Targets([Muscle.hamstrings], [Muscle.calves]),
    'leg_extension': Targets([Muscle.quads]),
    'calf_raise': Targets([Muscle.calves]),
    'dumbbell_bench_press': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps],
    ),
    'incline_bench_press': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps],
    ),
    'close_grip_bench_press': Targets(
      [Muscle.triceps, Muscle.chest],
      [Muscle.shoulders],
    ),
    'machine_chest_press': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps],
    ),
    'pec_deck': Targets([Muscle.chest], [Muscle.shoulders]),
    'reverse_pec_deck': Targets(
      [Muscle.rearDelts],
      [Muscle.upperBack, Muscle.traps],
    ),
    'cable_rear_delt_fly': Targets(
      [Muscle.rearDelts],
      [Muscle.upperBack, Muscle.traps],
    ),
    'dumbbell_shoulder_press': Targets(
      [Muscle.shoulders],
      [Muscle.triceps, Muscle.traps],
    ),
    'machine_shoulder_press': Targets([Muscle.shoulders], [Muscle.triceps]),
    'cable_lateral_raise': Targets([Muscle.shoulders], [Muscle.traps]),
    'shrug': Targets([Muscle.traps], [Muscle.forearms]),
    't_bar_row': Targets(
      [Muscle.upperBack],
      [Muscle.rearDelts, Muscle.biceps, Muscle.lowerBack],
    ),
    'chest_supported_row': Targets(
      [Muscle.upperBack],
      [Muscle.rearDelts, Muscle.biceps],
    ),
    'straight_arm_pulldown': Targets([Muscle.upperBack], [Muscle.triceps]),
    'dumbbell_curl': Targets([Muscle.biceps], [Muscle.forearms]),
    'preacher_curl': Targets([Muscle.biceps], [Muscle.forearms]),
    'incline_dumbbell_curl': Targets([Muscle.biceps], [Muscle.forearms]),
    'cable_curl': Targets([Muscle.biceps], [Muscle.forearms]),
    'skullcrusher': Targets([Muscle.triceps]),
    'front_squat': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.adductors, Muscle.upperBack],
    ),
    'hack_squat': Targets([Muscle.quads], [Muscle.glutes, Muscle.adductors]),
    'lunge': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.hamstrings, Muscle.adductors],
    ),
    'hip_thrust': Targets([Muscle.glutes], [Muscle.hamstrings]),
    'seated_calf_raise': Targets([Muscle.calves]),
    'hip_abduction': Targets([Muscle.glutes]),
    'hip_adduction': Targets([Muscle.adductors]),
    'back_extension': Targets(
      [Muscle.lowerBack],
      [Muscle.glutes, Muscle.hamstrings],
    ),
    'cable_crunch': Targets([Muscle.abs], [Muscle.obliques]),
    'goblet_squat': Targets([Muscle.quads, Muscle.glutes], [Muscle.adductors]),
    'dumbbell_fly': Targets([Muscle.chest], [Muscle.shoulders]),
    'seated_leg_curl': Targets([Muscle.hamstrings], [Muscle.calves]),
    'single_leg_deadlift': Targets(
      [Muscle.hamstrings, Muscle.glutes],
      [Muscle.lowerBack, Muscle.adductors],
    ),
    'single_leg_calf_raise': Targets([Muscle.calves]),
    'single_arm_rear_delt_fly': Targets([Muscle.rearDelts], [Muscle.upperBack]),
    'single_arm_cable_rear_delt_fly': Targets(
      [Muscle.rearDelts],
      [Muscle.upperBack, Muscle.traps],
    ),
    'single_arm_lateral_raise': Targets([Muscle.shoulders], [Muscle.traps]),
    'single_arm_cable_lateral_raise': Targets(
      [Muscle.shoulders],
      [Muscle.traps],
    ),
    'single_arm_cable_curl': Targets([Muscle.biceps], [Muscle.forearms]),
    'single_arm_dumbbell_curl': Targets([Muscle.biceps], [Muscle.forearms]),
    'push_up': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps, Muscle.abs],
    ),
    'pull_up': Targets([Muscle.upperBack], [Muscle.biceps, Muscle.forearms]),
    'chin_up': Targets([Muscle.upperBack, Muscle.biceps], [Muscle.forearms]),
    'dip': Targets([Muscle.chest, Muscle.triceps], [Muscle.shoulders]),
    'muscle_up': Targets(
      [Muscle.upperBack, Muscle.triceps],
      [Muscle.biceps, Muscle.chest],
    ),
    'inverted_row': Targets(
      [Muscle.upperBack],
      [Muscle.biceps, Muscle.rearDelts],
    ),
    'pistol_squat': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.hamstrings, Muscle.adductors],
    ),
    'handstand_press': Targets(
      [Muscle.shoulders, Muscle.triceps],
      [Muscle.traps, Muscle.upperBack],
    ),
    'incline_push_up': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps],
    ),
    'knee_push_up': Targets([Muscle.chest], [Muscle.shoulders, Muscle.triceps]),
    'diamond_push_up': Targets(
      [Muscle.triceps, Muscle.chest],
      [Muscle.shoulders],
    ),
    'archer_push_up': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps, Muscle.abs],
    ),
    'pike_push_up': Targets([Muscle.shoulders], [Muscle.triceps, Muscle.traps]),
    'elevated_pike_push_up': Targets(
      [Muscle.shoulders],
      [Muscle.triceps, Muscle.traps],
    ),
    'wall_handstand_push_up': Targets(
      [Muscle.shoulders],
      [Muscle.triceps, Muscle.traps],
    ),
    'scapular_pull_up': Targets(
      [Muscle.upperBack],
      [Muscle.traps, Muscle.forearms],
    ),
    'negative_pull_up': Targets(
      [Muscle.upperBack],
      [Muscle.biceps, Muscle.forearms],
    ),
    'l_sit_pull_up': Targets([Muscle.upperBack], [Muscle.biceps, Muscle.abs]),
    'archer_pull_up': Targets(
      [Muscle.upperBack],
      [Muscle.biceps, Muscle.forearms],
    ),
    'bench_dip': Targets([Muscle.triceps], [Muscle.chest, Muscle.shoulders]),
    'ring_dip': Targets([Muscle.chest, Muscle.triceps], [Muscle.shoulders]),
    'bodyweight_squat': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.adductors],
    ),
    'bulgarian_split_squat': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.hamstrings, Muscle.adductors],
    ),
    'shrimp_squat': Targets([Muscle.quads, Muscle.glutes], [Muscle.hamstrings]),
    'glute_bridge': Targets([Muscle.glutes], [Muscle.hamstrings]),
    'nordic_curl': Targets([Muscle.hamstrings], [Muscle.calves]),
    'hanging_knee_raise': Targets([Muscle.abs], [Muscle.forearms]),
    'hanging_leg_raise': Targets(
      [Muscle.abs],
      [Muscle.obliques, Muscle.forearms],
    ),
    'toes_to_bar': Targets([Muscle.abs], [Muscle.obliques, Muscle.upperBack]),
    'ab_wheel_rollout': Targets(
      [Muscle.abs],
      [Muscle.upperBack, Muscle.shoulders],
    ),
    'one_arm_push_up': Targets(
      [Muscle.chest],
      [Muscle.shoulders, Muscle.triceps, Muscle.obliques],
    ),
    'one_arm_pull_up': Targets(
      [Muscle.upperBack],
      [Muscle.biceps, Muscle.forearms, Muscle.obliques],
    ),
    'side_plank': Targets(
      [Muscle.obliques],
      [Muscle.abs, Muscle.glutes, Muscle.shoulders],
    ),
    'wall_sit': Targets([Muscle.quads], [Muscle.glutes, Muscle.adductors]),
    'dead_hang': Targets([Muscle.forearms], [Muscle.upperBack]),
    'flexed_arm_hang': Targets(
      [Muscle.upperBack, Muscle.biceps],
      [Muscle.forearms],
    ),
    'l_sit': Targets([Muscle.abs], [Muscle.quads, Muscle.triceps]),
    'hollow_hold': Targets([Muscle.abs], [Muscle.obliques, Muscle.quads]),
    'superman_hold': Targets(
      [Muscle.lowerBack],
      [Muscle.glutes, Muscle.upperBack, Muscle.hamstrings],
    ),
    'wall_handstand_hold': Targets(
      [Muscle.shoulders],
      [Muscle.triceps, Muscle.traps, Muscle.abs],
    ),
    'glute_bridge_hold': Targets([Muscle.glutes], [Muscle.hamstrings]),
    'plank': Targets([Muscle.abs], [Muscle.obliques, Muscle.shoulders]),
    'decline_bench_press': Targets(
      [Muscle.chest],
      [Muscle.triceps, Muscle.shoulders],
    ),
    'incline_dumbbell_fly': Targets([Muscle.chest], [Muscle.shoulders]),
    'dumbbell_pullover': Targets(
      [Muscle.chest, Muscle.upperBack],
      [Muscle.triceps],
    ),
    'decline_push_up': Targets(
      [Muscle.chest, Muscle.shoulders],
      [Muscle.triceps, Muscle.abs],
    ),
    'front_raise': Targets([Muscle.shoulders], [Muscle.chest]),
    'arnold_press': Targets([Muscle.shoulders], [Muscle.triceps]),
    'upright_row': Targets([Muscle.shoulders, Muscle.traps], [Muscle.biceps]),
    'push_press': Targets(
      [Muscle.shoulders],
      [Muscle.triceps, Muscle.traps, Muscle.quads],
    ),
    'pendlay_row': Targets(
      [Muscle.upperBack],
      [Muscle.rearDelts, Muscle.biceps, Muscle.lowerBack],
    ),
    'sumo_deadlift': Targets(
      [Muscle.glutes, Muscle.quads, Muscle.adductors],
      [Muscle.hamstrings, Muscle.lowerBack, Muscle.traps, Muscle.forearms],
    ),
    'trap_bar_deadlift': Targets(
      [Muscle.quads, Muscle.glutes, Muscle.hamstrings],
      [Muscle.lowerBack, Muscle.traps, Muscle.forearms],
    ),
    'rack_pull': Targets(
      [Muscle.lowerBack, Muscle.traps],
      [Muscle.glutes, Muscle.hamstrings, Muscle.upperBack, Muscle.forearms],
    ),
    'good_morning': Targets(
      [Muscle.hamstrings, Muscle.lowerBack],
      [Muscle.glutes],
    ),
    'machine_row': Targets(
      [Muscle.upperBack],
      [Muscle.rearDelts, Muscle.biceps],
    ),
    'barbell_shrug': Targets([Muscle.traps], [Muscle.forearms]),
    'concentration_curl': Targets([Muscle.biceps]),
    'reverse_curl': Targets([Muscle.forearms, Muscle.biceps]),
    'tricep_kickback': Targets([Muscle.triceps]),
    'cable_overhead_tricep_extension': Targets([Muscle.triceps]),
    'rope_pushdown': Targets([Muscle.triceps]),
    'dumbbell_wrist_curl': Targets([Muscle.forearms]),
    'reverse_wrist_curl': Targets([Muscle.forearms]),
    'farmers_carry': Targets(
      [Muscle.forearms, Muscle.traps],
      [Muscle.abs, Muscle.obliques],
    ),
    'smith_machine_squat': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.adductors],
    ),
    'step_up': Targets([Muscle.quads, Muscle.glutes], [Muscle.hamstrings]),
    'reverse_lunge': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.hamstrings, Muscle.adductors],
    ),
    'jump_squat': Targets(
      [Muscle.quads, Muscle.glutes],
      [Muscle.calves, Muscle.hamstrings],
    ),
    'cossack_squat': Targets(
      [Muscle.quads, Muscle.adductors, Muscle.glutes],
      [Muscle.hamstrings],
    ),
    'stiff_leg_deadlift': Targets(
      [Muscle.hamstrings],
      [Muscle.glutes, Muscle.lowerBack],
    ),
    'kettlebell_swing': Targets(
      [Muscle.glutes, Muscle.hamstrings],
      [Muscle.lowerBack, Muscle.abs, Muscle.forearms],
    ),
    'cable_pull_through': Targets(
      [Muscle.glutes, Muscle.hamstrings],
      [Muscle.lowerBack],
    ),
    'cable_glute_kickback': Targets([Muscle.glutes], [Muscle.hamstrings]),
    'single_leg_glute_bridge': Targets([Muscle.glutes], [Muscle.hamstrings]),
    'copenhagen_side_plank': Targets(
      [Muscle.adductors, Muscle.obliques],
      [Muscle.abs],
    ),
    'leg_press_calf_raise': Targets([Muscle.calves]),
    'crunch': Targets([Muscle.abs]),
    'sit_up': Targets([Muscle.abs], [Muscle.obliques]),
    'lying_leg_raise': Targets([Muscle.abs]),
    'reverse_crunch': Targets([Muscle.abs]),
    'russian_twist': Targets([Muscle.obliques], [Muscle.abs]),
    'bicycle_crunch': Targets([Muscle.abs, Muscle.obliques]),
    'dead_bug': Targets([Muscle.abs]),
    'mountain_climber': Targets([Muscle.abs], [Muscle.shoulders, Muscle.quads]),
    'pallof_press': Targets([Muscle.obliques], [Muscle.abs]),
    'cable_woodchop': Targets(
      [Muscle.obliques],
      [Muscle.abs, Muscle.shoulders],
    ),
    'dumbbell_side_bend': Targets([Muscle.obliques]),
    'bird_dog': Targets([Muscle.lowerBack], [Muscle.glutes, Muscle.abs]),
    'high_plank': Targets(
      [Muscle.abs],
      [Muscle.shoulders, Muscle.obliques, Muscle.triceps],
    ),
    'reverse_plank': Targets(
      [Muscle.glutes, Muscle.hamstrings, Muscle.lowerBack],
      [Muscle.shoulders, Muscle.triceps],
    ),
  };

  static const _words = [
    (['calf', 'calves'], Targets([Muscle.calves])),
    (
      ['hamstring', 'hamstrings', 'rdl', 'nordic'],
      Targets([Muscle.hamstrings], [Muscle.glutes]),
    ),
    (
      ['glute', 'glutes', 'thrust', 'bridge'],
      Targets([Muscle.glutes], [Muscle.hamstrings]),
    ),
    (
      ['squat', 'lunge', 'lunges', 'quad', 'quads', 'split'],
      Targets([Muscle.quads, Muscle.glutes]),
    ),
    (['leg', 'legs'], Targets([Muscle.quads])),
    (
      ['tricep', 'triceps', 'pushdown', 'skullcrusher'],
      Targets([Muscle.triceps]),
    ),
    (
      ['curl', 'curls', 'bicep', 'biceps'],
      Targets([Muscle.biceps], [Muscle.forearms]),
    ),
    (
      ['bench', 'chest', 'fly', 'flye', 'pec', 'dip', 'dips'],
      Targets([Muscle.chest], [Muscle.shoulders, Muscle.triceps]),
    ),
    (['shrug', 'shrugs', 'trap', 'traps'], Targets([Muscle.traps])),
    (
      ['crunch', 'plank', 'ab', 'abs', 'core', 'situp'],
      Targets([Muscle.abs], [Muscle.obliques]),
    ),
    (
      ['delt', 'delts', 'shoulder', 'ohp', 'raise'],
      Targets([Muscle.shoulders]),
    ),
    (
      ['row', 'pulldown', 'pullup', 'lat', 'lats'],
      Targets([Muscle.upperBack], [Muscle.biceps]),
    ),
    (
      ['oblique', 'obliques', 'twist'],
      Targets([Muscle.obliques], [Muscle.abs]),
    ),
    (['back', 'extension', 'hyperextension'], Targets([Muscle.lowerBack])),
    (['wrist', 'forearm', 'forearms', 'grip'], Targets([Muscle.forearms])),
  ];

  static final _wordBreak = RegExp('[_\\- ]');

  static Targets? of(String exerciseId, [bool added = true]) {
    final id = removePrefix(
      removePrefix(lowercase(exerciseId), 'weighted_'),
      'assisted_',
    );
    final known = added || !Catalog.addedIds.contains(id) ? catalog[id] : null;
    if (known != null) return known;
    final w = id.split(_wordBreak).toSet();
    if (w.contains('leg') && w.contains('curl')) return catalog['leg_curl'];
    for (final (keys, targets) in _words) {
      if (keys.any(w.contains)) return targets;
    }
    return null;
  }

  static const fullSetsPerWeek = 10.0;

  /// What one set counts for each muscle it trains: a whole set for a
  /// primary muscle and half a set for a secondary one, Pelland 2026's
  /// fractional count (ADR 60).
  static Map<Muscle, double> credit(Targets t) => {
    for (final m in t.primary) m: 1.0,
    for (final m in t.secondary)
      if (!t.primary.contains(m)) m: 0.5,
  };

  static Map<Muscle, double> levels(Map<Muscle, MuscleWork> work, int days) {
    final f = full(work, days);
    return work.map((m, w) => MapEntry(m, toFloat(w.load / f)));
  }

  static double full(Map<Muscle, MuscleWork> work, int days) {
    final most = maxOfDoubleOrNull([for (final w in work.values) w.load]);
    final base = fullSetsPerWeek * days / 7;
    return _javaMax(most ?? 0.0, base);
  }
}

double _javaMax(double a, double b) => maxOfDoubleOrNull([a, b])!;

extension MuscleWorkOf on AppState {
  Map<Muscle, MuscleWork> muscleWork(Day from, Day to) {
    final sets = <Muscle, int>{};
    final load = <Muscle, double>{};
    void count(SetLogged set) {
      if (!set.done) return;
      final t = builtins.targets(set.exercise);
      if (t == null) return;
      final n = set.sets ?? 1;
      for (final MapEntry(key: m, value: c) in Muscles.credit(t).entries) {
        sets[m] = i32((sets[m] ?? 0) + n);
        load[m] = (load[m] ?? 0.0) + n * c;
      }
    }

    bool inside(Day d) => d.compareTo(from) >= 0 && d.compareTo(to) <= 0;
    for (final s in records) {
      if (inside(s.startedAt.toLocalDate())) s.sets.forEach(count);
    }
    final a = active;
    if (a != null && inside(a.startedAt.toLocalDate())) {
      for (final l in a.sets.values) {
        count(l.event);
      }
    }
    return sets.map((m, n) => MapEntry(m, MuscleWork(n, load[m]!)));
  }
}

enum MuscleSpan { day, week, month }

(Day, Day) muscleWindow(Day today, MuscleSpan span) => (
  switch (span) {
    MuscleSpan.day => today,
    MuscleSpan.week => mondayOf(today),
    MuscleSpan.month => Day(today.year, today.month, 1),
  },
  today,
);

int baselineDays(MuscleSpan span, (Day, Day) window) {
  if (span == MuscleSpan.day) return 1;
  final d = days(window);
  return d > 7 ? d : 7;
}

int days((Day, Day) window) => window.$2.epochDay - window.$1.epochDay + 1;
