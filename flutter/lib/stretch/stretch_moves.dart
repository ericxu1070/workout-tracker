import 'stretch_move.dart';

abstract final class StretchMoves {
  static const pigeonPose = StretchMove(
    id: 'hips_pigeon',
    name: 'Pigeon pose',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Square your hips to the mat and sink gently into the stretch.',
    isUnilateral: true,
  );

  static const butterflyStretch = StretchMove(
    id: 'hips_butterfly',
    name: 'Butterfly stretch',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Press your soles together and hinge gently forward from your hips.',
  );

  static const lizardLunge = StretchMove(
    id: 'hips_lizard',
    name: 'Lizard lunge',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Sink your pelvis low while keeping your front knee stacked over your heel.',
    isUnilateral: true,
  );

  static const standingForwardFold = StretchMove(
    id: 'hamstrings_standing_fold',
    name: 'Standing forward fold',
    targetArea: BodyArea.hamstrings,
    holdSec: 35,
    cue: 'Hinge from the hips with soft knees and let your torso hang heavy.',
  );

  static const seatedSingleLeg = StretchMove(
    id: 'hamstrings_seated_single',
    name: 'Seated single-leg stretch',
    targetArea: BodyArea.hamstrings,
    holdSec: 30,
    cue: 'Hinge forward from the hip crease toward your flexed front foot.',
    isUnilateral: true,
  );

  static const downwardDog = StretchMove(
    id: 'hamstrings_downward_dog',
    name: 'Downward-facing dog',
    targetArea: BodyArea.hamstrings,
    holdSec: 30,
    cue:
        'Drive your hips up and back while pressing your heels toward the mat.',
  );

  static const standingQuadStretch = StretchMove(
    id: 'quads_standing',
    name: 'Standing quad stretch',
    targetArea: BodyArea.quads,
    holdSec: 30,
    cue: 'Keep your knees together and tuck your tailbone slightly.',
    isUnilateral: true,
  );

  static const couchStretch = StretchMove(
    id: 'quads_couch',
    name: 'Kneeling couch stretch',
    targetArea: BodyArea.quads,
    holdSec: 35,
    cue:
        'Squeeze your glute on the rear leg and gently press your hip forward.',
    isUnilateral: true,
  );

  static const kneelingQuadLean = StretchMove(
    id: 'quads_kneeling_lean',
    name: 'Kneeling quad lean',
    targetArea: BodyArea.quads,
    holdSec: 30,
    cue: 'Brace your core and lean your torso back in one straight line.',
  );

  static const wallCalfStretch = StretchMove(
    id: 'calves_wall_drive',
    name: 'Wall calf stretch',
    targetArea: BodyArea.calves,
    holdSec: 30,
    cue: 'Drive your back heel firmly into the ground with a straight rear knee.',
    isUnilateral: true,
  );

  static const heelDropStretch = StretchMove(
    id: 'calves_heel_drop',
    name: 'Stair heel drop',
    targetArea: BodyArea.calves,
    holdSec: 25,
    cue:
        'Lower your heel below the step level for a deep, steady calf stretch.',
    isUnilateral: true,
  );

  static const kneelingAnkleDorsi = StretchMove(
    id: 'ankles_kneeling_dorsi',
    name: 'Kneeling ankle dorsiflexion',
    targetArea: BodyArea.ankles,
    holdSec: 25,
    cue: 'Drive your front knee over your toes while keeping your heel grounded.',
    isUnilateral: true,
  );

  static const plantarAnkleSit = StretchMove(
    id: 'ankles_plantar_sit',
    name: 'Plantar ankle sit',
    targetArea: BodyArea.ankles,
    holdSec: 25,
    cue: 'Sit gently back on your shins with feet flat to stretch the top of ankles.',
  );

  static const threadTheNeedle = StretchMove(
    id: 'upper_back_thread_needle',
    name: 'Thread the needle',
    targetArea: BodyArea.upperBack,
    holdSec: 30,
    cue: 'Slide one arm under your torso and rest your shoulder gently on the mat.',
    isUnilateral: true,
  );

  static const catCowStretch = StretchMove(
    id: 'upper_back_cat',
    name: 'Cat pose stretch',
    targetArea: BodyArea.upperBack,
    holdSec: 30,
    cue: 'Round your upper back toward the ceiling and tuck your chin.',
  );

  static const eagleArms = StretchMove(
    id: 'upper_back_eagle',
    name: 'Eagle arms stretch',
    targetArea: BodyArea.upperBack,
    holdSec: 25,
    cue: 'Cross your elbows and lift your forearms to open across the shoulder blades.',
    isUnilateral: true,
  );

  static const doorwayPecStretch = StretchMove(
    id: 'chest_doorway',
    name: 'Doorway chest stretch',
    targetArea: BodyArea.chest,
    holdSec: 30,
    cue: 'Rest your forearm on the frame at 90 degrees and step your chest forward.',
    isUnilateral: true,
  );

  static const behindBackClasp = StretchMove(
    id: 'chest_behind_back_clasp',
    name: 'Behind-back chest opener',
    targetArea: BodyArea.chest,
    holdSec: 30,
    cue: 'Interlace your fingers behind your back and gently lift your chest.',
  );

  static const crossBodyShoulder = StretchMove(
    id: 'shoulders_cross_body',
    name: 'Cross-body shoulder stretch',
    targetArea: BodyArea.shoulders,
    holdSec: 25,
    cue: 'Gently draw your arm across your chest without hiking your shoulder.',
    isUnilateral: true,
  );

  static const overheadTriceps = StretchMove(
    id: 'shoulders_overhead_triceps',
    name: 'Overhead triceps & shoulder',
    targetArea: BodyArea.shoulders,
    holdSec: 25,
    cue: 'Reach down the center of your back and guide your elbow with the other hand.',
    isUnilateral: true,
  );

  static const sleeperStretch = StretchMove(
    id: 'shoulders_sleeper',
    name: 'Sleeper shoulder stretch',
    targetArea: BodyArea.shoulders,
    holdSec: 25,
    cue: 'Lie on your side and gently guide your forearm down toward the mat.',
    isUnilateral: true,
  );

  static const childsPoseLat = StretchMove(
    id: 'lats_childs_pose',
    name: 'Child\'s pose lat reach',
    targetArea: BodyArea.lats,
    holdSec: 30,
    cue: 'Walk your hands to one side and sink your hips deeply back onto your heels.',
    isUnilateral: true,
  );

  static const overheadSideBend = StretchMove(
    id: 'lats_side_bend',
    name: 'Standing side bend',
    targetArea: BodyArea.lats,
    holdSec: 25,
    cue: 'Clasp hands overhead and gently arc your ribcage to the side.',
    isUnilateral: true,
  );

  static const supineSpinalTwist = StretchMove(
    id: 'spine_supine_twist',
    name: 'Supine spinal twist',
    targetArea: BodyArea.spine,
    holdSec: 30,
    cue: 'Drop your knees to the side while keeping both shoulders flat on the floor.',
    isUnilateral: true,
  );

  static const cobraPose = StretchMove(
    id: 'spine_cobra',
    name: 'Cobra pose',
    targetArea: BodyArea.spine,
    holdSec: 30,
    cue: 'Press the floor away to extend your thoracic spine without pinching your low back.',
  );

  static const seatedSpinalTwist = StretchMove(
    id: 'spine_seated_twist',
    name: 'Seated spinal twist',
    targetArea: BodyArea.spine,
    holdSec: 25,
    cue: 'Sit tall, elongate your spine, and rotate gently from your ribcage.',
    isUnilateral: true,
  );

  static const legsUpTheWall = StretchMove(
    id: 'hamstrings_legs_up_wall',
    name: 'Legs up the wall',
    targetArea: BodyArea.hamstrings,
    holdSec: 45,
    cue: 'Rest your legs straight up the wall and let your back sink into the floor.',
  );

  static const shoulderBackbend = StretchMove(
    id: 'shoulders_backbend',
    name: 'Shoulder backbend',
    targetArea: BodyArea.shoulders,
    holdSec: 30,
    cue: 'Squeeze your glutes and take straight arms overhead, then back, without arching.',
  );

  static const standingBackbend = StretchMove(
    id: 'spine_standing_backbend',
    name: 'Spine backbend',
    targetArea: BodyArea.spine,
    holdSec: 30,
    cue: 'Hands on your shoulder blades, glutes tight: lean back from your upper back.',
  );

  static const rearHandClasp = StretchMove(
    id: 'shoulders_rear_hand_clasp',
    name: 'Rear hand clasp',
    targetArea: BodyArea.shoulders,
    holdSec: 30,
    cue: 'Hold a towel overhead and behind your back; the top hand draws the bottom one up.',
    isUnilateral: true,
  );

  static const wristBiceps = StretchMove(
    id: 'shoulders_wall_wrist_biceps',
    name: 'Wrist-biceps stretch',
    targetArea: BodyArea.shoulders,
    holdSec: 30,
    cue: 'Palm flat on the wall, fingers back and arm straight: turn your chest away.',
    isUnilateral: true,
  );

  static const oneLegPike = StretchMove(
    id: 'hamstrings_one_leg_pike',
    name: 'One-leg pike',
    targetArea: BodyArea.hamstrings,
    holdSec: 30,
    cue: 'Heel on a chair and the leg straight: lean forward with a flat back.',
    isUnilateral: true,
  );

  static const kneelingLunge = StretchMove(
    id: 'hips_kneeling_lunge',
    name: 'Kneeling lunge',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Back knee down, hands beside the front foot: ease your hips forward with a long back.',
    isUnilateral: true,
  );

  static const pancake = StretchMove(
    id: 'hamstrings_pancake',
    name: 'Pancake',
    targetArea: BodyArea.hamstrings,
    holdSec: 30,
    cue: 'Legs wide, knees to the ceiling: fold forward from your hips with a flat back.',
  );

  static const sunSalutationA = StretchMove(
    id: 'spine_sun_salutation_a',
    name: 'Sun salutation A',
    targetArea: BodyArea.spine,
    holdSec: 45,
    cue: 'One breath a move: arms up, fold, look up, jump back, up dog, down dog for five breaths.',
  );

  static const foamRollUpperBack = StretchMove(
    id: 'upper_back_foam_roll',
    name: 'Foam roll upper back',
    targetArea: BodyArea.upperBack,
    holdSec: 45,
    cue: 'Hands behind your head, hips up: roll from mid-back to the top of the shoulder blades.',
  );

  static const foamRollRearShoulder = StretchMove(
    id: 'shoulders_foam_roll_rear',
    name: 'Foam roll rear shoulder',
    targetArea: BodyArea.shoulders,
    holdSec: 30,
    cue: 'Roller in your armpit, turned back a little: short passes along the back of the shoulder.',
    isUnilateral: true,
  );

  static const shoulderCapsule = StretchMove(
    id: 'shoulders_capsule',
    name: 'Shoulder capsule stretch',
    targetArea: BodyArea.shoulders,
    holdSec: 40,
    cue: 'On your side, bottom arm 45° from your body: press that hand toward the floor.',
    isUnilateral: true,
  );

  static const bandPec = StretchMove(
    id: 'chest_band_pec',
    name: 'Band pec stretch',
    targetArea: BodyArea.chest,
    holdSec: 40,
    cue: 'Band from the top of the rack, arm 45° up behind you: lean your chest forward.',
    isUnilateral: true,
  );

  static const rackLat = StretchMove(
    id: 'lats_rack_lean',
    name: 'Rack lat stretch',
    targetArea: BodyArea.lats,
    holdSec: 40,
    cue: 'Hold the rack with a straight arm: sit your hips back and lean away, turning side to side.',
    isUnilateral: true,
  );

  static const bandDislocates = StretchMove(
    id: 'shoulders_band_dislocates',
    name: 'Band dislocations',
    targetArea: BodyArea.shoulders,
    holdSec: 30,
    cue: 'Hands wide on a band, arms straight: take it up overhead and down behind you, then back.',
  );

  static const foamRollItBand = StretchMove(
    id: 'hips_foam_roll_it_band',
    name: 'IT band foam roll',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'On your side, propped on a hand: roll the outside of the thigh from hip to knee.',
    isUnilateral: true,
  );

  static const foamRollAdductors = StretchMove(
    id: 'hips_foam_roll_adductors',
    name: 'Adductor foam roll',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Face down on your forearms, knee out to the side: roll the inner thigh from groin to knee.',
    isUnilateral: true,
  );

  static const gluteBall = StretchMove(
    id: 'hips_glute_ball',
    name: 'Glute ball roll',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Ankle across the other knee, a lacrosse ball under that glute: roll small circles.',
    isUnilateral: true,
  );

  static const ironCross = StretchMove(
    id: 'spine_iron_cross',
    name: 'Bent-knee iron cross',
    targetArea: BodyArea.spine,
    holdSec: 30,
    cue: 'Arms wide, knees bent and up: lower them to one side, then the other, shoulders down.',
  );

  static const rolloverVSit = StretchMove(
    id: 'hamstrings_rollover_v_sit',
    name: 'Roll-over into V-sit',
    targetArea: BodyArea.hamstrings,
    holdSec: 30,
    cue: 'Roll back with your legs overhead, then forward into a wide seat and reach between your legs.',
  );

  static const rockingFrog = StretchMove(
    id: 'hips_rocking_frog',
    name: 'Rocking frog',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'On your hands, knees wide and feet behind them: rock your hips back toward your heels.',
  );

  static const fireHydrantCircles = StretchMove(
    id: 'hips_fire_hydrant_circles',
    name: 'Fire hydrant circles',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'On all fours, lift the knee out to the side and draw big circles, forward then back.',
    isUnilateral: true,
  );

  static const mountainClimbers = StretchMove(
    id: 'hips_mountain_climber',
    name: 'Mountain climbers',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'From a push-up, step one foot outside its hand and sink your hips, then switch.',
  );

  static const cossackSquat = StretchMove(
    id: 'hips_cossack_squat',
    name: 'Cossack squats',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Feet wide: sit down over one leg as the other straightens, toes up, then cross over.',
  );

  static const seatedPiriformis = StretchMove(
    id: 'hips_seated_piriformis',
    name: 'Seated piriformis stretch',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Cross one foot over the straight leg and hug that knee toward the opposite shoulder.',
    isUnilateral: true,
  );

  static const rfeHipFlexor = StretchMove(
    id: 'hips_rfe_hip_flexor',
    name: 'Elevated hip flexor stretch',
    targetArea: BodyArea.hips,
    holdSec: 30,
    cue: 'Back foot on a bench, squeeze that glute and sink the back knee until the front of the hip stretches.',
    isUnilateral: true,
    pacing: Pacing(2.0, 3.0, 2.0),
  );

  static const all = [
    pigeonPose,
    butterflyStretch,
    lizardLunge,
    standingForwardFold,
    seatedSingleLeg,
    downwardDog,
    standingQuadStretch,
    couchStretch,
    kneelingQuadLean,
    wallCalfStretch,
    heelDropStretch,
    kneelingAnkleDorsi,
    plantarAnkleSit,
    threadTheNeedle,
    catCowStretch,
    eagleArms,
    doorwayPecStretch,
    behindBackClasp,
    crossBodyShoulder,
    overheadTriceps,
    sleeperStretch,
    childsPoseLat,
    overheadSideBend,
    supineSpinalTwist,
    cobraPose,
    seatedSpinalTwist,
    legsUpTheWall,
    shoulderBackbend,
    standingBackbend,
    rearHandClasp,
    wristBiceps,
    oneLegPike,
    kneelingLunge,
    pancake,
    sunSalutationA,
    foamRollUpperBack,
    foamRollRearShoulder,
    shoulderCapsule,
    bandPec,
    rackLat,
    bandDislocates,
    foamRollItBand,
    foamRollAdductors,
    gluteBall,
    ironCross,
    rolloverVSit,
    rockingFrog,
    fireHydrantCircles,
    mountainClimbers,
    cossackSquat,
    seatedPiriformis,
    rfeHipFlexor,
  ];

  static StretchMove? of(String id) {
    for (final m in all) {
      if (m.id == id) return m;
    }
    return null;
  }

  static List<StretchMove> forArea(BodyArea area) => [
    for (final m in all)
      if (m.targetArea == area) m,
  ];
}
