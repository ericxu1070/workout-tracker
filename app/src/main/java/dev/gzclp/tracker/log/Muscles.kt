package dev.gzclp.tracker.log

import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** The muscles the muscle map shades, front and rear; [REAR_DELTS] is the deltoid seen from behind, [SHOULDERS] the one seen from the front. */
enum class Muscle(val label: String) {
    CHEST("Chest"), SHOULDERS("Front and side delts"), REAR_DELTS("Rear delts"), BICEPS("Biceps"), TRICEPS("Triceps"), FOREARMS("Forearms"),
    ABS("Abs"), OBLIQUES("Obliques"), TRAPS("Traps"), UPPER_BACK("Lats and upper back"), LOWER_BACK("Lower back"),
    GLUTES("Glutes"), QUADS("Quads"), HAMSTRINGS("Hamstrings"), ADDUCTORS("Adductors"), CALVES("Calves"),
}

/** The muscles a move works: [primary] are what it trains, [secondary] what helps. */
data class Targets(val primary: List<Muscle>, val secondary: List<Muscle> = emptyList())

/** A window's sets for one muscle: [sets] that worked it at all, and [load], each primary set 1 and each secondary set a half. */
data class MuscleWork(val sets: Int, val load: Double)

object Muscles {
    private fun t(primary: String, secondary: String = "") = Targets(list(primary), list(secondary))
    private fun list(s: String) = s.split(' ').filter { it.isNotEmpty() }.map { Muscle.valueOf(it) }

    /** Every catalog move; a weighted_ or assisted_ variant works what its base move does. */
    val catalog: Map<String, Targets> = mapOf(
        "squat" to t("QUADS GLUTES", "ADDUCTORS LOWER_BACK"),
        "bench" to t("CHEST", "SHOULDERS TRICEPS"),
        "deadlift" to t("LOWER_BACK HAMSTRINGS GLUTES", "QUADS TRAPS UPPER_BACK FOREARMS"),
        "ohp" to t("SHOULDERS", "TRICEPS TRAPS"),
        "barbell_row" to t("UPPER_BACK", "REAR_DELTS BICEPS LOWER_BACK"),
        "lat_pulldown" to t("UPPER_BACK", "BICEPS"),
        "dumbbell_row" to t("UPPER_BACK", "REAR_DELTS BICEPS"),
        "seated_cable_row" to t("UPPER_BACK", "REAR_DELTS BICEPS"),
        "incline_db_press" to t("CHEST", "SHOULDERS TRICEPS"),
        "chest_fly" to t("CHEST", "SHOULDERS"),
        "lateral_raise" to t("SHOULDERS", "TRAPS"),
        "rear_delt_fly" to t("REAR_DELTS", "UPPER_BACK"),
        "face_pull" to t("REAR_DELTS", "TRAPS UPPER_BACK"),
        "barbell_curl" to t("BICEPS", "FOREARMS"),
        "hammer_curl" to t("BICEPS FOREARMS"),
        "tricep_pushdown" to t("TRICEPS"),
        "overhead_tricep_extension" to t("TRICEPS"),
        "romanian_deadlift" to t("HAMSTRINGS GLUTES", "LOWER_BACK"),
        "leg_press" to t("QUADS", "GLUTES"),
        "leg_curl" to t("HAMSTRINGS", "CALVES"),
        "leg_extension" to t("QUADS"),
        "calf_raise" to t("CALVES"),
        "dumbbell_bench_press" to t("CHEST", "SHOULDERS TRICEPS"),
        "incline_bench_press" to t("CHEST", "SHOULDERS TRICEPS"),
        "close_grip_bench_press" to t("TRICEPS CHEST", "SHOULDERS"),
        "machine_chest_press" to t("CHEST", "SHOULDERS TRICEPS"),
        "pec_deck" to t("CHEST", "SHOULDERS"),
        "reverse_pec_deck" to t("REAR_DELTS", "UPPER_BACK TRAPS"),
        "cable_rear_delt_fly" to t("REAR_DELTS", "UPPER_BACK TRAPS"),
        "dumbbell_shoulder_press" to t("SHOULDERS", "TRICEPS TRAPS"),
        "machine_shoulder_press" to t("SHOULDERS", "TRICEPS"),
        "cable_lateral_raise" to t("SHOULDERS", "TRAPS"),
        "shrug" to t("TRAPS", "FOREARMS"),
        "t_bar_row" to t("UPPER_BACK", "REAR_DELTS BICEPS LOWER_BACK"),
        "chest_supported_row" to t("UPPER_BACK", "REAR_DELTS BICEPS"),
        "straight_arm_pulldown" to t("UPPER_BACK", "TRICEPS"),
        "dumbbell_curl" to t("BICEPS", "FOREARMS"),
        "preacher_curl" to t("BICEPS", "FOREARMS"),
        "incline_dumbbell_curl" to t("BICEPS", "FOREARMS"),
        "cable_curl" to t("BICEPS", "FOREARMS"),
        "skullcrusher" to t("TRICEPS"),
        "front_squat" to t("QUADS GLUTES", "ADDUCTORS UPPER_BACK"),
        "hack_squat" to t("QUADS", "GLUTES ADDUCTORS"),
        "lunge" to t("QUADS GLUTES", "HAMSTRINGS ADDUCTORS"),
        "hip_thrust" to t("GLUTES", "HAMSTRINGS"),
        "seated_calf_raise" to t("CALVES"),
        "hip_abduction" to t("GLUTES"),
        "hip_adduction" to t("ADDUCTORS"),
        "back_extension" to t("LOWER_BACK", "GLUTES HAMSTRINGS"),
        "cable_crunch" to t("ABS", "OBLIQUES"),
        "goblet_squat" to t("QUADS GLUTES", "ADDUCTORS"),
        "dumbbell_fly" to t("CHEST", "SHOULDERS"),
        "seated_leg_curl" to t("HAMSTRINGS", "CALVES"),
        "single_leg_deadlift" to t("HAMSTRINGS GLUTES", "LOWER_BACK ADDUCTORS"),
        "single_leg_calf_raise" to t("CALVES"),
        "single_arm_rear_delt_fly" to t("REAR_DELTS", "UPPER_BACK"),
        "single_arm_cable_rear_delt_fly" to t("REAR_DELTS", "UPPER_BACK TRAPS"),
        "single_arm_lateral_raise" to t("SHOULDERS", "TRAPS"),
        "single_arm_cable_lateral_raise" to t("SHOULDERS", "TRAPS"),
        "single_arm_cable_curl" to t("BICEPS", "FOREARMS"),
        "single_arm_dumbbell_curl" to t("BICEPS", "FOREARMS"),
        "push_up" to t("CHEST", "SHOULDERS TRICEPS ABS"),
        "pull_up" to t("UPPER_BACK", "BICEPS FOREARMS"),
        "chin_up" to t("UPPER_BACK BICEPS", "FOREARMS"),
        "dip" to t("CHEST TRICEPS", "SHOULDERS"),
        "muscle_up" to t("UPPER_BACK TRICEPS", "BICEPS CHEST"),
        "inverted_row" to t("UPPER_BACK", "BICEPS REAR_DELTS"),
        "pistol_squat" to t("QUADS GLUTES", "HAMSTRINGS ADDUCTORS"),
        "handstand_press" to t("SHOULDERS TRICEPS", "TRAPS UPPER_BACK"),
        "incline_push_up" to t("CHEST", "SHOULDERS TRICEPS"),
        "knee_push_up" to t("CHEST", "SHOULDERS TRICEPS"),
        "diamond_push_up" to t("TRICEPS CHEST", "SHOULDERS"),
        "archer_push_up" to t("CHEST", "SHOULDERS TRICEPS ABS"),
        "pike_push_up" to t("SHOULDERS", "TRICEPS TRAPS"),
        "elevated_pike_push_up" to t("SHOULDERS", "TRICEPS TRAPS"),
        "wall_handstand_push_up" to t("SHOULDERS", "TRICEPS TRAPS"),
        "scapular_pull_up" to t("UPPER_BACK", "TRAPS FOREARMS"),
        "negative_pull_up" to t("UPPER_BACK", "BICEPS FOREARMS"),
        "l_sit_pull_up" to t("UPPER_BACK", "BICEPS ABS"),
        "archer_pull_up" to t("UPPER_BACK", "BICEPS FOREARMS"),
        "bench_dip" to t("TRICEPS", "CHEST SHOULDERS"),
        "ring_dip" to t("CHEST TRICEPS", "SHOULDERS"),
        "bodyweight_squat" to t("QUADS GLUTES", "ADDUCTORS"),
        "bulgarian_split_squat" to t("QUADS GLUTES", "HAMSTRINGS ADDUCTORS"),
        "shrimp_squat" to t("QUADS GLUTES", "HAMSTRINGS"),
        "glute_bridge" to t("GLUTES", "HAMSTRINGS"),
        "nordic_curl" to t("HAMSTRINGS", "CALVES"),
        "hanging_knee_raise" to t("ABS", "FOREARMS"),
        "hanging_leg_raise" to t("ABS", "OBLIQUES FOREARMS"),
        "toes_to_bar" to t("ABS", "OBLIQUES UPPER_BACK"),
        "ab_wheel_rollout" to t("ABS", "UPPER_BACK SHOULDERS"),
        "one_arm_push_up" to t("CHEST", "SHOULDERS TRICEPS OBLIQUES"),
        "one_arm_pull_up" to t("UPPER_BACK", "BICEPS FOREARMS OBLIQUES"),
        "side_plank" to t("OBLIQUES", "ABS GLUTES SHOULDERS"),
        "wall_sit" to t("QUADS", "GLUTES ADDUCTORS"),
        "dead_hang" to t("FOREARMS", "UPPER_BACK"),
        "flexed_arm_hang" to t("UPPER_BACK BICEPS", "FOREARMS"),
        "l_sit" to t("ABS", "QUADS TRICEPS"),
        "hollow_hold" to t("ABS", "OBLIQUES QUADS"),
        "superman_hold" to t("LOWER_BACK", "GLUTES UPPER_BACK HAMSTRINGS"),
        "wall_handstand_hold" to t("SHOULDERS", "TRICEPS TRAPS ABS"),
        "glute_bridge_hold" to t("GLUTES", "HAMSTRINGS"),
        "plank" to t("ABS", "OBLIQUES SHOULDERS"),
    )

    /** A custom move by whole words in its id, checked in order (a leg curl is hamstrings, not quads or biceps); null when nothing matches. */
    private val words: List<Pair<List<String>, Targets>> = listOf(
        listOf("calf", "calves") to t("CALVES"),
        listOf("hamstring", "hamstrings", "rdl", "nordic") to t("HAMSTRINGS", "GLUTES"),
        listOf("glute", "glutes", "thrust", "bridge") to t("GLUTES", "HAMSTRINGS"),
        listOf("squat", "lunge", "lunges", "quad", "quads", "split") to t("QUADS GLUTES"),
        listOf("leg", "legs") to t("QUADS"),
        listOf("tricep", "triceps", "pushdown", "skullcrusher") to t("TRICEPS"),
        listOf("curl", "curls", "bicep", "biceps") to t("BICEPS", "FOREARMS"),
        listOf("bench", "chest", "fly", "flye", "pec", "dip", "dips") to t("CHEST", "SHOULDERS TRICEPS"),
        listOf("shrug", "shrugs", "trap", "traps") to t("TRAPS"),
        listOf("crunch", "plank", "ab", "abs", "core", "situp") to t("ABS", "OBLIQUES"),
        listOf("delt", "delts", "shoulder", "ohp", "raise") to t("SHOULDERS"),
        listOf("row", "pulldown", "pullup", "lat", "lats") to t("UPPER_BACK", "BICEPS"),
        listOf("oblique", "obliques", "twist") to t("OBLIQUES", "ABS"),
        listOf("back", "extension", "hyperextension") to t("LOWER_BACK"),
        listOf("wrist", "forearm", "forearms", "grip") to t("FOREARMS"),
    )

    fun of(exerciseId: String): Targets? {
        val id = exerciseId.lowercase().removePrefix("weighted_").removePrefix("assisted_")
        catalog[id]?.let { return it }
        val w = id.split('_', '-', ' ').toSet()
        if ("leg" in w && "curl" in w) return catalog["leg_curl"]
        return words.firstOrNull { (keys, _) -> keys.any { it in w } }?.second
    }

    /** Ten sets a week, the usual hypertrophy volume, is the least that shades a muscle fully, so a light week reads light. */
    const val FULL_SETS_PER_WEEK = 10.0

    /**
     * How dark each muscle shades over a window of [days] days (see [baselineDays]), 0..1: its sets against the most-worked
     * muscle's, or against ten sets a week scaled to the window when nothing reached that, so a heavy window still shows which muscles got the most.
     * Sets, not load, so a shade agrees with the map's scale and the count a tap shows.
     */
    fun levels(work: Map<Muscle, MuscleWork>, days: Long): Map<Muscle, Float> {
        val full = full(work, days)
        return work.mapValues { (it.value.sets / full).toFloat() }
    }

    /** The sets that shade a muscle fully over [days]: the scale [levels] measures against. */
    fun full(work: Map<Muscle, MuscleWork>, days: Long): Double = maxOf(work.values.maxOfOrNull { it.sets.toDouble() } ?: 0.0, FULL_SETS_PER_WEEK * days / 7)
}

/**
 * Each muscle's sets with reps from [from] to [to] (by the session's start day), the running session included.
 * Only lifting counts: stretching and cardio are left out, and so is a custom move whose id names no muscle.
 */
fun AppState.muscleWork(from: LocalDate, to: LocalDate): Map<Muscle, MuscleWork> {
    val sets = HashMap<Muscle, Int>()
    val load = HashMap<Muscle, Double>()
    // A top-sets line counts every set of its exercise.
    fun count(set: SetLogged) {
        if (!set.done) return
        val t = Muscles.of(set.exercise) ?: return
        val n = set.sets ?: 1
        for (m in t.primary) { sets.merge(m, n, Int::plus); load.merge(m, n.toDouble(), Double::plus) }
        for (m in t.secondary - t.primary.toSet()) { sets.merge(m, n, Int::plus); load.merge(m, n * 0.5, Double::plus) }
    }
    for (s in sessions) if (s.startedAt.toLocalDate() in from..to) s.sets.forEach(::count)
    active?.let { a -> if (a.startedAt.toLocalDate() in from..to) a.sets.values.forEach { count(it.event) } }
    return sets.mapValues { (m, n) -> MuscleWork(n, load.getValue(m)) }
}

/** The muscle map's span: today, this Monday-to-Sunday week, or this calendar month, as History's Week and Month mean them. */
enum class MuscleSpan { Day, Week, Month }

/** The muscle map's window over [span]; it ends [today]. */
fun muscleWindow(today: LocalDate, span: MuscleSpan): Pair<LocalDate, LocalDate> = when (span) {
    MuscleSpan.Day -> today
    MuscleSpan.Week -> mondayOf(today)
    MuscleSpan.Month -> today.withDayOfMonth(1)
} to today

/** The days [Muscles.levels] scales its baseline to: one for a day; a week or month so far, but at least a full week. */
fun baselineDays(span: MuscleSpan, window: Pair<LocalDate, LocalDate>): Long = if (span == MuscleSpan.Day) 1 else maxOf(days(window), 7)

/** Days in a window, both ends counted. */
fun days(window: Pair<LocalDate, LocalDate>): Long = ChronoUnit.DAYS.between(window.first, window.second) + 1
