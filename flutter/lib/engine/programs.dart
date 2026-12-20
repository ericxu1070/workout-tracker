import '../log/kotlin.dart';
import 'cycle.dart';
import 'program.dart';

enum Equipment {
  barbell('Barbell'),
  dumbbell('Dumbbell'),
  cable('Cable'),
  machine('Machine'),
  bodyweight('Bodyweight'),
  other('Other');

  const Equipment(this.label);

  final String label;
}

final class Move {
  const Move(
    this.id,
    this.name, {
    this.lower = false,
    this.equipment,
    this.oneSided = false,
    this.hold = false,
  });

  final String id;
  final String name;
  final bool lower;
  final Equipment? equipment;
  final bool oneSided;
  final bool hold;
}

abstract final class Catalog {
  static const original = [
    Move('squat', 'Squat', lower: true, equipment: Equipment.barbell),
    Move('bench', 'Bench press', equipment: Equipment.barbell),
    Move('deadlift', 'Deadlift', lower: true, equipment: Equipment.barbell),
    Move('ohp', 'Overhead press', equipment: Equipment.barbell),
    Move('barbell_row', 'Barbell row', equipment: Equipment.barbell),
    Move('lat_pulldown', 'Lat pulldown', equipment: Equipment.cable),
    Move('dumbbell_row', 'Dumbbell row', equipment: Equipment.dumbbell),
    Move('seated_cable_row', 'Seated cable row', equipment: Equipment.cable),
    Move(
      'incline_db_press',
      'Incline dumbbell press',
      equipment: Equipment.dumbbell,
    ),
    Move('chest_fly', 'Cable fly', equipment: Equipment.cable),
    Move('lateral_raise', 'Lateral raise', equipment: Equipment.dumbbell),
    Move('rear_delt_fly', 'Rear delt fly', equipment: Equipment.dumbbell),
    Move('face_pull', 'Face pull', equipment: Equipment.cable),
    Move('barbell_curl', 'Barbell curl', equipment: Equipment.barbell),
    Move('hammer_curl', 'Hammer curl', equipment: Equipment.dumbbell),
    Move('tricep_pushdown', 'Tricep pushdown', equipment: Equipment.cable),
    Move(
      'overhead_tricep_extension',
      'Overhead tricep extension',
      equipment: Equipment.dumbbell,
    ),
    Move(
      'romanian_deadlift',
      'Romanian deadlift',
      lower: true,
      equipment: Equipment.barbell,
    ),
    Move('leg_press', 'Leg press', lower: true, equipment: Equipment.machine),
    Move('leg_curl', 'Leg curl', equipment: Equipment.machine),
    Move('leg_extension', 'Leg extension', equipment: Equipment.machine),
    Move('calf_raise', 'Calf raise', equipment: Equipment.dumbbell),
    Move(
      'dumbbell_bench_press',
      'Dumbbell bench press',
      equipment: Equipment.dumbbell,
    ),
    Move(
      'incline_bench_press',
      'Incline bench press',
      equipment: Equipment.barbell,
    ),
    Move(
      'close_grip_bench_press',
      'Close-grip bench press',
      equipment: Equipment.barbell,
    ),
    Move(
      'machine_chest_press',
      'Machine chest press',
      equipment: Equipment.machine,
    ),
    Move('pec_deck', 'Pec deck', equipment: Equipment.machine),
    Move('reverse_pec_deck', 'Reverse pec deck', equipment: Equipment.machine),
    Move(
      'cable_rear_delt_fly',
      'Cable rear delt fly',
      equipment: Equipment.cable,
    ),
    Move(
      'dumbbell_shoulder_press',
      'Dumbbell shoulder press',
      equipment: Equipment.dumbbell,
    ),
    Move(
      'machine_shoulder_press',
      'Machine shoulder press',
      equipment: Equipment.machine,
    ),
    Move(
      'cable_lateral_raise',
      'Cable lateral raise',
      equipment: Equipment.cable,
    ),
    Move('shrug', 'Shrug', equipment: Equipment.dumbbell),
    Move('t_bar_row', 'T-bar row', equipment: Equipment.machine),
    Move(
      'chest_supported_row',
      'Chest-supported row',
      equipment: Equipment.dumbbell,
    ),
    Move(
      'straight_arm_pulldown',
      'Straight-arm pulldown',
      equipment: Equipment.cable,
    ),
    Move('dumbbell_curl', 'Dumbbell curl', equipment: Equipment.dumbbell),
    Move('preacher_curl', 'Preacher curl', equipment: Equipment.barbell),
    Move(
      'incline_dumbbell_curl',
      'Incline dumbbell curl',
      equipment: Equipment.dumbbell,
    ),
    Move('cable_curl', 'Cable curl', equipment: Equipment.cable),
    Move('skullcrusher', 'Skullcrusher', equipment: Equipment.barbell),
    Move(
      'front_squat',
      'Front squat',
      lower: true,
      equipment: Equipment.barbell,
    ),
    Move('hack_squat', 'Hack squat', lower: true, equipment: Equipment.machine),
    Move('lunge', 'Lunge', lower: true, equipment: Equipment.dumbbell),
    Move('hip_thrust', 'Hip thrust', lower: true, equipment: Equipment.barbell),
    Move(
      'seated_calf_raise',
      'Seated calf raise',
      equipment: Equipment.machine,
    ),
    Move('hip_abduction', 'Hip abduction', equipment: Equipment.machine),
    Move('hip_adduction', 'Hip adduction', equipment: Equipment.machine),
    Move('back_extension', 'Back extension', equipment: Equipment.machine),
    Move('cable_crunch', 'Cable crunch', equipment: Equipment.cable),
    Move(
      'goblet_squat',
      'Goblet squat',
      lower: true,
      equipment: Equipment.dumbbell,
    ),
    Move('dumbbell_fly', 'Dumbbell fly', equipment: Equipment.dumbbell),
    Move('seated_leg_curl', 'Seated leg curl', equipment: Equipment.machine),
    Move(
      'single_leg_deadlift',
      'Single-leg deadlift',
      lower: true,
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move(
      'single_leg_calf_raise',
      'Single-leg calf raise',
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move(
      'single_arm_rear_delt_fly',
      'Single-arm rear delt fly',
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move(
      'single_arm_cable_rear_delt_fly',
      'Single-arm cable rear delt fly',
      equipment: Equipment.cable,
      oneSided: true,
    ),
    Move(
      'single_arm_lateral_raise',
      'Single-arm lateral raise',
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move(
      'single_arm_cable_lateral_raise',
      'Single-arm cable lateral raise',
      equipment: Equipment.cable,
      oneSided: true,
    ),
    Move(
      'single_arm_cable_curl',
      'Single-arm cable curl',
      equipment: Equipment.cable,
      oneSided: true,
    ),
    Move(
      'single_arm_dumbbell_curl',
      'Single-arm dumbbell curl',
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move('push_up', 'Push-up'),
    Move('weighted_push_up', 'Weighted push-up'),
    Move('assisted_push_up', 'Assisted push-up'),
    Move('pull_up', 'Pull-up'),
    Move('weighted_pull_up', 'Weighted pull-up'),
    Move('assisted_pull_up', 'Assisted pull-up'),
    Move('chin_up', 'Chin-up'),
    Move('weighted_chin_up', 'Weighted chin-up'),
    Move('assisted_chin_up', 'Assisted chin-up'),
    Move('dip', 'Dip'),
    Move('weighted_dip', 'Weighted dip'),
    Move('assisted_dip', 'Assisted dip'),
    Move('muscle_up', 'Muscle-up'),
    Move('weighted_muscle_up', 'Weighted muscle-up'),
    Move('assisted_muscle_up', 'Assisted muscle-up'),
    Move('inverted_row', 'Inverted row'),
    Move('weighted_inverted_row', 'Weighted inverted row'),
    Move('assisted_inverted_row', 'Assisted inverted row'),
    Move('pistol_squat', 'Pistol squat', lower: true, oneSided: true),
    Move(
      'weighted_pistol_squat',
      'Weighted pistol squat',
      lower: true,
      oneSided: true,
    ),
    Move(
      'assisted_pistol_squat',
      'Assisted pistol squat',
      lower: true,
      oneSided: true,
    ),
    Move('handstand_press', 'Handstand press'),
    Move('incline_push_up', 'Incline push-up'),
    Move('knee_push_up', 'Knee push-up'),
    Move('diamond_push_up', 'Diamond push-up'),
    Move('archer_push_up', 'Archer push-up'),
    Move('pike_push_up', 'Pike push-up'),
    Move('elevated_pike_push_up', 'Elevated pike push-up'),
    Move('wall_handstand_push_up', 'Wall handstand push-up'),
    Move('scapular_pull_up', 'Scapular pull-up'),
    Move('negative_pull_up', 'Negative pull-up'),
    Move('l_sit_pull_up', 'L-sit pull-up'),
    Move('archer_pull_up', 'Archer pull-up'),
    Move('bench_dip', 'Bench dip'),
    Move('ring_dip', 'Ring dip'),
    Move('bodyweight_squat', 'Bodyweight squat', lower: true),
    Move(
      'bulgarian_split_squat',
      'Bulgarian split squat',
      lower: true,
      oneSided: true,
    ),
    Move('shrimp_squat', 'Shrimp squat', lower: true, oneSided: true),
    Move('glute_bridge', 'Glute bridge', lower: true),
    Move('nordic_curl', 'Nordic curl', lower: true),
    Move('hanging_knee_raise', 'Hanging knee raise'),
    Move('hanging_leg_raise', 'Hanging leg raise'),
    Move('toes_to_bar', 'Toes to bar'),
    Move('ab_wheel_rollout', 'Ab wheel rollout'),
    Move('one_arm_push_up', 'One-arm push-up', oneSided: true),
    Move('one_arm_pull_up', 'One-arm pull-up', oneSided: true),
    Move('side_plank', 'Side plank', oneSided: true, hold: true),
    Move('wall_sit', 'Wall sit', lower: true, hold: true),
    Move('dead_hang', 'Dead hang', hold: true),
    Move('flexed_arm_hang', 'Flexed-arm hang', hold: true),
    Move('l_sit', 'L-sit', hold: true),
    Move('hollow_hold', 'Hollow hold', hold: true),
    Move('superman_hold', 'Superman hold', hold: true),
    Move('wall_handstand_hold', 'Wall handstand hold', hold: true),
    Move('glute_bridge_hold', 'Glute bridge hold', lower: true, hold: true),
    Move('plank', 'Plank', hold: true),
  ];

  static const added = [
    Move(
      'decline_bench_press',
      'Decline bench press',
      equipment: Equipment.barbell,
    ),
    Move(
      'incline_dumbbell_fly',
      'Incline dumbbell fly',
      equipment: Equipment.dumbbell,
    ),
    Move(
      'dumbbell_pullover',
      'Dumbbell pullover',
      equipment: Equipment.dumbbell,
    ),
    Move('decline_push_up', 'Decline push-up'),
    Move('front_raise', 'Front raise', equipment: Equipment.dumbbell),
    Move('arnold_press', 'Arnold press', equipment: Equipment.dumbbell),
    Move('upright_row', 'Upright row', equipment: Equipment.barbell),
    Move('push_press', 'Push press', equipment: Equipment.barbell),
    Move('pendlay_row', 'Pendlay row', equipment: Equipment.barbell),
    Move(
      'sumo_deadlift',
      'Sumo deadlift',
      lower: true,
      equipment: Equipment.barbell,
    ),
    Move(
      'trap_bar_deadlift',
      'Trap bar deadlift',
      lower: true,
      equipment: Equipment.barbell,
    ),
    Move('rack_pull', 'Rack pull', lower: true, equipment: Equipment.barbell),
    Move(
      'good_morning',
      'Good morning',
      lower: true,
      equipment: Equipment.barbell,
    ),
    Move('machine_row', 'Machine row', equipment: Equipment.machine),
    Move('barbell_shrug', 'Barbell shrug', equipment: Equipment.barbell),
    Move(
      'concentration_curl',
      'Concentration curl',
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move('reverse_curl', 'Reverse curl', equipment: Equipment.barbell),
    Move('tricep_kickback', 'Tricep kickback', equipment: Equipment.dumbbell),
    Move(
      'cable_overhead_tricep_extension',
      'Cable overhead tricep extension',
      equipment: Equipment.cable,
    ),
    Move('rope_pushdown', 'Rope pushdown', equipment: Equipment.cable),
    Move(
      'dumbbell_wrist_curl',
      'Dumbbell wrist curl',
      equipment: Equipment.dumbbell,
    ),
    Move(
      'reverse_wrist_curl',
      'Reverse wrist curl',
      equipment: Equipment.dumbbell,
    ),
    Move(
      'farmers_carry',
      'Farmers carry',
      equipment: Equipment.dumbbell,
      hold: true,
    ),
    Move(
      'smith_machine_squat',
      'Smith machine squat',
      lower: true,
      equipment: Equipment.machine,
    ),
    Move(
      'step_up',
      'Step-up',
      lower: true,
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move(
      'reverse_lunge',
      'Reverse lunge',
      lower: true,
      equipment: Equipment.dumbbell,
    ),
    Move('jump_squat', 'Jump squat', lower: true),
    Move('cossack_squat', 'Cossack squat', lower: true),
    Move(
      'stiff_leg_deadlift',
      'Stiff-leg deadlift',
      lower: true,
      equipment: Equipment.barbell,
    ),
    Move(
      'kettlebell_swing',
      'Kettlebell swing',
      lower: true,
      equipment: Equipment.other,
    ),
    Move(
      'cable_pull_through',
      'Cable pull-through',
      lower: true,
      equipment: Equipment.cable,
    ),
    Move(
      'cable_glute_kickback',
      'Cable glute kickback',
      lower: true,
      equipment: Equipment.cable,
      oneSided: true,
    ),
    Move(
      'single_leg_glute_bridge',
      'Single-leg glute bridge',
      lower: true,
      oneSided: true,
    ),
    Move(
      'copenhagen_side_plank',
      'Copenhagen side plank',
      oneSided: true,
      hold: true,
    ),
    Move(
      'leg_press_calf_raise',
      'Leg press calf raise',
      equipment: Equipment.machine,
    ),
    Move('crunch', 'Crunch'),
    Move('sit_up', 'Sit-up'),
    Move('lying_leg_raise', 'Lying leg raise'),
    Move('reverse_crunch', 'Reverse crunch'),
    Move('russian_twist', 'Russian twist'),
    Move('bicycle_crunch', 'Bicycle crunch'),
    Move('dead_bug', 'Dead bug'),
    Move('mountain_climber', 'Mountain climber'),
    Move(
      'pallof_press',
      'Pallof press',
      equipment: Equipment.cable,
      oneSided: true,
    ),
    Move(
      'cable_woodchop',
      'Cable woodchop',
      equipment: Equipment.cable,
      oneSided: true,
    ),
    Move(
      'dumbbell_side_bend',
      'Dumbbell side bend',
      equipment: Equipment.dumbbell,
      oneSided: true,
    ),
    Move('bird_dog', 'Bird dog'),
    Move('high_plank', 'High plank', hold: true),
    Move('reverse_plank', 'Reverse plank', hold: true),
  ];

  static const all = [...original, ...added];

  static final addedIds = {for (final m in added) m.id};

  static final barbell = {
    for (final m in all)
      if (m.equipment == Equipment.barbell) m.id,
  };

  static final oneSided = {
    for (final m in all)
      if (m.oneSided) m.id,
  };

  static final hold = {
    for (final m in all)
      if (m.hold) m.id,
  };
}

final class Slot {
  const Slot(this.ex, this.tier, [this.wave, this.plan]);

  final String ex;
  final Tier tier;
  final Wave? wave;
  final Plan? plan;

  /// The key its state is kept under: the wave's, or sets × reps under a
  /// [Plan], so a new rule keeps the weight.
  String? get stateKey => switch ((wave, plan)) {
    (_?, MaxPlan()) => Wendler.key,
    (final w?, _?) => '${w.sets}x${w.reps.first}',
    (final w, _) => w?.key,
  };

  Slot withWave(Wave wave) => Slot(ex, tier, wave, plan);

  /// A preset's slot whose exercise its days keep: GZCLP's T1 and T2, and a
  /// rule's lift.
  bool get fixed => tier == Tier.t1 || tier == Tier.t2 || plan != null;
}

final class ProgramDay {
  const ProgramDay(this.id, this.title, this.slots);

  final String id;
  final String title;
  final List<Slot> slots;
}

final class Program {
  const Program(
    this.id,
    this.name,
    this.days, [
    this.from,
    this.weekdays,
    this.perWeek,
  ]);

  final String id;
  final String name;
  final List<ProgramDay> days;
  final String? from;
  final List<int>? weekdays;
  final int? perWeek;

  /// The workouts a week it plans: its weekdays, else a program of the
  /// user's own its workouts with exercises, a preset its [perWeek] or its
  /// days; 1 to 7.
  int get workoutsAWeek =>
      (weekdays?.length ??
              (custom
                  ? days.where((d) => d.slots.isNotEmpty).length
                  : perWeek ?? days.length))
          .clamp(1, 7);

  bool get gzclp => id == Programs.gzclp;
  bool get custom => from != null;

  ProgramDay? day(String id) {
    for (final d in days) {
      if (d.id == id) return d;
    }
    return null;
  }

  bool get validSplit =>
      custom &&
      !isBlank(name) &&
      days.isNotEmpty &&
      {for (final d in days) d.id}.length == days.length &&
      days.every(
        (d) =>
            !isBlank(d.id) &&
            !isBlank(d.title) &&
            {for (final s in d.slots) s.ex}.length == d.slots.length &&
            d.slots.every(
              (s) =>
                  s.tier == Tier.custom &&
                  s.wave?.valid == true &&
                  (s.plan == null ||
                      Plans.valid(s.plan!, s.wave!.reps.first, Wave.repsMax)),
            ),
      );
}

abstract final class Programs {
  static const gzclp = 'gzclp';

  static ProgramDay _gz(String id, String t1, String t2, String t3) =>
      ProgramDay(id, 'Workout $id', [
        Slot(t1, Tier.t1),
        Slot(t2, Tier.t2),
        Slot(t3, Tier.t3),
      ]);

  static ProgramDay _day(String id, String title, List<String> ex) =>
      ProgramDay(id, title, [for (final e in ex) Slot(e, Tier.cycle)]);

  static const _fives = Wave(3, [5, 5, 5]);

  static Slot _linear(String ex, {bool lower = false}) =>
      Slot(ex, Tier.custom, _fives, LinearPlan(5, lower ? 10 : 5));

  static ProgramDay _wendler(
    String id,
    String title,
    String lift,
    Slot next,
    List<String> assistance,
  ) => ProgramDay(id, title, [
    Slot(
      lift,
      Tier.custom,
      const Wave(1, [5, 3, 1]),
      const MaxPlan([85, 90, 95], top: true),
    ),
    next,
    for (final e in assistance) Slot(e, Tier.cycle),
  ]);

  static Slot _fsl(String lift) => Slot(
    lift,
    Tier.cycle,
    const Wave(5, [5, 5, 5]),
    const MaxPlan([65, 70, 75]),
  );

  static Slot _bbb(String lift) => Slot(
    lift,
    Tier.cycle,
    const Wave(5, [10, 10, 10]),
    const MaxPlan([50, 50, 50]),
  );

  static final all = [
    Program(
      gzclp,
      'GZCLP',
      [
        _gz('A1', 'squat', 'bench', 'lat_pulldown'),
        _gz('B1', 'ohp', 'deadlift', 'dumbbell_row'),
        _gz('A2', 'bench', 'squat', 'lat_pulldown'),
        _gz('B2', 'deadlift', 'ohp', 'dumbbell_row'),
      ],
      null,
      null,
      3,
    ),
    Program(
      'bbr',
      'Basic beginner routine',
      [
        ProgramDay('a', 'Workout A', [
          _linear('barbell_row'),
          _linear('bench'),
          _linear('squat', lower: true),
        ]),
        ProgramDay('b', 'Workout B', [
          _linear('chin_up'),
          _linear('ohp'),
          _linear('deadlift', lower: true),
        ]),
      ],
      null,
      null,
      3,
    ),
    Program('wendler', '5/3/1', [
      _wendler('press', 'Press', 'ohp', _fsl('ohp'), [
        'dip',
        'chin_up',
        'hanging_leg_raise',
      ]),
      _wendler('deadlift', 'Deadlift', 'deadlift', _fsl('deadlift'), [
        'push_up',
        'dumbbell_row',
        'ab_wheel_rollout',
      ]),
      _wendler('bench', 'Bench', 'bench', _fsl('bench'), [
        'dip',
        'chin_up',
        'lunge',
      ]),
      _wendler('squat', 'Squat', 'squat', _fsl('squat'), [
        'push_up',
        'dumbbell_row',
        'hanging_leg_raise',
      ]),
    ]),
    Program('wendler_bbb', '5/3/1 Boring But Big', [
      _wendler('press', 'Press', 'ohp', _bbb('ohp'), [
        'chin_up',
        'hanging_leg_raise',
      ]),
      _wendler('deadlift', 'Deadlift', 'deadlift', _bbb('deadlift'), [
        'dumbbell_row',
        'ab_wheel_rollout',
      ]),
      _wendler('bench', 'Bench', 'bench', _bbb('bench'), [
        'chin_up',
        'hanging_leg_raise',
      ]),
      _wendler('squat', 'Squat', 'squat', _bbb('squat'), [
        'dumbbell_row',
        'ab_wheel_rollout',
      ]),
    ]),
    Program('bro', 'Bro split', [
      _day('chest', 'Chest', ['bench', 'incline_db_press', 'chest_fly']),
      _day('back', 'Back', [
        'deadlift',
        'barbell_row',
        'lat_pulldown',
        'seated_cable_row',
      ]),
      _day('shoulders', 'Shoulders', [
        'ohp',
        'lateral_raise',
        'rear_delt_fly',
        'face_pull',
      ]),
      _day('legs', 'Legs', [
        'squat',
        'romanian_deadlift',
        'leg_press',
        'leg_curl',
        'calf_raise',
      ]),
      _day('arms', 'Arms', [
        'barbell_curl',
        'tricep_pushdown',
        'hammer_curl',
        'overhead_tricep_extension',
      ]),
    ]),
    Program('ppl', 'Push, pull, legs', [
      _day('push_a', 'Push A', [
        'bench',
        'ohp',
        'lateral_raise',
        'tricep_pushdown',
      ]),
      _day('pull_a', 'Pull A', [
        'deadlift',
        'lat_pulldown',
        'seated_cable_row',
        'face_pull',
        'barbell_curl',
      ]),
      _day('legs_a', 'Legs A', [
        'squat',
        'romanian_deadlift',
        'leg_curl',
        'calf_raise',
      ]),
      _day('push_b', 'Push B', [
        'incline_db_press',
        'ohp',
        'chest_fly',
        'overhead_tricep_extension',
      ]),
      _day('pull_b', 'Pull B', [
        'barbell_row',
        'lat_pulldown',
        'rear_delt_fly',
        'hammer_curl',
      ]),
      _day('legs_b', 'Legs B', [
        'leg_press',
        'romanian_deadlift',
        'leg_extension',
        'calf_raise',
      ]),
    ]),
    Program('upper_lower', 'Upper, lower', [
      _day('upper_a', 'Upper A', [
        'bench',
        'barbell_row',
        'ohp',
        'lat_pulldown',
        'barbell_curl',
      ]),
      _day('lower_a', 'Lower A', [
        'squat',
        'romanian_deadlift',
        'leg_curl',
        'calf_raise',
      ]),
      _day('upper_b', 'Upper B', [
        'incline_db_press',
        'seated_cable_row',
        'lateral_raise',
        'tricep_pushdown',
        'hammer_curl',
      ]),
      _day('lower_b', 'Lower B', [
        'deadlift',
        'leg_press',
        'leg_extension',
        'calf_raise',
      ]),
    ]),
    Program('full_body', 'Full body', [
      _day('a', 'Full body A', ['squat', 'bench', 'barbell_row', 'face_pull']),
      _day('b', 'Full body B', [
        'deadlift',
        'ohp',
        'lat_pulldown',
        'barbell_curl',
      ]),
      _day('c', 'Full body C', [
        'leg_press',
        'incline_db_press',
        'seated_cable_row',
        'tricep_pushdown',
      ]),
    ]),
    Program('chest_back_legs', 'Chest, back, legs', [
      _day('chest', 'Chest', [
        'bench',
        'incline_db_press',
        'chest_fly',
        'tricep_pushdown',
      ]),
      _day('back', 'Back', [
        'deadlift',
        'barbell_row',
        'lat_pulldown',
        'barbell_curl',
      ]),
      _day('legs', 'Legs', [
        'squat',
        'romanian_deadlift',
        'leg_press',
        'calf_raise',
      ]),
    ]),
    Program('chest_back_arms_legs', 'Chest and back, arms, legs', [
      _day('chest_back', 'Chest and back', [
        'bench',
        'lat_pulldown',
        'chest_fly',
        'barbell_row',
      ]),
      _day('arms', 'Arms', [
        'ohp',
        'lateral_raise',
        'barbell_curl',
        'tricep_pushdown',
        'hammer_curl',
        'overhead_tricep_extension',
      ]),
      _day('legs', 'Legs', [
        'squat',
        'romanian_deadlift',
        'leg_press',
        'leg_curl',
        'calf_raise',
      ]),
    ]),
  ];

  static Program of(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return all.first;
  }
}
