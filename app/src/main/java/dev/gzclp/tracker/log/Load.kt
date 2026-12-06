package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Equipment
import dev.gzclp.tracker.engine.Ladders
import dev.gzclp.tracker.engine.round5
import java.time.OffsetDateTime
import kotlin.math.abs

/**
 * Default bodyweight factors per spec: approximations for effective load.
 * pull-up / chin-up / muscle-up: 1.0
 * dip: 0.95
 * push-up: 0.65
 * inverted row: 0.5
 * pistol squat: 0.8
 * handstand press (handstand push-up): 0.9
 */
val DEFAULT_BODYWEIGHT_FACTORS: Map<String, Double> = mapOf(
    "pull_up" to 1.0,
    "chin_up" to 1.0,
    "muscle_up" to 1.0,
    "dip" to 0.95,
    "push_up" to 0.65,
    "inverted_row" to 0.5,
    "pistol_squat" to 0.8,
    "handstand_press" to 0.9,
    "incline_push_up" to 0.48,
    "knee_push_up" to 0.49,
    "diamond_push_up" to 0.65,
    "archer_push_up" to 0.65,
    "pike_push_up" to 0.74,
    "elevated_pike_push_up" to 0.8,
    "wall_handstand_push_up" to 0.9,
    "scapular_pull_up" to 1.0,
    "negative_pull_up" to 1.0,
    "l_sit_pull_up" to 1.0,
    "archer_pull_up" to 1.0,
    "bench_dip" to 0.6,
    "ring_dip" to 0.95,
    "bodyweight_squat" to 0.88,
    "bulgarian_split_squat" to 0.84,
    "shrimp_squat" to 0.8,
    "glute_bridge" to 0.4,
    "nordic_curl" to 0.88,
    "hanging_knee_raise" to 0.32,
    "hanging_leg_raise" to 0.32,
    "toes_to_bar" to 0.32,
    "ab_wheel_rollout" to 0.5,
    "one_arm_push_up" to 0.65,
    "one_arm_pull_up" to 1.0,
    "side_plank" to 0.65,
    "wall_sit" to 0.88,
    "dead_hang" to 1.0,
    "flexed_arm_hang" to 1.0,
    "l_sit" to 1.0,
    "hollow_hold" to 0.5,
    "superman_hold" to 0.5,
    "wall_handstand_hold" to 0.9,
    "glute_bridge_hold" to 0.4,
    "plank" to 0.65,
)

/** The default bodyweight factor for a calisthenics move or its weighted_ / assisted_ variant. */
fun defaultBodyweightFactor(exercise: String): Double? =
    DEFAULT_BODYWEIGHT_FACTORS[exercise.lowercase().trim().replace('-', '_').removePrefix("weighted_").removePrefix("assisted_")]

/** Whether the given exercise ID or name is a calisthenics movement. */
fun isCalisthenics(exercise: String): Boolean = defaultBodyweightFactor(exercise) != null

private val catalogGear = Catalog.all.mapNotNull { m -> m.equipment?.let { m.id to it } }.toMap()

/** A custom exercise's equipment by whole words in its id, as [Muscles.of] reads muscles: "cable_kickback" is a cable move. */
private val gearWords: List<Pair<Set<String>, Equipment>> = listOf(
    setOf("barbell", "bb", "ez") to Equipment.Barbell,
    setOf("dumbbell", "dumbbells", "db") to Equipment.Dumbbell,
    setOf("cable", "cables", "rope", "pulley") to Equipment.Cable,
    setOf("machine", "smith", "sled") to Equipment.Machine,
    setOf("bodyweight", "bw", "calisthenics") to Equipment.Bodyweight,
)

/**
 * What [exercise] is done with: a catalog move's own equipment, bodyweight for a move with a bodyweight factor, else read from
 * the words of a custom id, and [Equipment.Other] when none say.
 */
fun equipmentOf(exercise: String): Equipment {
    catalogGear[exercise]?.let { return it }
    if (isCalisthenics(exercise)) return Equipment.Bodyweight
    val words = exercise.lowercase().split('_', '-', ' ').toSet()
    return gearWords.firstOrNull { (keys, _) -> keys.any { it in words } }?.second ?: Equipment.Other
}

/**
 * Effective bodyweight factor: uses explicit [meta] factor if present,
 * or meta's parent default factor, or the exercise default factor.
 */
fun bodyweightFactor(exercise: String, meta: ExerciseMeta? = null): Double? =
    meta?.bodyweightFactor ?: (meta?.parent?.let { defaultBodyweightFactor(it) }) ?: defaultBodyweightFactor(exercise)

/** Whether [exercise]'s weight is help: an assisted_ move, or a custom move whose [meta] parent is one, as [bodyweightFactor] follows it. */
fun isAssisted(exercise: String, meta: ExerciseMeta? = null): Boolean = exercise.startsWith("assisted_") || meta?.parent?.startsWith("assisted_") == true

/** What a bodyweight move's weight field adds to the body weight: an [isAssisted] move's is help, so it counts against it. */
fun signedAdded(exercise: String, weight: Double, meta: ExerciseMeta? = null): Double = if (isAssisted(exercise, meta)) -weight else weight

/**
 * The load a set of [exercise] moved: [weightLb] for a loaded move; for a bodyweight move
 * `factor * (body weight in effect that day) + added weight`, where [addedLb] (negative for help) falls back to the weight
 * field read by [signedAdded]. An [isAssisted] move's help always counts against the body weight, whatever sign an older
 * event stored it with. Null for a bodyweight move with no body weight on record: its added weight alone is not a load.
 */
fun effectiveLoad(
    exercise: String,
    weightLb: Double,
    addedLb: Double?,
    bodyweightLb: Double?,
    meta: ExerciseMeta? = null,
): Double? {
    val factor = bodyweightFactor(exercise, meta) ?: return weightLb
    val added = addedLb ?: weightLb
    return factor * (bodyweightLb ?: return null) + if (isAssisted(exercise, meta)) -abs(added) else added
}

/**
 * The load [this] set moved, by [effectiveLoad]. [dayBodyWeight], the weigh-in in effect on the set's day, stands in for a set
 * with no snapshot of its own: one logged before sets kept it, or a custom move that is bodyweight only by its [meta].
 */
fun SetLogged.load(meta: Map<String, ExerciseMeta>, dayBodyWeight: Double?): Double? =
    effectiveLoad(exercise, weight.toDouble(), addedLb, bodyweightLb ?: dayBodyWeight, meta[exercise])

/** The weight field that makes [load] for [exercise], to 5 lb and never below 0: help for an assisted_ move, added weight for another bodyweight move. */
fun weightFieldFor(exercise: String, load: Double, bodyweightLb: Double?, meta: ExerciseMeta? = null): Int? {
    val factor = bodyweightFactor(exercise, meta) ?: return round5(load)
    return round5(signedAdded(exercise, load - factor * (bodyweightLb ?: return null), meta)).coerceAtLeast(0)
}

/** Snapshot the bodyweight in effect for an entry timestamp. */
fun AppState.snapshotBodyweight(at: OffsetDateTime): Double? =
    dailyBodyWeight().inEffect(at.toLocalDate())

/** Progression recommendations for bodyweight movements. */
sealed interface CalisthenicsProgression {
    val suggestion: String

    data class AddReps(val currentReps: List<Int>) : CalisthenicsProgression {
        override val suggestion: String
            get() = "Add reps up to 3×12"
    }

    /** [assisted]: the weight is help, so the next step is less of it. */
    data class NextVariation(val addedLb: Int = 5, val harderMove: String?, val assisted: Boolean = false) : CalisthenicsProgression {
        override val suggestion: String
            get() = (if (assisted) "Suggest $addedLb lb less help" else "Suggest +$addedLb lb") + (harderMove?.let { " or $it" } ?: "")
    }
}

/** Next harder variation for bodyweight movements: the next step on the move's ladder, else the older suggestions. */
fun harderVariation(exercise: String): String? {
    val clean = exercise.lowercase().trim().replace('-', '_')
    Ladders.next(clean)?.let { next ->
        val name = Catalog.all.first { it.id == next }.name
        return if (name.getOrNull(1)?.isLowerCase() == true) name.replaceFirstChar { it.lowercase() } else name
    }
    return when (clean) {
        "assisted_push_up" -> "push-up"
        "assisted_chin_up" -> "chin-up"
        "assisted_inverted_row" -> "inverted row"
        "assisted_muscle_up" -> "muscle-up"
        "pistol_squat" -> "weighted pistol squat"
        "muscle_up" -> "weighted muscle-up"
        else -> null
    }
}

/**
 * Progression logic:
 * Add reps up to 3x12, then suggest +5 lb (5 lb less help for an assisted move) or the next harder variation.
 */
fun calisthenicsProgression(
    exercise: String,
    sets: List<SetLogged>,
    meta: ExerciseMeta? = null,
): CalisthenicsProgression {
    val done = sets.filter { it.actualReps > 0 }
    val repsList = done.map { it.actualReps }
    val hit3x12 = repsList.size >= 3 && repsList.takeLast(3).all { it >= 12 }
    return if (hit3x12) {
        CalisthenicsProgression.NextVariation(
            addedLb = 5,
            harderMove = harderVariation(exercise),
            assisted = isAssisted(exercise, meta),
        )
    } else {
        CalisthenicsProgression.AddReps(repsList)
    }
}
