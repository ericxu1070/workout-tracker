package dev.gzclp.tracker.stretch

import dev.gzclp.tracker.form.Bone
import dev.gzclp.tracker.form.Focus
import dev.gzclp.tracker.form.Spot
import dev.gzclp.tracker.form.V

/**
 * Built-in catalog of stretch moves covering hips, hamstrings, quads, calves, ankles,
 * upper back, chest, shoulders, lats, and spine. A one-sided move's motion and focus show its first side, mostly the left.
 */
object StretchMoves {
    /**
     * The inner left thigh, where an adductor stretch is felt: on a leg's frame +x faces the other leg ([Spot]). Its reach, under
     * the other stretches', stays narrower than the thigh is round, so the glow keeps to that side.
     */
    private fun adductors() = Spot(Bone.THIGH_L, V(0.07, 0.16, 0.0), 0.16)

    val PIGEON_POSE = StretchMove(
        id = "hips_pigeon",
        name = "Pigeon pose",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Square your hips to the mat and sink gently into the stretch.",
        focus = Focus(0.34, Spot(Bone.PELVIS, V(0.08, -0.03, -0.11))),
        isUnilateral = true,
    )

    val BUTTERFLY_STRETCH = StretchMove(
        id = "hips_butterfly",
        name = "Butterfly stretch",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Press your soles together and hinge gently forward from your hips.",
        focus = Focus.both(0.3, Spot(Bone.THIGH_L, V(0.05, 0.1, 0.0))),
    )

    val LIZARD_LUNGE = StretchMove(
        id = "hips_lizard",
        name = "Lizard lunge",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Sink your pelvis low while keeping your front knee stacked over your heel.",
        focus = Focus(0.3, Spot(Bone.THIGH_R, V(0.0, 0.04, 0.07))),
        isUnilateral = true,
    )

    val STANDING_FORWARD_FOLD = StretchMove(
        id = "hamstrings_standing_fold",
        name = "Standing forward fold",
        targetArea = BodyArea.HAMSTRINGS,
        holdSec = 35,
        cue = "Hinge from the hips with soft knees and let your torso hang heavy.",
        focus = Focus.both(0.36, Spot(Bone.THIGH_L, V(0.0, 0.22, -0.07))),
    )

    val SEATED_SINGLE_LEG = StretchMove(
        id = "hamstrings_seated_single",
        name = "Seated single-leg stretch",
        targetArea = BodyArea.HAMSTRINGS,
        holdSec = 30,
        cue = "Hinge forward from the hip crease toward your flexed front foot.",
        focus = Focus(0.36, Spot(Bone.THIGH_L, V(0.0, 0.22, -0.07))),
        isUnilateral = true,
    )

    val DOWNWARD_DOG = StretchMove(
        id = "hamstrings_downward_dog",
        name = "Downward-facing dog",
        targetArea = BodyArea.HAMSTRINGS,
        holdSec = 30,
        cue = "Drive your hips up and back while pressing your heels toward the mat.",
        focus = Focus.both(0.42, Spot(Bone.THIGH_L, V(0.0, 0.36, -0.06))),
    )

    val STANDING_QUAD_STRETCH = StretchMove(
        id = "quads_standing",
        name = "Standing quad stretch",
        targetArea = BodyArea.QUADS,
        holdSec = 30,
        cue = "Keep your knees together and tuck your tailbone slightly.",
        focus = Focus(0.36, Spot(Bone.THIGH_L, V(0.0, 0.22, 0.08))),
        isUnilateral = true,
    )

    val COUCH_STRETCH = StretchMove(
        id = "quads_couch",
        name = "Kneeling couch stretch",
        targetArea = BodyArea.QUADS,
        holdSec = 35,
        cue = "Squeeze your glute on the rear leg and gently press your hip forward.",
        focus = Focus(0.38, Spot(Bone.THIGH_L, V(0.0, 0.12, 0.08))),
        isUnilateral = true,
    )

    val KNEELING_QUAD_LEAN = StretchMove(
        id = "quads_kneeling_lean",
        name = "Kneeling quad lean",
        targetArea = BodyArea.QUADS,
        holdSec = 30,
        cue = "Brace your core and lean your torso back in one straight line.",
        focus = Focus.both(0.36, Spot(Bone.THIGH_L, V(0.0, 0.22, 0.08))),
    )

    val WALL_CALF_STRETCH = StretchMove(
        id = "calves_wall_drive",
        name = "Wall calf stretch",
        targetArea = BodyArea.CALVES,
        holdSec = 30,
        cue = "Drive your back heel firmly into the ground with a straight rear knee.",
        focus = Focus(0.3, Spot(Bone.SHIN_L, V(0.0, 0.14, -0.05))),
        isUnilateral = true,
    )

    val HEEL_DROP_STRETCH = StretchMove(
        id = "calves_heel_drop",
        name = "Stair heel drop",
        targetArea = BodyArea.CALVES,
        holdSec = 25,
        cue = "Lower your heel below the step level for a deep, steady calf stretch.",
        focus = Focus(0.3, Spot(Bone.SHIN_L, V(0.0, 0.16, -0.05))),
        isUnilateral = true,
    )

    val KNEELING_ANKLE_DORSI = StretchMove(
        id = "ankles_kneeling_dorsi",
        name = "Kneeling ankle dorsiflexion",
        targetArea = BodyArea.ANKLES,
        holdSec = 25,
        cue = "Drive your front knee over your toes while keeping your heel grounded.",
        focus = Focus(0.26, Spot(Bone.SHIN_L, V(0.0, 0.36, -0.04))),
        isUnilateral = true,
    )

    val PLANTAR_ANKLE_SIT = StretchMove(
        id = "ankles_plantar_sit",
        name = "Plantar ankle sit",
        targetArea = BodyArea.ANKLES,
        holdSec = 25,
        cue = "Sit gently back on your shins with feet flat to stretch the top of ankles.",
        focus = Focus.both(0.24, Spot(Bone.FOOT_L, V(0.0, 0.04, 0.0))),
    )

    val THREAD_THE_NEEDLE = StretchMove(
        id = "upper_back_thread_needle",
        name = "Thread the needle",
        targetArea = BodyArea.UPPER_BACK,
        holdSec = 30,
        cue = "Slide one arm under your torso and rest your shoulder gently on the mat.",
        focus = Focus(0.24, Spot(Bone.CHEST, V(0.1, 0.18, -0.1))),
        isUnilateral = true,
    )

    val CAT_COW_STRETCH = StretchMove(
        id = "upper_back_cat",
        name = "Cat pose stretch",
        targetArea = BodyArea.UPPER_BACK,
        holdSec = 30,
        cue = "Round your upper back toward the ceiling and tuck your chin.",
        focus = Focus(0.36, Spot(Bone.CHEST, V(0.0, 0.15, -0.11))),
    )

    val EAGLE_ARMS = StretchMove(
        id = "upper_back_eagle",
        name = "Eagle arms stretch",
        targetArea = BodyArea.UPPER_BACK,
        holdSec = 25,
        cue = "Cross your elbows and lift your forearms to open across the shoulder blades.",
        isUnilateral = true,
        focus = Focus(0.34, Spot(Bone.CHEST, V(0.0, 0.18, -0.11))),
    )

    val DOORWAY_PEC_STRETCH = StretchMove(
        id = "chest_doorway",
        name = "Doorway chest stretch",
        targetArea = BodyArea.CHEST,
        holdSec = 30,
        cue = "Rest your forearm on the frame at 90 degrees and step your chest forward.",
        focus = Focus(0.22, Spot(Bone.CHEST, V(0.12, 0.17, 0.09))),
        isUnilateral = true,
    )

    val BEHIND_BACK_CLASP = StretchMove(
        id = "chest_behind_back_clasp",
        name = "Behind-back chest opener",
        targetArea = BodyArea.CHEST,
        holdSec = 30,
        cue = "Interlace your fingers behind your back and gently lift your chest.",
        focus = Focus.both(0.3, Spot(Bone.CHEST, V(0.09, 0.17, 0.1))),
    )

    val CROSS_BODY_SHOULDER = StretchMove(
        id = "shoulders_cross_body",
        name = "Cross-body shoulder stretch",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 25,
        cue = "Gently draw your arm across your chest without hiking your shoulder.",
        focus = Focus(0.26, Spot(Bone.ARM_L, V(0.0, 0.04, -0.04))),
        isUnilateral = true,
    )

    val OVERHEAD_TRICEPS = StretchMove(
        id = "shoulders_overhead_triceps",
        name = "Overhead triceps & shoulder",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 25,
        cue = "Reach down the center of your back and guide your elbow with the other hand.",
        focus = Focus(0.26, Spot(Bone.ARM_L, V(0.0, 0.16, -0.04))),
        isUnilateral = true,
    )

    val SLEEPER_STRETCH = StretchMove(
        id = "shoulders_sleeper",
        name = "Sleeper shoulder stretch",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 25,
        cue = "Lie on your side and gently guide your forearm down toward the mat.",
        focus = Focus(0.24, Spot(Bone.ARM_L, V(0.0, 0.03, -0.04))),
        isUnilateral = true,
    )

    val CHILDS_POSE_LAT = StretchMove(
        id = "lats_childs_pose",
        name = "Child's pose lat reach",
        targetArea = BodyArea.LATS,
        holdSec = 30,
        cue = "Walk your hands to one side and sink your hips deeply back onto your heels.",
        focus = Focus(0.28, Spot(Bone.CHEST, V(0.13, 0.08, -0.05))),
        isUnilateral = true,
    )

    val OVERHEAD_SIDE_BEND = StretchMove(
        id = "lats_side_bend",
        name = "Standing side bend",
        targetArea = BodyArea.LATS,
        holdSec = 25,
        cue = "Clasp hands overhead and gently arc your ribcage to the side.",
        focus = Focus(0.28, Spot(Bone.CHEST, V(0.13, 0.08, -0.05))),
        isUnilateral = true,
    )

    val SUPINE_SPINAL_TWIST = StretchMove(
        id = "spine_supine_twist",
        name = "Supine spinal twist",
        targetArea = BodyArea.SPINE,
        holdSec = 30,
        cue = "Drop your knees to the side while keeping both shoulders flat on the floor.",
        focus = Focus(0.36, Spot(Bone.WAIST, V(0.05, 0.08, -0.1))),
        isUnilateral = true,
    )

    val COBRA_POSE = StretchMove(
        id = "spine_cobra",
        name = "Cobra pose",
        targetArea = BodyArea.SPINE,
        holdSec = 30,
        cue = "Press the floor away to extend your thoracic spine without pinching your low back.",
        focus = Focus(0.36, Spot(Bone.WAIST, V(0.0, 0.12, 0.0))),
    )

    val SEATED_SPINAL_TWIST = StretchMove(
        id = "spine_seated_twist",
        name = "Seated spinal twist",
        targetArea = BodyArea.SPINE,
        holdSec = 25,
        cue = "Sit tall, elongate your spine, and rotate gently from your ribcage.",
        focus = Focus(0.36, Spot(Bone.WAIST, V(0.0, 0.16, -0.08))),
        isUnilateral = true,
    )

    // The moves the famous routines (Limber 11, Simple 6, Starting to Stretch, Sun salutation A) add, after the first 26.
    val LEGS_UP_THE_WALL = StretchMove(
        id = "hamstrings_legs_up_wall",
        name = "Legs up the wall",
        targetArea = BodyArea.HAMSTRINGS,
        holdSec = 45,
        cue = "Rest your legs straight up the wall and let your back sink into the floor.",
        focus = Focus.both(0.32, Spot(Bone.THIGH_L, V(0.0, 0.24, -0.07))),
    )

    // Starting to Stretch (r/flexibility).
    val SHOULDER_BACKBEND = StretchMove(
        id = "shoulders_backbend",
        name = "Shoulder backbend",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 30,
        cue = "Squeeze your glutes and take straight arms overhead, then back, without arching.",
        focus = Focus.both(0.26, Spot(Bone.ARM_L, V(0.0, 0.06, -0.04))),
    )

    val STANDING_BACKBEND = StretchMove(
        id = "spine_standing_backbend",
        name = "Spine backbend",
        targetArea = BodyArea.SPINE,
        holdSec = 30,
        cue = "Hands on your shoulder blades, glutes tight: lean back from your upper back.",
        focus = Focus(0.34, Spot(Bone.CHEST, V(0.0, 0.1, 0.11))),
    )

    val REAR_HAND_CLASP = StretchMove(
        id = "shoulders_rear_hand_clasp",
        name = "Rear hand clasp",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 30,
        cue = "Hold a towel overhead and behind your back; the top hand draws the bottom one up.",
        focus = Focus(0.26, Spot(Bone.ARM_L, V(0.0, 0.05, 0.05))),
        isUnilateral = true,
    )

    val WRIST_BICEPS = StretchMove(
        id = "shoulders_wall_wrist_biceps",
        name = "Wrist-biceps stretch",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 30,
        cue = "Palm flat on the wall, fingers back and arm straight: turn your chest away.",
        focus = Focus(0.28, Spot(Bone.ARM_L, V(0.0, 0.2, 0.05))),
        isUnilateral = true,
    )

    val ONE_LEG_PIKE = StretchMove(
        id = "hamstrings_one_leg_pike",
        name = "One-leg pike",
        targetArea = BodyArea.HAMSTRINGS,
        holdSec = 30,
        cue = "Heel on a chair and the leg straight: lean forward with a flat back.",
        focus = Focus(0.36, Spot(Bone.THIGH_L, V(0.0, 0.22, -0.07))),
        isUnilateral = true,
    )

    val KNEELING_LUNGE = StretchMove(
        id = "hips_kneeling_lunge",
        name = "Kneeling lunge",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Back knee down, hands beside the front foot: ease your hips forward with a long back.",
        focus = Focus(0.3, Spot(Bone.THIGH_R, V(0.0, 0.04, 0.07))),
        isUnilateral = true,
    )

    val PANCAKE = StretchMove(
        id = "hamstrings_pancake",
        name = "Pancake",
        targetArea = BodyArea.HAMSTRINGS,
        holdSec = 30,
        cue = "Legs wide, knees to the ceiling: fold forward from your hips with a flat back.",
        focus = Focus.both(0.34, Spot(Bone.THIGH_L, V(0.0, 0.2, -0.07))),
    )

    val SUN_SALUTATION_A = StretchMove(
        id = "spine_sun_salutation_a",
        name = "Sun salutation A",
        targetArea = BodyArea.SPINE,
        holdSec = 45,
        cue = "One breath a move: arms up, fold, look up, jump back, up dog, down dog for five breaths.",
        focus = Focus(0.4, Spot(Bone.CHEST, V(0.0, 0.1, -0.1))),
    )

    // Simple 6 (Joe DeFranco).
    val FOAM_ROLL_UPPER_BACK = StretchMove(
        id = "upper_back_foam_roll",
        name = "Foam roll upper back",
        targetArea = BodyArea.UPPER_BACK,
        holdSec = 45,
        cue = "Hands behind your head, hips up: roll from mid-back to the top of the shoulder blades.",
        focus = Focus(0.3, Spot(Bone.CHEST, V(0.0, 0.12, -0.1))),
    )

    val FOAM_ROLL_REAR_SHOULDER = StretchMove(
        id = "shoulders_foam_roll_rear",
        name = "Foam roll rear shoulder",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 30,
        cue = "Roller in your armpit, turned back a little: short passes along the back of the shoulder.",
        focus = Focus(0.26, Spot(Bone.ARM_L, V(0.0, 0.05, -0.04))),
        isUnilateral = true,
    )

    val SHOULDER_CAPSULE = StretchMove(
        id = "shoulders_capsule",
        name = "Shoulder capsule stretch",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 40,
        cue = "On your side, bottom arm 45° from your body: press that hand toward the floor.",
        focus = Focus(0.26, Spot(Bone.ARM_L, V(0.0, 0.04, -0.04))),
        isUnilateral = true,
    )

    val BAND_PEC = StretchMove(
        id = "chest_band_pec",
        name = "Band pec stretch",
        targetArea = BodyArea.CHEST,
        holdSec = 40,
        cue = "Band from the top of the rack, arm 45° up behind you: lean your chest forward.",
        focus = Focus(0.3, Spot(Bone.CHEST, V(0.1, 0.18, 0.1))),
        isUnilateral = true,
    )

    val RACK_LAT = StretchMove(
        id = "lats_rack_lean",
        name = "Rack lat stretch",
        targetArea = BodyArea.LATS,
        holdSec = 40,
        cue = "Hold the rack with a straight arm: sit your hips back and lean away, turning side to side.",
        focus = Focus(0.32, Spot(Bone.CHEST, V(0.11, 0.08, -0.05))),
        isUnilateral = true,
    )

    val BAND_DISLOCATES = StretchMove(
        id = "shoulders_band_dislocates",
        name = "Band dislocations",
        targetArea = BodyArea.SHOULDERS,
        holdSec = 30,
        cue = "Hands wide on a band, arms straight: take it up overhead and down behind you, then back.",
        focus = Focus.both(0.26, Spot(Bone.ARM_L, V(0.0, 0.05, 0.0))),
    )

    // Limber 11 (Joe DeFranco).
    val FOAM_ROLL_IT_BAND = StretchMove(
        id = "hips_foam_roll_it_band",
        name = "IT band foam roll",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "On your side, propped on a hand: roll the outside of the thigh from hip to knee.",
        focus = Focus(0.3, Spot(Bone.THIGH_L, V(0.07, 0.2, 0.0))),
        isUnilateral = true,
    )

    val FOAM_ROLL_ADDUCTORS = StretchMove(
        id = "hips_foam_roll_adductors",
        name = "Adductor foam roll",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Face down on your forearms, knee out to the side: roll the inner thigh from groin to knee.",
        focus = Focus(0.16, adductors()),
        isUnilateral = true,
    )

    val GLUTE_BALL = StretchMove(
        id = "hips_glute_ball",
        name = "Glute ball roll",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Ankle across the other knee, a lacrosse ball under that glute: roll small circles.",
        focus = Focus(0.3, Spot(Bone.PELVIS, V(0.08, -0.03, -0.11))),
        isUnilateral = true,
    )

    val IRON_CROSS = StretchMove(
        id = "spine_iron_cross",
        name = "Bent-knee iron cross",
        targetArea = BodyArea.SPINE,
        holdSec = 30,
        cue = "Arms wide, knees bent and up: lower them to one side, then the other, shoulders down.",
        focus = Focus.both(0.34, Spot(Bone.WAIST, V(0.1, 0.05, 0.0))),
    )

    val ROLLOVER_V_SIT = StretchMove(
        id = "hamstrings_rollover_v_sit",
        name = "Roll-over into V-sit",
        targetArea = BodyArea.HAMSTRINGS,
        holdSec = 30,
        cue = "Roll back with your legs overhead, then forward into a wide seat and reach between your legs.",
        focus = Focus.both(0.4, Spot(Bone.THIGH_L, V(0.0, 0.22, -0.07))),
    )

    val ROCKING_FROG = StretchMove(
        id = "hips_rocking_frog",
        name = "Rocking frog",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "On your hands, knees wide and feet behind them: rock your hips back toward your heels.",
        focus = Focus.both(0.16, adductors()),
    )

    val FIRE_HYDRANT_CIRCLES = StretchMove(
        id = "hips_fire_hydrant_circles",
        name = "Fire hydrant circles",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "On all fours, lift the knee out to the side and draw big circles, forward then back.",
        focus = Focus(0.3, Spot(Bone.PELVIS, V(0.1, 0.0, -0.05))),
        isUnilateral = true,
    )

    val MOUNTAIN_CLIMBERS = StretchMove(
        id = "hips_mountain_climber",
        name = "Mountain climbers",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "From a push-up, step one foot outside its hand and sink your hips, then switch.",
        focus = Focus.both(0.34, Spot(Bone.THIGH_L, V(0.0, 0.1, 0.06))),
    )

    val COSSACK_SQUAT = StretchMove(
        id = "hips_cossack_squat",
        name = "Cossack squats",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Feet wide: sit down over one leg as the other straightens, toes up, then cross over.",
        focus = Focus.both(0.16, adductors()),
    )

    val SEATED_PIRIFORMIS = StretchMove(
        id = "hips_seated_piriformis",
        name = "Seated piriformis stretch",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Cross one foot over the straight leg and hug that knee toward the opposite shoulder.",
        focus = Focus(0.3, Spot(Bone.PELVIS, V(0.08, -0.03, -0.11))),
        isUnilateral = true,
    )

    val RFE_HIP_FLEXOR = StretchMove(
        id = "hips_rfe_hip_flexor",
        name = "Elevated hip flexor stretch",
        targetArea = BodyArea.HIPS,
        holdSec = 30,
        cue = "Back foot on a bench, squeeze that glute and sink the back knee until the front of the hip stretches.",
        focus = Focus(0.3, Spot(Bone.THIGH_L, V(0.0, 0.08, 0.06))),
        isUnilateral = true,
        // Limber 11 holds each rep 3 s at the bottom.
        pacing = Pacing(2.0, 3.0, 2.0),
    )

    /** Every move, by body area within the first 26 and the ones the famous routines added after them. */
    val ALL: List<StretchMove> = listOf(
        PIGEON_POSE, BUTTERFLY_STRETCH, LIZARD_LUNGE,
        STANDING_FORWARD_FOLD, SEATED_SINGLE_LEG, DOWNWARD_DOG,
        STANDING_QUAD_STRETCH, COUCH_STRETCH, KNEELING_QUAD_LEAN,
        WALL_CALF_STRETCH, HEEL_DROP_STRETCH,
        KNEELING_ANKLE_DORSI, PLANTAR_ANKLE_SIT,
        THREAD_THE_NEEDLE, CAT_COW_STRETCH, EAGLE_ARMS,
        DOORWAY_PEC_STRETCH, BEHIND_BACK_CLASP,
        CROSS_BODY_SHOULDER, OVERHEAD_TRICEPS, SLEEPER_STRETCH,
        CHILDS_POSE_LAT, OVERHEAD_SIDE_BEND,
        SUPINE_SPINAL_TWIST, COBRA_POSE, SEATED_SPINAL_TWIST,
        LEGS_UP_THE_WALL,
        SHOULDER_BACKBEND, STANDING_BACKBEND, REAR_HAND_CLASP, WRIST_BICEPS, ONE_LEG_PIKE, KNEELING_LUNGE, PANCAKE,
        SUN_SALUTATION_A,
        FOAM_ROLL_UPPER_BACK, FOAM_ROLL_REAR_SHOULDER, SHOULDER_CAPSULE, BAND_PEC, RACK_LAT, BAND_DISLOCATES,
        FOAM_ROLL_IT_BAND, FOAM_ROLL_ADDUCTORS, GLUTE_BALL, IRON_CROSS, ROLLOVER_V_SIT, ROCKING_FROG, FIRE_HYDRANT_CIRCLES,
        MOUNTAIN_CLIMBERS, COSSACK_SQUAT, SEATED_PIRIFORMIS, RFE_HIP_FLEXOR,
    )

    fun of(id: String): StretchMove? = ALL.firstOrNull { it.id == id }

    fun forArea(area: BodyArea): List<StretchMove> = ALL.filter { it.targetArea == area }
}
