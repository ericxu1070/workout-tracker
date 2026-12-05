package dev.gzclp.tracker.engine

/** Bodyweight moves in the order to learn them, easiest first, each move in one ladder: its page names the step before it and the one after. */
object Ladders {
    val all: List<List<String>> = listOf(
        listOf("incline_push_up", "knee_push_up", "push_up", "diamond_push_up", "archer_push_up"),
        listOf("pike_push_up", "handstand_press"),
        listOf("inverted_row", "scapular_pull_up", "negative_pull_up", "pull_up", "l_sit_pull_up", "archer_pull_up", "muscle_up"),
        listOf("bench_dip", "dip", "ring_dip"),
        listOf("bodyweight_squat", "bulgarian_split_squat", "shrimp_squat", "pistol_squat"),
        listOf("glute_bridge", "nordic_curl"),
        listOf("hanging_knee_raise", "hanging_leg_raise", "toes_to_bar"),
    )

    /** The ladder that holds [id], or null for a move in none. */
    fun of(id: String): List<String>? = all.firstOrNull { id in it }

    /** The step after [id] in its ladder, or null at the top or outside one. */
    fun next(id: String): String? = of(id)?.let { it.getOrNull(it.indexOf(id) + 1) }
}
