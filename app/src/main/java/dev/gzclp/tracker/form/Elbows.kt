package dev.gzclp.tracker.form

import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Each part of a body's skin at rest as a stack of ellipses across its bone: rough, but quick to ask how deep a point lies
 * in it, which choosing where an elbow points asks many times ([buried]).
 */
internal class Hull private constructor() {
    // Per bone: where along it its first slice starts, and per slice the ellipse's centre and half-width across x, then z.
    private val from = DoubleArray(Bone.entries.size)
    private val slices = arrayOfNulls<DoubleArray>(Bone.entries.size)

    // Per bone: a ball round all its slices, its centre across x, along and across z, then its radius.
    private val ball = DoubleArray(Bone.entries.size * 4)

    /** Per side, every other vertex of the arm (upper arm, forearm, hand), and which of the three it follows. */
    val arm: Array<IntArray>
    val part: Array<IntArray>

    init {
        val mesh = Figure.mesh; val lead = Figure.lead; val pos = mesh.pos
        for (b in Bone.entries) {
            val r = Figure.REST[b]
            val pts = (0 until mesh.verts).filter { lead[it] == b.ordinal }.map { i ->
                val v = V(pos[i * 3].toDouble(), pos[i * 3 + 1].toDouble(), pos[i * 3 + 2].toDouble()) - r.o
                doubleArrayOf(v dot r.x, v dot r.y, v dot r.z)
            }
            if (pts.isEmpty()) continue
            val lo = pts.minOf { it[1] }
            val n = floor((pts.maxOf { it[1] } - lo) / SLICE).toInt() + 1
            val box = Array(n) { doubleArrayOf(1e9, -1e9, 1e9, -1e9) }
            for (q in pts) box[((q[1] - lo) / SLICE).toInt()].let { it[0] = min(it[0], q[0]); it[1] = max(it[1], q[0]); it[2] = min(it[2], q[2]); it[3] = max(it[3], q[2]) }
            // A slice no vertex fell in takes its neighbour's.
            for (k in 1 until n) if (box[k][0] > box[k][1]) box[k] = box[k - 1]
            for (k in n - 2 downTo 0) if (box[k][0] > box[k][1]) box[k] = box[k + 1]
            from[b.ordinal] = lo
            val ends = (0..2).map { a -> pts.minOf { it[a] } to pts.maxOf { it[a] } }
            for (a in 0..2) ball[b.ordinal * 4 + a] = (ends[a].first + ends[a].second) / 2
            ball[b.ordinal * 4 + 3] = sqrt(ends.sumOf { sq((it.second - it.first) / 2 + 0.005) })
            slices[b.ordinal] = DoubleArray(n * 4) { j ->
                val c = box[j / 4]
                when (j % 4) { 0 -> (c[0] + c[1]) / 2; 1 -> max((c[1] - c[0]) / 2, 0.005); 2 -> (c[2] + c[3]) / 2; else -> max((c[3] - c[2]) / 2, 0.005) }
            }
        }
        val parts = SIDES.map { s -> listOf(Bone.arm(s), Bone.forearm(s), Bone.hand(s)).map { it.ordinal } }
        arm = Array(2) { k -> (0 until mesh.verts step 2).filter { lead[it] in parts[k] }.toIntArray() }
        part = Array(2) { k -> IntArray(arm[k].size) { parts[k].indexOf(lead[arm[k][it]]) } }
    }

    /** Whether the skin of bone [b] posed on [f] can reach into the box from [lo] to [hi]. */
    fun near(b: Int, f: Frame, lo: DoubleArray, hi: DoubleArray): Boolean {
        if (slices[b] == null) return false
        val c = f.at(ball[b * 4], ball[b * 4 + 1], ball[b * 4 + 2])
        val out = sq(max(0.0, max(lo[0] - c.x, c.x - hi[0]))) + sq(max(0.0, max(lo[1] - c.y, c.y - hi[1]))) + sq(max(0.0, max(lo[2] - c.z, c.z - hi[2])))
        return out < sq(ball[b * 4 + 3])
    }

    /** How deep, in metres, the point [x], [y], [z] lies in the skin of bone [b] posed on [f]; 0 outside it. */
    fun depth(b: Int, f: Frame, x: Double, y: Double, z: Double): Double {
        val s = slices[b] ?: return 0.0
        val dx = x - f.o.x; val dy = y - f.o.y; val dz = z - f.o.z
        val k = floor((dx * f.y.x + dy * f.y.y + dz * f.y.z - from[b]) / SLICE).toInt()
        if (k < 0 || k * 4 >= s.size) return 0.0
        val u = (dx * f.x.x + dy * f.x.y + dz * f.x.z - s[k * 4]) / s[k * 4 + 1]
        val w = (dx * f.z.x + dy * f.z.y + dz * f.z.z - s[k * 4 + 2]) / s[k * 4 + 3]
        val r = sqrt(u * u + w * w)
        return if (r >= 1) 0.0 else (1 - r) * min(s[k * 4 + 1], s[k * 4 + 3])
    }

    companion object {
        private const val SLICE = 0.02
        private val HULLS = ConcurrentHashMap<String, Hull>()
        fun of(): Hull = HULLS.computeIfAbsent(Figure.shape) { Hull() }
    }
}

/** Per side, for the upper arm, forearm and hand, the parts of the rest of the body each can be buried in: none it shares a joint with, and no hand. */
private val INTO = SIDES.map { s ->
    val own = setOf(Bone.arm(s), Bone.forearm(s), Bone.hand(s), Bone.HAND_L, Bone.HAND_R)
    listOf(own + Bone.CHEST + Bone.NECK, own, own).map { skip -> Bone.entries.filter { it !in skip }.toTypedArray() }
}

/** How deep, in metres, a point lies in this piece of gear; 0 or less outside it. */
private fun Placed.deep(x: Double, y: Double, z: Double): Double {
    val f = frame
    val dx = x - f.o.x; val dy = y - f.o.y; val dz = z - f.o.z
    val lx = dx * f.x.x + dy * f.x.y + dz * f.x.z; val ly = dx * f.y.x + dy * f.y.y + dz * f.y.z; val lz = dx * f.z.x + dy * f.z.y + dz * f.z.z
    return when (mesh) {
        Body.rod -> minOf(sx - sqrt(lx * lx + lz * lz), ly, sy - ly)
        Body.ball -> sx - sqrt(dx * dx + dy * dy + dz * dz)
        else -> minOf(sx / 2 - abs(lx), sy / 2 - abs(ly), sz / 2 - abs(lz))
    }
}

/**
 * How deep the [s] arm's skin lies in the rest of the body, its gear and the floor, by [Hull]: the deepest point of each of
 * the upper arm, forearm and hand, in millimetres, summed, so one held where it must be does not hide another. A fist is
 * left out of the gear, as it closes round what it holds.
 */
internal fun Poser.buried(s: Int): Double {
    val h = Hull.of()
    val k = if (s == L) 0 else 1
    val p = posed
    Figure.pose(this, p, only = listOf(Bone.arm(s), Bone.forearm(s), Bone.hand(s)), verts = h.arm[k])
    val worst = DoubleArray(3)
    val into = INTO[k]
    val frames = Array(Bone.entries.size) { this[Bone.entries[it]] }
    val verts = h.arm[k]; val part = h.part[k]
    val fist = closed(s)
    // Only the parts of the body near each of the three are asked about its points.
    val lo = Array(3) { DoubleArray(3) { Double.MAX_VALUE } }
    val hi = Array(3) { DoubleArray(3) { -Double.MAX_VALUE } }
    for (j in verts.indices) for (a in 0..2) { val c = p[verts[j] * 3 + a].toDouble(); lo[part[j]][a] = min(lo[part[j]][a], c); hi[part[j]][a] = max(hi[part[j]][a], c) }
    val near = Array(3) { k -> into[k].filter { h.near(it.ordinal, frames[it.ordinal], lo[k], hi[k]) } }
    for (j in verts.indices) {
        val v = verts[j]
        val x = p[v * 3].toDouble(); val y = p[v * 3 + 1].toDouble(); val z = p[v * 3 + 2].toDouble()
        var d = max(0.0, -y)
        for (b in near[part[j]]) d = max(d, h.depth(b.ordinal, frames[b.ordinal], x, y, z))
        if (part[j] < 2 || !fist) for (g in gear) d = max(d, g.deep(x, y, z))
        worst[part[j]] = max(worst[part[j]], d)
    }
    return worst.sum() * 1000
}

private val ARM_JOINTS = listOf("elbow", "forearm", "wrist", "wrist side", "arm behind", "arm across")

/** How many degrees past what a person can do the [s] arm's joints are bent, summed. */
internal fun Poser.past(s: Int): Double {
    val a = angles()
    val n = if (s == L) " L" else " R"
    return ARM_JOINTS.sumOf { j -> val (lo, hi) = RANGE.getValue(j); val v = a.getValue(j + n); max(0.0, max(lo - v, v - hi)) }
}

/** What the [s] arm costs the pose: how deep it is buried, and how far its joints are past range, a degree as much as 25 mm. */
internal fun Poser.cost(s: Int) = buried(s) + 25 * past(s)
