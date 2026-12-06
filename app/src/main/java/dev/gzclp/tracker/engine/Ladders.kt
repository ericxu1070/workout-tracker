package dev.gzclp.tracker.engine

/** Bodyweight moves in the order to learn them, easiest first, each move in one ladder: its page names the step before it and the one after. */
object Ladders {
    val all: List<List<String>> = listOf(
        listOf("incline_push_up", "knee_push_up", "push_up", "diamond_push_up", "archer_push_up", "one_arm_push_up"),
        listOf("pike_push_up", "elevated_pike_push_up", "wall_handstand_push_up", "handstand_press"),
        listOf(
            "inverted_row", "scapular_pull_up", "negative_pull_up", "assisted_pull_up", "chin_up", "pull_up",
            "l_sit_pull_up", "archer_pull_up", "muscle_up", "one_arm_pull_up",
        ),
        listOf("bench_dip", "assisted_dip", "dip", "ring_dip"),
        listOf("bodyweight_squat", "bulgarian_split_squat", "shrimp_squat", "assisted_pistol_squat", "pistol_squat"),
        listOf("hanging_knee_raise", "hanging_leg_raise", "toes_to_bar"),
    )

    /** The step [id] stands for: itself on a ladder, else the move it assists or weights ("weighted_dip" is "dip"), else null. */
    fun step(id: String): String? =
        listOf(id, id.removePrefix("assisted_"), id.removePrefix("weighted_")).firstOrNull { s -> all.any { s in it } }

    /** The ladder that holds [id] or the move it assists or weights, or null for a move in none. */
    fun of(id: String): List<String>? = step(id)?.let { s -> all.first { s in it } }

    /** The step after [id] in its own ladder, or null at the top or outside one. */
    fun next(id: String): String? = all.firstOrNull { id in it }?.let { it.getOrNull(it.indexOf(id) + 1) }
}
