package dev.gzclp.tracker.engine

/** What an exercise is done with. [Other] is a custom exercise whose name says none of the rest. */
enum class Equipment(val label: String) { Barbell("Barbell"), Dumbbell("Dumbbell"), Cable("Cable"), Machine("Machine"), Bodyweight("Bodyweight"), Other("Other") }

/**
 * A known exercise. [lower] marks lower-body compounds, which step up by the larger cycle increment. [equipment] is null for a
 * bodyweight move, which is one because it has a bodyweight factor (see equipmentOf). [oneSided] marks a move done one side at
 * a time: each set asks for one weight and the reps on the left and on the right. [hold] marks a move held still: each set
 * asks for a weight and the seconds held. A side plank would be both.
 */
data class Move(val id: String, val name: String, val lower: Boolean = false, val equipment: Equipment? = null, val oneSided: Boolean = false, val hold: Boolean = false)

object Catalog {
    val all = listOf(
        Move("squat", "Squat", true, Equipment.Barbell),
        Move("bench", "Bench press", false, Equipment.Barbell),
        Move("deadlift", "Deadlift", true, Equipment.Barbell),
        Move("ohp", "Overhead press", false, Equipment.Barbell),
        Move("barbell_row", "Barbell row", false, Equipment.Barbell),
        Move("lat_pulldown", "Lat pulldown", false, Equipment.Cable),
        Move("dumbbell_row", "Dumbbell row", false, Equipment.Dumbbell),
        Move("seated_cable_row", "Seated cable row", false, Equipment.Cable),
        Move("incline_db_press", "Incline dumbbell press", false, Equipment.Dumbbell),
        Move("chest_fly", "Cable fly", false, Equipment.Cable),
        Move("lateral_raise", "Lateral raise", false, Equipment.Dumbbell),
        Move("rear_delt_fly", "Rear delt fly", false, Equipment.Dumbbell),
        Move("face_pull", "Face pull", false, Equipment.Cable),
        Move("barbell_curl", "Barbell curl", false, Equipment.Barbell),
        Move("hammer_curl", "Hammer curl", false, Equipment.Dumbbell),
        Move("tricep_pushdown", "Tricep pushdown", false, Equipment.Cable),
        Move("overhead_tricep_extension", "Overhead tricep extension", false, Equipment.Dumbbell),
        Move("romanian_deadlift", "Romanian deadlift", true, Equipment.Barbell),
        Move("leg_press", "Leg press", true, Equipment.Machine),
        Move("leg_curl", "Leg curl", false, Equipment.Machine),
        Move("leg_extension", "Leg extension", false, Equipment.Machine),
        Move("calf_raise", "Calf raise", false, Equipment.Dumbbell),
        Move("dumbbell_bench_press", "Dumbbell bench press", false, Equipment.Dumbbell),
        Move("incline_bench_press", "Incline bench press", false, Equipment.Barbell),
        Move("close_grip_bench_press", "Close-grip bench press", false, Equipment.Barbell),
        Move("machine_chest_press", "Machine chest press", false, Equipment.Machine),
        Move("pec_deck", "Pec deck", false, Equipment.Machine),
        Move("reverse_pec_deck", "Reverse pec deck", false, Equipment.Machine),
        Move("cable_rear_delt_fly", "Cable rear delt fly", false, Equipment.Cable),
        Move("dumbbell_shoulder_press", "Dumbbell shoulder press", false, Equipment.Dumbbell),
        Move("machine_shoulder_press", "Machine shoulder press", false, Equipment.Machine),
        Move("cable_lateral_raise", "Cable lateral raise", false, Equipment.Cable),
        Move("shrug", "Shrug", false, Equipment.Dumbbell),
        Move("t_bar_row", "T-bar row", false, Equipment.Machine),
        Move("chest_supported_row", "Chest-supported row", false, Equipment.Dumbbell),
        Move("straight_arm_pulldown", "Straight-arm pulldown", false, Equipment.Cable),
        Move("dumbbell_curl", "Dumbbell curl", false, Equipment.Dumbbell),
        Move("preacher_curl", "Preacher curl", false, Equipment.Barbell),
        Move("incline_dumbbell_curl", "Incline dumbbell curl", false, Equipment.Dumbbell),
        Move("cable_curl", "Cable curl", false, Equipment.Cable),
        Move("skullcrusher", "Skullcrusher", false, Equipment.Barbell),
        Move("front_squat", "Front squat", true, Equipment.Barbell),
        Move("hack_squat", "Hack squat", true, Equipment.Machine),
        Move("lunge", "Lunge", true, Equipment.Dumbbell),
        Move("hip_thrust", "Hip thrust", true, Equipment.Barbell),
        Move("seated_calf_raise", "Seated calf raise", false, Equipment.Machine),
        Move("hip_abduction", "Hip abduction", false, Equipment.Machine),
        Move("hip_adduction", "Hip adduction", false, Equipment.Machine),
        Move("back_extension", "Back extension", false, Equipment.Machine),
        Move("cable_crunch", "Cable crunch", false, Equipment.Cable),
        Move("goblet_squat", "Goblet squat", true, Equipment.Dumbbell),
        Move("dumbbell_fly", "Dumbbell fly", false, Equipment.Dumbbell),
        Move("seated_leg_curl", "Seated leg curl", false, Equipment.Machine),
        Move("single_leg_deadlift", "Single-leg deadlift", true, Equipment.Dumbbell, oneSided = true),
        Move("single_leg_calf_raise", "Single-leg calf raise", false, Equipment.Dumbbell, oneSided = true),
        Move("single_arm_rear_delt_fly", "Single-arm rear delt fly", false, Equipment.Dumbbell, oneSided = true),
        Move("single_arm_cable_rear_delt_fly", "Single-arm cable rear delt fly", false, Equipment.Cable, oneSided = true),
        Move("single_arm_lateral_raise", "Single-arm lateral raise", false, Equipment.Dumbbell, oneSided = true),
        Move("single_arm_cable_lateral_raise", "Single-arm cable lateral raise", false, Equipment.Cable, oneSided = true),
        Move("single_arm_cable_curl", "Single-arm cable curl", false, Equipment.Cable, oneSided = true),
        Move("single_arm_dumbbell_curl", "Single-arm dumbbell curl", false, Equipment.Dumbbell, oneSided = true),
        Move("push_up", "Push-up"),
        Move("weighted_push_up", "Weighted push-up"),
        Move("assisted_push_up", "Assisted push-up"),
        Move("pull_up", "Pull-up"),
        Move("weighted_pull_up", "Weighted pull-up"),
        Move("assisted_pull_up", "Assisted pull-up"),
        Move("chin_up", "Chin-up"),
        Move("weighted_chin_up", "Weighted chin-up"),
        Move("assisted_chin_up", "Assisted chin-up"),
        Move("dip", "Dip"),
        Move("weighted_dip", "Weighted dip"),
        Move("assisted_dip", "Assisted dip"),
        Move("muscle_up", "Muscle-up"),
        Move("weighted_muscle_up", "Weighted muscle-up"),
        Move("assisted_muscle_up", "Assisted muscle-up"),
        Move("inverted_row", "Inverted row"),
        Move("weighted_inverted_row", "Weighted inverted row"),
        Move("assisted_inverted_row", "Assisted inverted row"),
        Move("pistol_squat", "Pistol squat", true, oneSided = true),
        Move("weighted_pistol_squat", "Weighted pistol squat", true, oneSided = true),
        Move("assisted_pistol_squat", "Assisted pistol squat", true, oneSided = true),
        Move("handstand_press", "Handstand press"),
        Move("incline_push_up", "Incline push-up"),
        Move("knee_push_up", "Knee push-up"),
        Move("diamond_push_up", "Diamond push-up"),
        Move("archer_push_up", "Archer push-up"),
        Move("pike_push_up", "Pike push-up"),
        Move("elevated_pike_push_up", "Elevated pike push-up"),
        Move("wall_handstand_push_up", "Wall handstand push-up"),
        Move("scapular_pull_up", "Scapular pull-up"),
        Move("negative_pull_up", "Negative pull-up"),
        Move("l_sit_pull_up", "L-sit pull-up"),
        Move("archer_pull_up", "Archer pull-up"),
        Move("bench_dip", "Bench dip"),
        Move("ring_dip", "Ring dip"),
        Move("bodyweight_squat", "Bodyweight squat", true),
        Move("bulgarian_split_squat", "Bulgarian split squat", true, oneSided = true),
        Move("shrimp_squat", "Shrimp squat", true, oneSided = true),
        Move("glute_bridge", "Glute bridge", true),
        Move("nordic_curl", "Nordic curl", true),
        Move("hanging_knee_raise", "Hanging knee raise"),
        Move("hanging_leg_raise", "Hanging leg raise"),
        Move("toes_to_bar", "Toes to bar"),
        Move("ab_wheel_rollout", "Ab wheel rollout"),
        Move("one_arm_push_up", "One-arm push-up", oneSided = true),
        Move("one_arm_pull_up", "One-arm pull-up", oneSided = true),
        Move("side_plank", "Side plank", oneSided = true, hold = true),
        Move("wall_sit", "Wall sit", true, hold = true),
        Move("dead_hang", "Dead hang", hold = true),
        Move("flexed_arm_hang", "Flexed-arm hang", hold = true),
        Move("l_sit", "L-sit", hold = true),
        Move("hollow_hold", "Hollow hold", hold = true),
        Move("superman_hold", "Superman hold", hold = true),
        Move("wall_handstand_hold", "Wall handstand hold", hold = true),
        Move("glute_bridge_hold", "Glute bridge hold", true, hold = true),
        Move("plank", "Plank", hold = true),
    )

    /** Exercises loaded on a barbell: their targets round to what the plates make, and each set shows its plates. */
    val barbell = all.filter { it.equipment == Equipment.Barbell }.mapTo(HashSet()) { it.id }

    /** Moves done one side at a time. A custom move is never one. */
    val oneSided = all.filter { it.oneSided }.mapTo(HashSet()) { it.id }

    /** Moves held still, logged in seconds. A custom move is never one. */
    val hold = all.filter { it.hold }.mapTo(HashSet()) { it.id }
}

/** One exercise slot in a program day. Cycle programs use [Tier.CYCLE] for every slot; custom splits use [Tier.CUSTOM] with a [wave]. */
data class Slot(val ex: String, val tier: Tier, val wave: Wave? = null)

data class ProgramDay(val id: String, val title: String, val slots: List<Slot>)

/** [from] is set only on a custom split: the built-in preset it was copied from, which takes over if the split is deleted in use. */
data class Program(val id: String, val name: String, val days: List<ProgramDay>, val from: String? = null) {
    /** GZCLP runs the T1/T2/T3 engine; every other program runs the 3-week cycle. */
    val gzclp: Boolean get() = id == Programs.GZCLP
    val custom: Boolean get() = from != null
    fun day(id: String): ProgramDay? = days.firstOrNull { it.id == id }

    /** What a custom split must hold: a name, at least one day, unique day ids, and per day distinct exercises with valid waves. Days may be empty. */
    val validSplit: Boolean get() = custom && name.isNotBlank() && days.isNotEmpty() && days.distinctBy { it.id }.size == days.size &&
        days.all { d -> d.id.isNotBlank() && d.title.isNotBlank() && d.slots.distinctBy { it.ex }.size == d.slots.size && d.slots.all { it.tier == Tier.CUSTOM && it.wave?.valid == true } }
}

object Programs {
    const val GZCLP = "gzclp"

    private fun gz(id: String, t1: String, t2: String, t3: String) =
        ProgramDay(id, "Workout $id", listOf(Slot(t1, Tier.T1), Slot(t2, Tier.T2), Slot(t3, Tier.T3)))

    private fun day(id: String, title: String, vararg ex: String) = ProgramDay(id, title, ex.map { Slot(it, Tier.CYCLE) })

    val all = listOf(
        Program(
            GZCLP, "GZCLP",
            listOf(
                gz("A1", "squat", "bench", "lat_pulldown"),
                gz("B1", "ohp", "deadlift", "dumbbell_row"),
                gz("A2", "bench", "squat", "lat_pulldown"),
                gz("B2", "deadlift", "ohp", "dumbbell_row"),
            ),
        ),
        Program(
            "bro", "Bro split",
            listOf(
                day("chest", "Chest", "bench", "incline_db_press", "chest_fly"),
                day("back", "Back", "deadlift", "barbell_row", "lat_pulldown", "seated_cable_row"),
                day("shoulders", "Shoulders", "ohp", "lateral_raise", "rear_delt_fly", "face_pull"),
                day("legs", "Legs", "squat", "romanian_deadlift", "leg_press", "leg_curl", "calf_raise"),
                day("arms", "Arms", "barbell_curl", "tricep_pushdown", "hammer_curl", "overhead_tricep_extension"),
            ),
        ),
        Program(
            "ppl", "Push, pull, legs",
            listOf(
                day("push_a", "Push A", "bench", "ohp", "lateral_raise", "tricep_pushdown"),
                day("pull_a", "Pull A", "deadlift", "lat_pulldown", "seated_cable_row", "face_pull", "barbell_curl"),
                day("legs_a", "Legs A", "squat", "romanian_deadlift", "leg_curl", "calf_raise"),
                day("push_b", "Push B", "incline_db_press", "ohp", "chest_fly", "overhead_tricep_extension"),
                day("pull_b", "Pull B", "barbell_row", "lat_pulldown", "rear_delt_fly", "hammer_curl"),
                day("legs_b", "Legs B", "leg_press", "romanian_deadlift", "leg_extension", "calf_raise"),
            ),
        ),
        Program(
            "upper_lower", "Upper, lower",
            listOf(
                day("upper_a", "Upper A", "bench", "barbell_row", "ohp", "lat_pulldown", "barbell_curl"),
                day("lower_a", "Lower A", "squat", "romanian_deadlift", "leg_curl", "calf_raise"),
                day("upper_b", "Upper B", "incline_db_press", "seated_cable_row", "lateral_raise", "tricep_pushdown", "hammer_curl"),
                day("lower_b", "Lower B", "deadlift", "leg_press", "leg_extension", "calf_raise"),
            ),
        ),
        Program(
            "full_body", "Full body",
            listOf(
                day("a", "Full body A", "squat", "bench", "barbell_row", "face_pull"),
                day("b", "Full body B", "deadlift", "ohp", "lat_pulldown", "barbell_curl"),
                day("c", "Full body C", "leg_press", "incline_db_press", "seated_cable_row", "tricep_pushdown"),
            ),
        ),
        Program(
            "chest_back_legs", "Chest, back, legs",
            listOf(
                day("chest", "Chest", "bench", "incline_db_press", "chest_fly", "tricep_pushdown"),
                day("back", "Back", "deadlift", "barbell_row", "lat_pulldown", "barbell_curl"),
                day("legs", "Legs", "squat", "romanian_deadlift", "leg_press", "calf_raise"),
            ),
        ),
        Program(
            "chest_back_arms_legs", "Chest and back, arms, legs",
            listOf(
                day("chest_back", "Chest and back", "bench", "lat_pulldown", "chest_fly", "barbell_row"),
                day("arms", "Arms", "ohp", "lateral_raise", "barbell_curl", "tricep_pushdown", "hammer_curl", "overhead_tricep_extension"),
                day("legs", "Legs", "squat", "romanian_deadlift", "leg_press", "leg_curl", "calf_raise"),
            ),
        ),
    )

    /** The built-in program [id], or GZCLP for an id it does not know. Custom splits live in the log: see AppState.programOf. */
    fun of(id: String): Program = all.firstOrNull { it.id == id } ?: all.first()
}
