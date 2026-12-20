import '../log/kotlin.dart';

abstract final class Ladders {
  static const all = [
    [
      'incline_push_up',
      'knee_push_up',
      'push_up',
      'diamond_push_up',
      'archer_push_up',
      'one_arm_push_up',
    ],
    [
      'pike_push_up',
      'elevated_pike_push_up',
      'wall_handstand_push_up',
      'handstand_press',
    ],
    [
      'inverted_row',
      'scapular_pull_up',
      'negative_pull_up',
      'assisted_pull_up',
      'chin_up',
      'pull_up',
      'l_sit_pull_up',
      'archer_pull_up',
      'muscle_up',
      'one_arm_pull_up',
    ],
    ['bench_dip', 'assisted_dip', 'dip', 'ring_dip'],
    [
      'bodyweight_squat',
      'bulgarian_split_squat',
      'shrimp_squat',
      'assisted_pistol_squat',
      'pistol_squat',
    ],
    ['hanging_knee_raise', 'hanging_leg_raise', 'toes_to_bar'],
  ];

  static String? step(String id) {
    for (final s in [
      id,
      removePrefix(id, 'assisted_'),
      removePrefix(id, 'weighted_'),
    ]) {
      if (all.any((l) => l.contains(s))) return s;
    }
    return null;
  }

  static List<String>? of(String id) {
    final s = step(id);
    return s == null ? null : all.firstWhere((l) => l.contains(s));
  }

  static String? next(String id) {
    for (final l in all) {
      if (l.contains(id)) {
        final i = l.indexOf(id) + 1;
        return i < l.length ? l[i] : null;
      }
    }
    return null;
  }
}
