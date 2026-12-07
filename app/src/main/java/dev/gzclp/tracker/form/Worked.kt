package dev.gzclp.tracker.form

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.Muscles

/** The muscles a move works, lit on its figure in the accent: what it trains at full strength, what helps at [HELPS]. */
object Worked {
    /** How strongly a muscle that only helps lights, against one the move trains. */
    const val HELPS = 0.4

    /** How strongly the muscles light at the start of the rep, against the far end, where they light full. */
    const val FLOOR = 0.6f

    /**
     * How strongly the muscles light [d] of the way through a rep at [tempo]: rising with the rep to full at its far end, for a
     * figure that is [moving]. A still figure, a flow (which has no far end) and a hold (no way out or back) light full.
     */
    fun strength(tempo: Tempo, d: Double, moving: Boolean): Float =
        if (!moving || tempo.flows || tempo.out + tempo.back <= 0) 1f else FLOOR + (1 - FLOOR) * d.toFloat().coerceIn(0f, 1f)

    /**
     * Where each muscle sits on the figure's left, each spot fading out over its own reach in metres; every one is mirrored
     * onto the right but on a one-sided move ([spots]). Small reaches, several along a long muscle, so the front of a limb lights without its back.
     */
    val SPOTS: Map<Muscle, List<Spot>> = Muscle.entries.associateWith { m ->
        fun s(b: Bone, x: Double, y: Double, z: Double, r: Double) = Spot(b, V(x, y, z), r)
        when (m) {
            Muscle.CHEST -> listOf(s(Bone.CHEST, 0.08, 0.17, 0.1, 0.15), s(Bone.CHEST, 0.12, 0.2, 0.08, 0.1))
            Muscle.SHOULDERS -> listOf(s(Bone.ARM_L, 0.02, 0.05, 0.03, 0.11))
            Muscle.REAR_DELTS -> listOf(s(Bone.ARM_L, 0.0, 0.05, -0.04, 0.1))
            Muscle.BICEPS -> listOf(s(Bone.ARM_L, 0.0, 0.13, 0.045, 0.09), s(Bone.ARM_L, 0.0, 0.21, 0.04, 0.09))
            Muscle.TRICEPS -> listOf(s(Bone.ARM_L, 0.0, 0.12, -0.045, 0.09), s(Bone.ARM_L, 0.0, 0.21, -0.04, 0.09))
            Muscle.FOREARMS -> listOf(s(Bone.FOREARM_L, 0.0, 0.06, 0.0, 0.1), s(Bone.FOREARM_L, 0.0, 0.14, 0.0, 0.09))
            Muscle.ABS -> listOf(s(Bone.WAIST, 0.0, 0.05, 0.1, 0.11), s(Bone.WAIST, 0.0, 0.15, 0.1, 0.11), s(Bone.CHEST, 0.0, 0.05, 0.1, 0.09))
            Muscle.OBLIQUES -> listOf(s(Bone.WAIST, 0.13, 0.07, 0.02, 0.12), s(Bone.WAIST, 0.13, 0.17, 0.02, 0.11))
            Muscle.TRAPS -> listOf(s(Bone.CHEST, 0.07, 0.27, -0.05, 0.11), s(Bone.NECK, 0.0, 0.0, -0.05, 0.07))
            Muscle.UPPER_BACK -> listOf(s(Bone.CHEST, 0.08, 0.16, -0.1, 0.14), s(Bone.CHEST, 0.13, 0.07, -0.06, 0.12))
            Muscle.LOWER_BACK -> listOf(s(Bone.WAIST, 0.04, 0.08, -0.1, 0.11))
            Muscle.GLUTES -> listOf(s(Bone.PELVIS, 0.08, -0.03, -0.11, 0.14))
            Muscle.QUADS -> listOf(s(Bone.THIGH_L, 0.0, 0.12, 0.07, 0.11), s(Bone.THIGH_L, 0.0, 0.25, 0.06, 0.1), s(Bone.THIGH_L, 0.0, 0.35, 0.05, 0.08))
            Muscle.HAMSTRINGS -> listOf(s(Bone.THIGH_L, 0.0, 0.14, -0.07, 0.11), s(Bone.THIGH_L, 0.0, 0.27, -0.06, 0.1))
            Muscle.ADDUCTORS -> listOf(s(Bone.THIGH_L, 0.07, 0.08, 0.0, 0.1), s(Bone.THIGH_L, 0.06, 0.2, 0.0, 0.09))
            Muscle.CALVES -> listOf(s(Bone.SHIN_L, 0.0, 0.11, -0.05, 0.1), s(Bone.SHIN_L, 0.0, 0.2, -0.04, 0.09))
        }
    }

    /** The muscles that run down the middle of the trunk, lit on both sides of it even when one side works. */
    val MIDLINE = setOf(Muscle.ABS, Muscle.LOWER_BACK)

    /** [muscles] lit at [weight]: on both sides, or for a move that works one [side] ([L] or [R]) on that side alone but the [MIDLINE]. */
    fun spots(muscles: Collection<Muscle>, weight: Double, side: Int = 0) = muscles.flatMap { m ->
        SPOTS.getValue(m).flatMap { if (side == 0 || m in MIDLINE) listOf(it, it.mirrored()) else listOf(if (side == L) it else it.mirrored()) }
    }.map { Spot(it.bone, it.at, it.reach, weight) }

    private val made = HashMap<String, Focus?>()

    /**
     * What exercise [id] works as its figure lights it, per [Muscles.of]; null for a move that names no muscle, which draws plain.
     * A hold's is [Focus.held]: it does not move, so it lights full from the start. A move done one side at a time lights the
     * side its figure works ([Motion.side]).
     */
    fun of(id: String): Focus? = synchronized(made) { made.getOrPut(id) {
        Muscles.of(id)?.takeIf { it.primary.isNotEmpty() }?.let { t ->
            val side = Motions.resolve(id)?.let { Motions.of(it).side } ?: 0
            Focus(0.1, *(spots(t.primary, 1.0, side) + spots(t.secondary - t.primary.toSet(), HELPS, side)).toTypedArray(), worked = true, held = id in Catalog.hold)
        }
    } }
}
