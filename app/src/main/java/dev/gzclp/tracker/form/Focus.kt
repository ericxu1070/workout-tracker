package dev.gzclp.tracker.form

import kotlin.concurrent.withLock

/**
 * A point where a stretch is felt or a muscle works: [at] in [bone]'s frame, for the figure standing in [STAR]. [reach], when
 * above 0, is its own in place of its [Focus]'s, and [weight] how strongly it lights, 0..1. A hanging limb's +x points to the
 * figure's right ([Frame.x] is y × z), so on a left arm or leg +x faces the body and the other limb, and -x its outside.
 */
class Spot(val bone: Bone, val at: V, val reach: Double = 0.0, val weight: Double = 1.0) {
    /** The same point on the other half of the body. */
    fun mirrored() = Spot(bone.mirrored(), V(-at.x, at.y, at.z), reach, weight)
}

private fun Bone.mirrored() = when {
    name.endsWith("_L") -> Bone.valueOf(name.dropLast(1) + "R")
    name.endsWith("_R") -> Bone.valueOf(name.dropLast(1) + "L")
    else -> this
}

/**
 * The figure with its arms straight out and its legs apart: distances in it run along the body, so a hand resting on a
 * shin, or one leg beside the other, sits far from it.
 */
private val STAR = Poser().apply {
    pelvis(V(0.0, STAND, 0.0))
    for (s in SIDES) {
        arm(s, raise = 90.0, plane = 0.0)
        leg(s, raise = 35.0, plane = 0.0)
    }
}

/** Held while any focus poses the [STAR]. */
private val SHARES = java.util.concurrent.locks.ReentrantLock()

/**
 * Where a stretch is felt or a move works: each of its [spots] at its weight within half of its reach (the spot's own, or
 * [reach]), fading smoothly to nothing a reach away. Each surface's shares are worked out once, on the [STAR], so they
 * follow the body through any pose. A [worked] one lights the muscles a move works, in a purer accent than a stretch's.
 */
class Focus(val reach: Double, vararg val spots: Spot, val worked: Boolean = false, val held: Boolean = false) {
    private val points = spots.map { STAR[it.bone].at(it.at.x, it.at.y, it.at.z) }
    private val reaches = spots.map { if (it.reach > 0) it.reach else reach }
    private val made = HashMap<Pair<Mesh, Bone>, FloatArray>()

    /** How strongly the point [p] of the [STAR] feels the stretch, 0..1. */
    fun at(p: V) = spots.indices.maxOf { spots[it].weight * jerk(2 * (1 - (p - points[it]).len / reaches[it])) }

    /** Each vertex's share, 0..1, of [skin] bent by [bones]. */
    fun of(skin: Skin, bones: Array<Bone>): FloatArray = made.getOrPut(skin.mesh to bones[0]) {
        val pos = FloatArray(skin.mesh.verts * 3)
        skin.pose(STAR, bones, pos)
        FloatArray(skin.mesh.verts) { at(V(pos[it * 3].toDouble(), pos[it * 3 + 1].toDouble(), pos[it * 3 + 2].toDouble())).toFloat() }
    }

    /** Each vertex's share, 0..1, of [bone]'s own rigid [mesh]. */
    fun of(mesh: Mesh, bone: Bone): FloatArray = made.getOrPut(mesh to bone) {
        val out = FloatArray(mesh.verts)
        var i = 0
        mesh.each(STAR[bone]) { x, y, z -> out[i++] = at(V(x, y, z)).toFloat() }
        out
    }

    /**
     * Each vertex's share, 0..1, of the [Figure] mesh in the body it wears; worked out once, on whichever thread asks first.
     * Every focus poses the one [STAR], so they take turns.
     */
    val figure: FloatArray get() = figures[Figure.shape] ?: SHARES.withLock { figures.getOrPut(Figure.shape) {
        val pos = FloatArray(Figure.mesh.verts * 3)
        Figure.pose(STAR, pos)
        FloatArray(Figure.mesh.verts) { at(V(pos[it * 3].toDouble(), pos[it * 3 + 1].toDouble(), pos[it * 3 + 2].toDouble())).toFloat() }
    } }
    private val figures = java.util.concurrent.ConcurrentHashMap<String, FloatArray>()

    /** [figure], or null while another thread works shares out, so a frame never waits on it. */
    fun figureNow(): FloatArray? = figures[Figure.shape] ?: if (SHARES.tryLock()) try { figure } finally { SHARES.unlock() } else null

    companion object {
        /** The same spot on both sides of the body, for a stretch that works both at once. */
        fun both(reach: Double, spot: Spot) = Focus(reach, spot, spot.mirrored())
    }
}
