import '../engine/ladders.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'builtins.dart';
import 'events.dart';
import 'exact.dart';
import 'kotlin.dart';
import 'time.dart';

const defaultBodyweightFactors = <String, double>{
  'pull_up': 1.0,
  'chin_up': 1.0,
  'muscle_up': 1.0,
  'dip': 0.96,
  'push_up': 0.64,
  'inverted_row': 0.5,
  'pistol_squat': 0.94,
  'handstand_press': 0.9,
  'incline_push_up': 0.48,
  'knee_push_up': 0.49,
  'diamond_push_up': 0.65,
  'archer_push_up': 0.65,
  'pike_push_up': 0.74,
  'elevated_pike_push_up': 0.8,
  'wall_handstand_push_up': 0.9,
  'scapular_pull_up': 1.0,
  'negative_pull_up': 1.0,
  'l_sit_pull_up': 1.0,
  'archer_pull_up': 1.0,
  'bench_dip': 0.6,
  'ring_dip': 0.96,
  'bodyweight_squat': 0.88,
  'bulgarian_split_squat': 0.84,
  'shrimp_squat': 0.8,
  'glute_bridge': 0.4,
  'nordic_curl': 0.88,
  'hanging_knee_raise': 0.32,
  'hanging_leg_raise': 0.32,
  'toes_to_bar': 0.32,
  'ab_wheel_rollout': 0.5,
  'one_arm_push_up': 0.65,
  'one_arm_pull_up': 1.0,
  'side_plank': 0.65,
  'wall_sit': 0.88,
  'dead_hang': 1.0,
  'flexed_arm_hang': 1.0,
  'l_sit': 1.0,
  'hollow_hold': 0.5,
  'superman_hold': 0.5,
  'wall_handstand_hold': 0.9,
  'glute_bridge_hold': 0.4,
  'plank': 0.65,
  'decline_push_up': 0.72,
  'jump_squat': 0.88,
  'cossack_squat': 0.8,
  'single_leg_glute_bridge': 0.4,
  'copenhagen_side_plank': 0.65,
  'crunch': 0.3,
  'sit_up': 0.5,
  'lying_leg_raise': 0.32,
  'reverse_crunch': 0.32,
  'russian_twist': 0.5,
  'bicycle_crunch': 0.3,
  'dead_bug': 0.32,
  'mountain_climber': 0.65,
  'bird_dog': 0.3,
  'high_plank': 0.65,
  'reverse_plank': 0.65,
};

String catalogKey(String exercise) => removePrefix(
  removePrefix(trim(lowercase(exercise)).replaceAll('-', '_'), 'weighted_'),
  'assisted_',
);

double? defaultBodyweightFactor(String exercise, [bool added = true]) {
  final key = catalogKey(exercise);
  return added || !Catalog.addedIds.contains(key)
      ? defaultBodyweightFactors[key]
      : null;
}

final _catalogGear = {
  for (final m in Catalog.all)
    if (m.equipment != null) m.id: m.equipment!,
};

const _gearWords = [
  ({'barbell', 'bb', 'ez'}, Equipment.barbell),
  ({'dumbbell', 'dumbbells', 'db'}, Equipment.dumbbell),
  ({'cable', 'cables', 'rope', 'pulley'}, Equipment.cable),
  ({'machine', 'smith', 'sled'}, Equipment.machine),
  ({'bodyweight', 'bw', 'calisthenics'}, Equipment.bodyweight),
];

final _wordBreak = RegExp('[_\\- ]');

Equipment equipmentOf(String exercise, [bool added = true]) {
  final gear = added || !Catalog.addedIds.contains(exercise)
      ? _catalogGear[exercise]
      : null;
  if (gear != null) return gear;
  if (defaultBodyweightFactor(exercise, added) != null) {
    return Equipment.bodyweight;
  }
  final words = lowercase(exercise).split(_wordBreak).toSet();
  for (final (keys, equipment) in _gearWords) {
    if (keys.any(words.contains)) return equipment;
  }
  return Equipment.other;
}

bool isAssisted(String exercise, [ExerciseMeta? meta]) =>
    exercise.startsWith('assisted_') ||
    (meta?.parent?.startsWith('assisted_') ?? false);

double signedAdded(String exercise, double weight, [ExerciseMeta? meta]) =>
    isAssisted(exercise, meta) ? -weight : weight;

double? effectiveLoad(
  Builtins builtins,
  String exercise,
  double weightLb,
  double? addedLb,
  double? bodyweightLb, [
  ExerciseMeta? meta,
]) => _load(builtins, exercise, weightLb, addedLb, bodyweightLb, meta, true);

double? foldLoad(
  Builtins builtins,
  String exercise,
  double weightLb,
  double? addedLb,
  double? bodyweightLb, [
  ExerciseMeta? meta,
]) => _load(builtins, exercise, weightLb, addedLb, bodyweightLb, meta, false);

double? _load(
  Builtins builtins,
  String exercise,
  double weightLb,
  double? addedLb,
  double? bodyweightLb,
  ExerciseMeta? meta,
  bool exact,
) {
  final factor = builtins.factor(exercise, meta);
  if (factor == null) return weightLb;
  final added = addedLb ?? weightLb;
  if (bodyweightLb == null) return null;
  final extra = isAssisted(exercise, meta) ? -added.abs() : added;
  if (!exact || !factor.isFinite || !bodyweightLb.isFinite || !extra.isFinite) {
    return factor * bodyweightLb + extra;
  }
  return (Exact.of(factor) * Exact.of(bodyweightLb) + Exact.of(extra))
      .toDouble();
}

extension SetLoad on SetLogged {
  double? load(
    Builtins builtins,
    Map<String, ExerciseMeta> meta,
    double? dayBodyWeight,
  ) => effectiveLoad(
    builtins,
    exercise,
    weight.toDouble(),
    addedLb,
    bodyweightLb ?? dayBodyWeight,
    meta[exercise],
  );
}

int? weightFieldFor(
  Builtins builtins,
  String exercise,
  double load,
  double? bodyweightLb, [
  ExerciseMeta? meta,
]) {
  final factor = builtins.factor(exercise, meta);
  if (factor == null) return round5(load);
  if (bodyweightLb == null) return null;
  final int w;
  if (!load.isFinite || !factor.isFinite || !bodyweightLb.isFinite) {
    w = round5(signedAdded(exercise, load - factor * bodyweightLb, meta));
  } else {
    final rest = Exact.of(load) - Exact.of(factor) * Exact.of(bodyweightLb);
    w = round5Of(isAssisted(exercise, meta) ? -rest : rest);
  }
  return w < 0 ? 0 : w;
}

extension Snapshot on AppState {
  double? snapshotBodyweight(Stamp at) =>
      dailyBodyWeight().inEffect(at.toLocalDate());
}

sealed class CalisthenicsProgression {
  const CalisthenicsProgression();

  String get suggestion;
}

final class AddReps extends CalisthenicsProgression {
  const AddReps(this.currentReps);

  final List<int> currentReps;

  @override
  String get suggestion => 'Add reps up to 3×12';
}

final class NextVariation extends CalisthenicsProgression {
  const NextVariation({
    this.addedLb = 5,
    required this.harderMove,
    this.assisted = false,
  });

  final int addedLb;
  final String? harderMove;
  final bool assisted;

  @override
  String get suggestion =>
      (assisted ? 'Suggest $addedLb lb less help' : 'Suggest +$addedLb lb') +
      (harderMove == null ? '' : ' or $harderMove');
}

String? harderVariation(String exercise) {
  final clean = trim(lowercase(exercise)).replaceAll('-', '_');
  final next = Ladders.next(clean);
  if (next != null) {
    final name = Catalog.all.firstWhere((m) => m.id == next).name;
    return name.length > 1 && _isLowerCase(name.codeUnitAt(1))
        ? lowercase(name[0]) + name.substring(1)
        : name;
  }
  return switch (clean) {
    'assisted_push_up' => 'push-up',
    'assisted_chin_up' => 'chin-up',
    'assisted_inverted_row' => 'inverted row',
    'assisted_muscle_up' => 'muscle-up',
    'pistol_squat' => 'weighted pistol squat',
    'muscle_up' => 'weighted muscle-up',
    _ => null,
  };
}

bool _isLowerCase(int c) => c >= 0x61 && c <= 0x7a;

CalisthenicsProgression calisthenicsProgression(
  String exercise,
  List<SetLogged> sets, [
  ExerciseMeta? meta,
]) {
  final reps = [
    for (final s in sets)
      if (s.actualReps > 0) s.actualReps,
  ];
  final hit3x12 =
      reps.length >= 3 && reps.skip(reps.length - 3).every((r) => r >= 12);
  return hit3x12
      ? NextVariation(
          harderMove: harderVariation(exercise),
          assisted: isAssisted(exercise, meta),
        )
      : AddReps(reps);
}
