import '../log/app_state.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import 'stretch_move.dart';
import 'stretch_moves.dart';

final class StretchRoutine {
  const StretchRoutine(
    this.id,
    this.name,
    this.description,
    this.frequency,
    this.moves, {
    this.note,
    this.custom = false,
    this.goal = '',
    this.pick = '',
  });

  final String id;
  final String name;
  final String description;
  final String frequency;
  final List<StretchMove> moves;
  final String? note;
  final bool custom;
  final String goal;
  final String pick;

  int get totalDurationSec => moves.fold(0, (sum, m) => sum + m.holdSec);
  int get estimatedMinutes => (totalDurationSec + 59) ~/ 60;
  String get key => custom ? id : name;
}

abstract final class StretchRoutines {
  static const idAfterWorkout = 'after_workout';
  static const idFlexibility = 'flexibility';
  static const idDance = 'dance';
  static const idAthletics = 'athletics';
  static const idAthleticsDynamic = 'athletics_dynamic';

  static const ids = {
    idAfterWorkout,
    idFlexibility,
    idDance,
    idAthletics,
    idAthleticsDynamic,
    'desk-reset',
    'runners-cooldown',
    'morning-flow',
    'bedtime-wind-down',
    'limber-11',
    'starting-to-stretch',
    'sun-salutation-a',
    'simple-6',
    'low-back-relief',
    'hip-flexor-reset',
    'front-splits',
    'overhead-mobility',
    'deep-squat-prep',
    'calves-and-ankles',
    'cyclists-cooldown',
    'throwers-shoulder',
    'golf-warm-up',
  };

  static const holdSecMin = 5;
  static const holdSecMax = 300;
  static const holdStep = 5;

  static bool holdInRange(int sec) => sec >= holdSecMin && sec <= holdSecMax;

  static StretchRoutine flexibilityLegs() => StretchRoutine(
    idFlexibility,
    'Flexibility: Legs & splits',
    'Deep hip opening, front & middle split progression, and hamstring length.',
    'Alternate with back days (rest day between)',
    [
      StretchMoves.butterflyStretch,
      StretchMoves.pigeonPose,
      StretchMoves.lizardLunge,
      StretchMoves.standingForwardFold,
      StretchMoves.seatedSingleLeg,
      StretchMoves.downwardDog,
      StretchMoves.standingQuadStretch,
      StretchMoves.couchStretch,
      StretchMoves.wallCalfStretch,
      StretchMoves.heelDropStretch,
      StretchMoves.kneelingAnkleDorsi,
      StretchMoves.plantarAnkleSit,
      StretchMoves.pigeonPose,
      StretchMoves.standingForwardFold,
      StretchMoves.couchStretch,
      StretchMoves.seatedSingleLeg,
    ],
    note: 'Legs / Splits day',
    goal: 'Build toward front and middle splits.',
    pick: 'On a flexibility day, warm. Not right before heavy legs.',
  );

  static StretchRoutine flexibilityBack() => StretchRoutine(
    idFlexibility,
    'Flexibility: Back-bending',
    'Thoracic spine extension, shoulder flexion, and anterior chain mobility.',
    'Alternate with legs days (rest day between)',
    [
      StretchMoves.catCowStretch,
      StretchMoves.cobraPose,
      StretchMoves.supineSpinalTwist,
      StretchMoves.seatedSpinalTwist,
      StretchMoves.childsPoseLat,
      StretchMoves.overheadSideBend,
      StretchMoves.doorwayPecStretch,
      StretchMoves.behindBackClasp,
      StretchMoves.crossBodyShoulder,
      StretchMoves.overheadTriceps,
      StretchMoves.threadTheNeedle,
      StretchMoves.eagleArms,
      StretchMoves.cobraPose,
      StretchMoves.childsPoseLat,
      StretchMoves.supineSpinalTwist,
      StretchMoves.catCowStretch,
    ],
    note: 'Back-bending day',
    goal: 'Open the spine and shoulders for backbends and overhead reach.',
    pick: 'Alternate with the legs day, a rest day between.',
  );

  static StretchRoutine flexibilityRest() => StretchRoutine(
    idFlexibility,
    'Flexibility: Rest & recovery',
    'Gentle passive mobility and decompression between deep stretching days.',
    'Scheduled rest day',
    [
      StretchMoves.childsPoseLat,
      StretchMoves.catCowStretch,
      StretchMoves.butterflyStretch,
      StretchMoves.supineSpinalTwist,
    ],
    note: 'Rest day between deep flexibility sessions',
    goal: 'Keep your range between deep sessions without straining.',
    pick: 'The day after a deep session, or when sore.',
  );

  static StretchRoutine dance() => StretchRoutine(
    idDance,
    'Dance mobility',
    'Turnout, arabesque extension, hamstring lines, and foot/ankle articulation.',
    '4–6 days / week',
    [
      StretchMoves.butterflyStretch,
      StretchMoves.pigeonPose,
      StretchMoves.lizardLunge,
      StretchMoves.standingForwardFold,
      StretchMoves.seatedSingleLeg,
      StretchMoves.downwardDog,
      StretchMoves.plantarAnkleSit,
      StretchMoves.kneelingAnkleDorsi,
      StretchMoves.heelDropStretch,
      StretchMoves.cobraPose,
      StretchMoves.supineSpinalTwist,
      StretchMoves.overheadSideBend,
      StretchMoves.childsPoseLat,
      StretchMoves.butterflyStretch,
      StretchMoves.standingForwardFold,
      StretchMoves.pigeonPose,
    ],
    goal: 'Turnout, extension and pointed-foot range for dance.',
    pick: 'Dancing 4–6 days a week; after class while warm.',
  );

  static StretchRoutine athleticsStatic() => StretchRoutine(
    idAthletics,
    'Athletics: Post-training static',
    'Targeted recovery for shoulders, hips, ankles, and thoracic spine with 20–30s holds.',
    '3–5 days / week (after training)',
    [
      StretchMoves.crossBodyShoulder,
      StretchMoves.overheadTriceps,
      StretchMoves.sleeperStretch,
      StretchMoves.threadTheNeedle,
      StretchMoves.eagleArms,
      StretchMoves.pigeonPose,
      StretchMoves.lizardLunge,
      StretchMoves.standingQuadStretch,
      StretchMoves.kneelingAnkleDorsi,
      StretchMoves.wallCalfStretch,
      StretchMoves.childsPoseLat,
      StretchMoves.catCowStretch,
      StretchMoves.cobraPose,
      StretchMoves.crossBodyShoulder,
      StretchMoves.lizardLunge,
      StretchMoves.kneelingAnkleDorsi,
    ],
    goal: 'Restore shoulder, hip and ankle range after sport.',
    pick: 'After practice or a game; the whole-body pick for field and court sports.',
  );

  static StretchRoutine athleticsDynamic() => StretchRoutine(
    idAthleticsDynamic,
    'Athletics: Pre-training dynamic',
    'Dynamic movement prep for shoulders, hips, ankles, and upper back before training.',
    '3–5 days / week (before training)',
    [
      StretchMoves.catCowStretch.copyWith(holdSec: 20, isDynamic: true),
      StretchMoves.threadTheNeedle.copyWith(holdSec: 20, isDynamic: true),
      StretchMoves.lizardLunge.copyWith(holdSec: 20, isDynamic: true),
      StretchMoves.kneelingAnkleDorsi.copyWith(holdSec: 20, isDynamic: true),
      StretchMoves.crossBodyShoulder.copyWith(holdSec: 20, isDynamic: true),
      StretchMoves.overheadSideBend.copyWith(holdSec: 20, isDynamic: true),
      StretchMoves.downwardDog.copyWith(holdSec: 20, isDynamic: true),
      StretchMoves.behindBackClasp.copyWith(holdSec: 20, isDynamic: true),
    ],
    goal: 'Warm up range without dulling power.',
    pick:
        'Before training or a game: short moving holds, not long static ones.',
  );

  static final _desk = _preset(
    'desk-reset',
    'Desk reset',
    'Standing stretches for chest, shoulders, spine and hips.',
    'Undo the rounded, hip-bent shape of long sitting.',
    'Between work blocks; no mat or floor needed.',
    [
      _move(StretchMoves.doorwayPecStretch, 60),
      _move(StretchMoves.behindBackClasp, 30),
      _move(StretchMoves.crossBodyShoulder, 50),
      _move(StretchMoves.overheadTriceps, 50),
      _move(StretchMoves.overheadSideBend, 50),
      _move(StretchMoves.seatedSpinalTwist, 50),
      _move(StretchMoves.standingQuadStretch, 60),
      _move(StretchMoves.standingForwardFold, 35),
    ],
  );
  static final _runners = _preset(
    'runners-cooldown',
    "Runner's cooldown",
    'Calves, quads, hip flexors and glutes, the muscles a run works hardest.',
    'Ease post-run tightness in the legs and hips.',
    'Right after a run, while still warm.',
    [
      _move(StretchMoves.wallCalfStretch, 60),
      _move(StretchMoves.heelDropStretch, 50),
      _move(StretchMoves.standingQuadStretch, 60),
      _move(StretchMoves.couchStretch, 60),
      _move(StretchMoves.downwardDog, 30),
      _move(StretchMoves.pigeonPose, 60),
      _move(StretchMoves.standingForwardFold, 35),
    ],
  );
  static final _morning = _preset(
    'morning-flow',
    'Morning flow',
    'Sun salutation style: fold, cobra and down dog, three rounds.',
    'Wake the spine and hamstrings with gentle movement.',
    'First thing in the morning, or as a 4-minute warm-up.',
    [
      _move(StretchMoves.catCowStretch, 20, dynamic: true),
      for (var i = 0; i < 3; i++)
        for (final m in [
          StretchMoves.standingForwardFold,
          StretchMoves.cobraPose,
          StretchMoves.downwardDog,
        ])
          _move(m, 20, dynamic: true),
      _move(StretchMoves.childsPoseLat, 40),
    ],
  );
  static final _bedtime = _preset(
    'bedtime-wind-down',
    'Bedtime wind-down',
    "Slow floor holds: child's pose, forward fold, butterfly, a twist, then legs up the wall.",
    'Long, easy holds to settle down before sleep.',
    'In the evening; works on the bed, by the headboard.',
    [
      _move(StretchMoves.catCowStretch, 30),
      _move(StretchMoves.childsPoseLat, 60),
      _move(StretchMoves.seatedSingleLeg, 60),
      _move(StretchMoves.butterflyStretch, 60),
      _move(StretchMoves.supineSpinalTwist, 60),
      _move(StretchMoves.legsUpTheWall, 120),
    ],
  );
  static final _limber = _preset(
    'limber-11',
    'Limber 11',
    "Joe DeFranco's lower-body warm-up: three foam-roll drills, then eight mobility moves.",
    'Loosen the hips and legs before squats, deadlifts or sprints.',
    'Before a lower-body day, about 12 minutes; a foam roller, a lacrosse ball and a bench.',
    [
      _move(StretchMoves.foamRollItBand, 60, dynamic: true),
      _move(StretchMoves.foamRollAdductors, 60, dynamic: true),
      _move(StretchMoves.gluteBall, 60, dynamic: true),
      _move(StretchMoves.ironCross, 60, dynamic: true),
      _move(StretchMoves.rolloverVSit, 50, dynamic: true),
      _move(StretchMoves.rockingFrog, 50, dynamic: true),
      _move(StretchMoves.fireHydrantCircles, 120, dynamic: true),
      _move(StretchMoves.mountainClimbers, 40, dynamic: true),
      _move(StretchMoves.cossackSquat, 60, dynamic: true),
      _move(StretchMoves.seatedPiriformis, 60),
      _move(StretchMoves.rfeHipFlexor, 80, dynamic: true),
    ],
  );

  static final popular = [_desk, _runners, _morning, _bedtime, _limber];

  static final more = [
    _preset(
      'starting-to-stretch',
      'Starting to Stretch',
      "r/flexibility's beginner routine: five upper-body and five lower-body stretches.",
      'Whole-body flexibility for beginners: 10 bumps, hold 10 s; 10 bumps, hold 20 s; 10 bumps, hold 30 s.',
      '2–3 times a week, about 25 minutes; a chair, a wall and a towel.',
      [
        _move(StretchMoves.shoulderBackbend, 90),
        _move(StretchMoves.standingBackbend, 90),
        _move(StretchMoves.rearHandClasp, 180),
        _move(StretchMoves.threadTheNeedle, 180),
        _move(StretchMoves.wristBiceps, 180),
        _move(StretchMoves.oneLegPike, 180),
        _move(StretchMoves.kneelingLunge, 180),
        _move(StretchMoves.pancake, 90),
        _move(StretchMoves.butterflyStretch, 90),
        _move(StretchMoves.wallCalfStretch, 180),
      ],
    ),
    _preset(
      'sun-salutation-a',
      'Sun salutation A',
      "Ashtanga's Surya Namaskara A, five rounds, one breath a count.",
      'Warm the whole body and tie each movement to a breath.',
      'To open a yoga practice, or as a 5-minute morning warm-up.',
      [_move(StretchMoves.sunSalutationA, 300)],
    ),
    _preset(
      'simple-6',
      'Simple 6',
      "Joe DeFranco's upper-body warm-up: two foam-roll drills, then four shoulder stretches.",
      'Free up the upper back and shoulders before pressing or pulling.',
      'Before an upper-body day, about 7 minutes; a foam roller, a band and a rack.',
      [
        _move(StretchMoves.foamRollUpperBack, 60, dynamic: true),
        _move(StretchMoves.foamRollRearShoulder, 60, dynamic: true),
        _move(StretchMoves.shoulderCapsule, 60),
        _move(StretchMoves.bandPec, 60),
        _move(StretchMoves.rackLat, 60),
        _move(StretchMoves.bandDislocates, 80, dynamic: true),
      ],
    ),
    _preset(
      'low-back-relief',
      'Low back relief',
      "Cat, child's pose, a knees-to-side twist and cobra.",
      'Ease a stiff low back with gentle bending, turning and arching.',
      'Back feels tight after sitting or lifting. Stop if pain runs down a leg.',
      [
        _move(StretchMoves.catCowStretch, 30),
        _move(StretchMoves.childsPoseLat, 60),
        _move(StretchMoves.supineSpinalTwist, 60),
        _move(StretchMoves.cobraPose, 30),
        _move(StretchMoves.pigeonPose, 60),
        _move(StretchMoves.childsPoseLat, 60),
      ],
    ),
    _preset(
      'hip-flexor-reset',
      'Hip flexor reset',
      'Couch stretch held two minutes a side, then lizard and pigeon.',
      'Win back the hip extension that sitting takes.',
      'The front of the hip feels short; pick it over Desk reset for depth.',
      [
        _move(StretchMoves.couchStretch, 240),
        _move(StretchMoves.lizardLunge, 120),
        _move(StretchMoves.pigeonPose, 120),
      ],
    ),
    _preset(
      'front-splits',
      'Front splits',
      "Long holds on the front leg's hamstring and the back leg's hip flexor.",
      'Progress toward a full front split.',
      'Warm, a few times a week; narrower than Legs & splits.',
      [
        _move(StretchMoves.lizardLunge, 90),
        _move(StretchMoves.couchStretch, 90),
        _move(StretchMoves.seatedSingleLeg, 90),
        _move(StretchMoves.downwardDog, 45),
        _move(StretchMoves.pigeonPose, 90),
        _move(StretchMoves.standingForwardFold, 45),
      ],
    ),
    flexibilityLegs(),
    flexibilityBack(),
    flexibilityRest(),
    _preset(
      'overhead-mobility',
      'Overhead mobility',
      'Lats, chest, triceps and upper back for arms overhead.',
      'Lock out overhead without arching the low back.',
      'Before pressing, snatches or handstands.',
      [
        _move(StretchMoves.childsPoseLat, 60),
        _move(StretchMoves.downwardDog, 30),
        _move(StretchMoves.threadTheNeedle, 60),
        _move(StretchMoves.doorwayPecStretch, 60),
        _move(StretchMoves.overheadTriceps, 50),
        _move(StretchMoves.cobraPose, 30),
      ],
    ),
    _preset(
      'deep-squat-prep',
      'Deep squat prep',
      'Short holds for ankles, calves, groin and hips.',
      'Squat deeper with heels down and chest up.',
      'Before squats, when heels lift or depth runs short.',
      [
        _move(StretchMoves.kneelingAnkleDorsi, 40, dynamic: true),
        _move(StretchMoves.wallCalfStretch, 40, dynamic: true),
        _move(StretchMoves.butterflyStretch, 20, dynamic: true),
        _move(StretchMoves.lizardLunge, 40, dynamic: true),
        _move(StretchMoves.pigeonPose, 40, dynamic: true),
        _move(StretchMoves.couchStretch, 40, dynamic: true),
      ],
    ),
    _preset(
      'calves-and-ankles',
      'Calves and ankles',
      'Calf, Achilles and ankle holds, back and front.',
      'Ankle range for squats, running and long days standing.',
      'On your feet all day, or calves tight after jumping.',
      [
        _move(StretchMoves.wallCalfStretch, 60),
        _move(StretchMoves.heelDropStretch, 50),
        _move(StretchMoves.kneelingAnkleDorsi, 50),
        _move(StretchMoves.plantarAnkleSit, 30),
        _move(StretchMoves.downwardDog, 30),
      ],
    ),
    _preset(
      'cyclists-cooldown',
      "Cyclist's cooldown",
      'Hip flexors, quads, chest and upper back after the saddle.',
      'Undo the folded riding position.',
      'After a ride or a spin class.',
      [
        _move(StretchMoves.couchStretch, 60),
        _move(StretchMoves.standingQuadStretch, 60),
        _move(StretchMoves.pigeonPose, 60),
        _move(StretchMoves.standingForwardFold, 35),
        _move(StretchMoves.doorwayPecStretch, 60),
        _move(StretchMoves.catCowStretch, 30),
        _move(StretchMoves.cobraPose, 30),
      ],
    ),
    _preset(
      'throwers-shoulder',
      "Thrower's shoulder",
      'Cross-body and sleeper stretches for the back of the shoulder, then chest and lats.',
      'Win back the inward rotation throwing takes.',
      'Baseball, tennis, volleyball or swimming, after practice.',
      [
        _move(StretchMoves.crossBodyShoulder, 60),
        _move(StretchMoves.sleeperStretch, 60),
        _move(StretchMoves.doorwayPecStretch, 60),
        _move(StretchMoves.overheadTriceps, 50),
        _move(StretchMoves.threadTheNeedle, 60),
        _move(StretchMoves.childsPoseLat, 60),
      ],
    ),
    _preset(
      'golf-warm-up',
      'Golf warm-up',
      'Short twists for the upper back, then hips and shoulders.',
      'Free up rotation before the first tee.',
      'Before a round or a range session.',
      [
        _move(StretchMoves.catCowStretch, 20, dynamic: true),
        _move(StretchMoves.threadTheNeedle, 40, dynamic: true),
        _move(StretchMoves.seatedSpinalTwist, 40, dynamic: true),
        _move(StretchMoves.overheadSideBend, 40, dynamic: true),
        _move(StretchMoves.lizardLunge, 40, dynamic: true),
        _move(StretchMoves.crossBodyShoulder, 40, dynamic: true),
      ],
    ),
    dance(),
    athleticsStatic(),
    athleticsDynamic(),
  ];

  static StretchMove _move(StretchMove m, int sec, {bool dynamic = false}) =>
      m.copyWith(holdSec: sec, isDynamic: dynamic);

  static StretchRoutine _preset(
    String id,
    String name,
    String description,
    String goal,
    String pick,
    List<StretchMove> moves,
  ) => StretchRoutine(id, name, description, '', moves, goal: goal, pick: pick);

  /// After workout, chosen from the day's lifts and every program day's, else
  /// a balanced cooldown.
  static StretchRoutine afterWorkout(AppState? state, Day date) {
    final areas = _targetAreas(state, date);
    final selected = <StretchMove>[];
    for (final area in areas) {
      for (final m in StretchMoves.forArea(area)) {
        if (!selected.contains(m)) {
          selected.add(m);
          break;
        }
      }
    }
    const candidates = [
      StretchMoves.pigeonPose,
      StretchMoves.standingForwardFold,
      StretchMoves.standingQuadStretch,
      StretchMoves.couchStretch,
      StretchMoves.wallCalfStretch,
      StretchMoves.kneelingAnkleDorsi,
      StretchMoves.doorwayPecStretch,
      StretchMoves.crossBodyShoulder,
      StretchMoves.childsPoseLat,
      StretchMoves.threadTheNeedle,
      StretchMoves.cobraPose,
      StretchMoves.supineSpinalTwist,
      StretchMoves.butterflyStretch,
      StretchMoves.overheadTriceps,
      StretchMoves.catCowStretch,
      StretchMoves.heelDropStretch,
      StretchMoves.seatedSingleLeg,
      StretchMoves.lizardLunge,
      StretchMoves.behindBackClasp,
      StretchMoves.overheadSideBend,
      StretchMoves.seatedSpinalTwist,
      StretchMoves.eagleArms,
    ];
    int total() => selected.fold(0, (sum, m) => sum + m.holdSec);
    for (var i = 0; total() < 480 && i < candidates.length * 3; i++) {
      final candidate = candidates[i % candidates.length];
      if (total() + candidate.holdSec > 600) break;
      selected.add(candidate);
    }
    final names = areas.map((a) => a.displayName).join(', ');
    return StretchRoutine(
      idAfterWorkout,
      'After workout',
      '8–10 minute post-training recovery tailored to today\'s muscle groups ($names).',
      'After every workout',
      selected,
      note: 'Customized from today\'s lifts',
      goal: 'Bring the muscles you trained back to resting length while you cool down.',
      pick: 'Right after lifting: one routine that matches the day.',
    );
  }

  static StretchRoutine flexibility(Day date) => switch (date.epochDay % 3) {
    0 => flexibilityLegs(),
    1 => flexibilityBack(),
    _ => flexibilityRest(),
  };

  /// Every preset routine, each Flexibility day included, then the user's
  /// own: After workout, then [popular], then [more].
  static List<StretchRoutine> all(AppState? state, Day date) => [
    afterWorkout(state, date),
    ...popular,
    ...more,
    ...?state?.customStretches.values,
  ];

  /// The routine with [id]: a custom one, else a built-in, else After workout.
  static StretchRoutine of(String id, AppState? state, Day date) {
    if (state?.customStretches[id] case final r?) return r;
    return switch (id) {
      idAfterWorkout => afterWorkout(state, date),
      idFlexibility => flexibility(date),
      idDance => dance(),
      idAthletics => athleticsStatic(),
      idAthleticsDynamic => athleticsDynamic(),
      _ =>
        [
              ...popular,
              ...more,
            ].where((r) => r.id.contains('-') && r.id == id).firstOrNull ??
            afterWorkout(state, date),
    };
  }

  static Set<BodyArea> _targetAreas(AppState? state, Day date) {
    if (state == null) {
      return {
        BodyArea.hips,
        BodyArea.quads,
        BodyArea.hamstrings,
        BodyArea.chest,
        BodyArea.shoulders,
        BodyArea.spine,
      };
    }
    final names = [
      for (final k in state.active?.sets.keys ?? const <SetKey>[])
        lowercase(state.name(k.exercise)),
      for (final r in state.records)
        if (r.startedAt.toLocalDate() == date)
          for (final s in r.sets) lowercase(state.name(s.exercise)),
      for (final day in state.program.days)
        for (final slot in state.slots(state.program, day))
          lowercase(state.name(slot.ex)),
    ];
    final areas = <BodyArea>{};
    for (final name in names) {
      bool has(String s) => name.contains(s);
      if (has('squat') || has('leg press') || has('lunge')) {
        areas.addAll([
          BodyArea.hips,
          BodyArea.quads,
          BodyArea.hamstrings,
          BodyArea.calves,
          BodyArea.ankles,
        ]);
      } else if (has('bench') || has('push') || has('dip')) {
        areas.addAll([BodyArea.chest, BodyArea.shoulders, BodyArea.upperBack]);
      } else if (has('deadlift') || has('rdl') || has('good morning')) {
        areas.addAll([
          BodyArea.hamstrings,
          BodyArea.hips,
          BodyArea.spine,
          BodyArea.lats,
          BodyArea.upperBack,
        ]);
      } else if (has('press') || has('ohp') || has('lateral')) {
        areas.addAll([
          BodyArea.shoulders,
          BodyArea.upperBack,
          BodyArea.lats,
          BodyArea.chest,
        ]);
      } else if (has('row') || has('pull') || has('chin') || has('lat')) {
        areas.addAll([
          BodyArea.lats,
          BodyArea.upperBack,
          BodyArea.shoulders,
          BodyArea.spine,
        ]);
      } else if (has('calf')) {
        areas.addAll([BodyArea.calves, BodyArea.ankles]);
      }
    }
    if (areas.isEmpty) {
      areas.addAll([
        BodyArea.hips,
        BodyArea.quads,
        BodyArea.hamstrings,
        BodyArea.chest,
        BodyArea.shoulders,
        BodyArea.spine,
        BodyArea.lats,
      ]);
    }
    return areas;
  }
}
