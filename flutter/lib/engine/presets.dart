import 'cycle.dart';
import 'program.dart';
import 'programs.dart';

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

  /// Every preset plan, in the order the program picker lists them.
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
