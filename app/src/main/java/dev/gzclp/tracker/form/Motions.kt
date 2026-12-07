package dev.gzclp.tracker.form

import dev.gzclp.tracker.stretch.Pacing
import dev.gzclp.tracker.stretch.RepPosition
import dev.gzclp.tracker.stretch.StretchMove
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.min
import kotlin.math.sqrt

/** One rep's timing in seconds: [out] from the start position to the far end, a [pause] there, [back] again, then [rest] at the start. */
class Tempo(val out: Double, val pause: Double, val back: Double, val rest: Double, private val from: Double? = null) {
    val period = out + pause + back + rest

    /** True for a flow, which runs straight through its movement and never retraces it. */
    val flows: Boolean get() = from != null

    /** How far through the movement (0 the start position, 1 the far end) at [t] seconds into the loop. */
    fun at(t: Double): Double {
        // A flow never retraces itself: it runs straight through 0..1 once a period, starting at [from].
        if (from != null) return ((t / period + from) % 1 + 1) % 1
        var s = ((t % period) + period) % period
        if (s < out) return jerk(s / out)
        s -= out
        if (s < pause) return 1.0
        s -= pause
        return if (s < back) 1 - jerk(s / back) else 0.0
    }
}

/** The minimum-jerk curve people move along: smooth to start and stop, quickest in the middle; flat outside 0..1. */
fun jerk(x: Double): Double {
    val t = x.coerceIn(0.0, 1.0)
    return t * t * t * (10 - 15 * t + 6 * t * t)
}

/** [jerk] over the part of the movement from [a] to [b]: 0 before it, 1 after. */
fun phase(d: Double, a: Double, b: Double) = jerk((d - a) / (b - a))

/** A smooth curve through [keys] spaced evenly over d = 0..1 (Catmull-Rom), for moves with more than two positions. */
fun spline(d: Double, vararg keys: Double): Double {
    val n = keys.size - 1
    val x = d.coerceIn(0.0, 1.0) * n
    val i = min(x.toInt(), n - 1)
    val t = x - i
    val p0 = keys[maxOf(i - 1, 0)]; val p1 = keys[i]; val p2 = keys[i + 1]; val p3 = keys[min(i + 2, n)]
    return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t)
}

/** Every point the camera keeps in view, in world space: the body's skin, the gear it lifts and the gear marked [Placed.seen]. */
fun Poser.framed(block: (Double, Double, Double) -> Unit) {
    skin(Bone.entries, block = block)
    for (g in gear) if (g.held || g.seen) g.mesh.each(g.frame, g.sx, g.sy, g.sz, block)
}

/** Where the body's weight rests: over the planted feet, or under the hands when it hangs from (or presses on) them. */
private fun Poser.support(): V? = when {
    feet > 0 -> stance * (1.0 / feet)
    closed(L) && closed(R) -> (hand(L) + hand(R)) * 0.5
    else -> null
}

private const val STEPS = 32

/** The most, in degrees, an elbow or a flat hand turns from one solved step to the next ([Motion.elbows]). */
private const val TURN = 12.0

/**
 * One exercise or stretch. [build] poses the figure at a progress d from 0 (the start position) to 1 (the far end of the
 * movement) and [tempo] times a rep. [balance] moves the body so the centre of mass, load included, stays over the feet (or
 * under the hands of a hang); [ground] lowers the body until its lowest point rests on the floor. Both are solved once, here.
 * [yaw] is the camera bearing to open on when gear (a wall, a door frame) would hide the body from the usual front-left view.
 * [side] is the side that works in a move done one side at a time, as drawn ([L] or [R]), so only it lights ([Worked]); 0 for both.
 */
class Motion(val tempo: Tempo, val balance: Boolean = false, val ground: Boolean = false, val yaw: Float? = null, val side: Int = 0, private val build: Poser.(Double) -> Unit) {
    /** Per axis, the shift solved at each step. */
    private val fix: Array<DoubleArray>

    /**
     * How many steps the move is solved in: [STEPS], or for a long flow one every three quarters of a second, so a limb
     * that swings right round between two of them still has its twist followed the right way round.
     */
    private val steps = if (tempo.flows) maxOf(STEPS, (tempo.period / 0.75).toInt()) else STEPS

    /** Per step, the twist at each of the [Figure]'s twisting joints through the move, unbroken and centred on none (zero for the pieces). */
    private val twists = Array(steps + 1) { DoubleArray(Figure.JOINTS.size) }

    /** Per side, how far each elbow ([Poser.swivel]) and flat hand ([Poser.spin]) turns at each step, found by [elbows]. */
    private val swivels = Array(2) { DoubleArray(steps + 1) }
    private val spins = Array(2) { DoubleArray(steps + 1) }

    /** Where the camera looks and how far out it must sit to see the body and what it lifts in every pose, so the view never bobs. */
    val center = FloatArray(3)
    val radius: Float

    /** The most any one pose stands out from its own centre: for a flow, which moves about, less than [radius]. */
    private val reach: Float

    /** For a flow, the centre of each pose it is framed on, evenly through it, for [still]. */
    private val centers: Array<FloatArray>

    /** Poses [p] at progress [d]; [breath] (0..1) lifts the chest a little. */
    fun pose(p: Poser, d: Double, breath: Double = 0.0) {
        val x = d.coerceIn(0.0, 1.0) * steps
        val i = min(x.toInt(), steps - 1)
        p.breath = breath
        // A smooth curve through the solved steps: a straight run between them would turn a corner at each, and a knee
        // near straight shows the least corner in its hips' path as a snap.
        p.shift = V(spline(d, *fix[0]), spline(d, *fix[1]), spline(d, *fix[2]))
        for (j in p.twist.indices) p.twist[j] = lerp(twists[i][j], twists[i + 1][j], x - i)
        p.reset()
        for (k in 0..1) { p.swivel[k] = spline(d, *swivels[k]); p.spin[k] = spline(d, *spins[k]) }
        p.build(d)
        p.finish()
    }

    /**
     * Turns each elbow that [Poser.grip] or [Poser.palm] places about the line to its hand, and each hand laid flat about its
     * surface, the hand staying put, to where its arm lies least in the body and its joints are least past range
     * ([Poser.cost]): from where they were the step before, so each turns smoothly through the move. A pose already clear
     * keeps them as they were. A [bound] above 0 keeps both within it of the step before, so the elbow and hand are found
     * together at what they can reach: limited apart, one turned short of where its partner needs it leaves the pair worse
     * than either.
     */
    private fun elbows(p: Poser, d: Double, shift: V, bound: Double) {
        fun at() { p.breath = 0.0; p.shift = shift; p.reset(); p.build(d); p.finish() }
        for (side in 0..1) {
            val s = if (side == 0) L else R
            at()
            // A free arm has nothing to turn about; it starts from none when its hand is next placed.
            if (!p.reached[side]) { p.swivel[side] = 0.0; p.spin[side] = 0.0; continue }
            val was = doubleArrayOf(p.swivel[side], p.spin[side])
            val flat = !p.closed(s)
            // A turn away from the pose's own, or from the step before's, costs a little, so it turns only as far as it helps.
            fun turns() = (0..1).sumOf { j -> val v = if (j == 0) p.swivel[side] else p.spin[side]; 0.05 * abs(v) + 0.1 * abs(v - was[j]) }
            // A turn that leaves a hand short of its mark costs as much as a centimetre of arm in the body per tenth of a millimetre.
            fun cost() = p.cost(s) + turns() + 1e5 * p.strain
            val clear = p.cost(s) <= 1.0
            var low = cost()
            if (clear && was[0] == 0.0 && was[1] == 0.0) continue
            fun tryAt(j: Int, to: Double) {
                val v = if (bound > 0) to.coerceIn(was[j] - bound, was[j] + bound) else to
                val keep = if (j == 0) p.swivel[side] else p.spin[side]
                if (v == keep) return
                if (j == 0) p.swivel[side] = v else p.spin[side] = v
                at()
                val c = cost()
                if (c < low) low = c else if (j == 0) p.swivel[side] = keep else p.spin[side] = keep
            }
            // Clear where the step before left it, it only eases back toward no turn, as far as a step allows.
            if (clear && bound > 0) { tryAt(0, 0.0); tryAt(1, 0.0); continue }
            fun search(j: Int, wide: Double) {
                val from = if (j == 0) p.swivel[side] else p.spin[side]
                // Within reach of the step before: either end of that, then halfway back, then halfway again.
                if (bound > 0) {
                    var step = bound
                    repeat(3) { val b = if (j == 0) p.swivel[side] else p.spin[side]; tryAt(j, b - step); tryAt(j, b + step); step /= 2 }
                    return
                }
                // Every way round from one not yet turned; from one already turned, only near it, so it never flips.
                if (from == 0.0 && wide > 0) {
                    for (k in 1..6) { tryAt(j, -k * wide / 6); tryAt(j, k * wide / 6) }
                } else {
                    tryAt(j, 0.0); tryAt(j, from - 20); tryAt(j, from + 20)
                }
                var step = 10.0
                repeat(3) { val b = if (j == 0) p.swivel[side] else p.spin[side]; tryAt(j, b - step); tryAt(j, b + step); step /= 2 }
            }
            search(0, 120.0)
            if (flat) { val spun = p.spin[side]; search(1, 30.0); if (p.spin[side] != spun) search(0, 0.0) }
        }
        at()
    }

    private fun solve(p: Poser, d: Double): V {
        var shift = V.ZERO
        fun at(s: V) { p.breath = 0.0; p.shift = s; p.reset(); p.build(d); p.finish() }
        at(shift)
        if (balance) repeat(8) {
            val over = p.support() ?: return@repeat
            val c = p.com()
            shift += V(over.x - c.x, 0.0, over.z - c.z)
            at(shift)
        }
        if (ground) shift += V(0.0, -p.lowest(), 0.0)
        // The moves were set on the pieces, and a mesh is fuller: where its skin dips into the floor, the whole pose rises out
        // of it, the limbs still reaching for what they hold. Hands and feet are left out, as they are set on the floor, and
        // so is a pose the limbs hold up, which a rise would leave hanging from them. A grounded move already rests its skin
        // on the floor, and a dip under a millimetre is not worth solving the pose again.
        if (Figure.on && !ground) for (k in 0..1) {
            val near = SETTLES.filter { p.near(it) }
            if (near.isEmpty()) break
            val sink = -p.lowest(near)
            if (sink <= 0.001) break
            val held = p.strain
            at(shift + V(0.0, sink, 0.0))
            if (p.strain > held + 0.001) { at(shift); break }
            shift += V(0.0, sink, 0.0)
        }
        return shift
    }

    init {
        val p = Poser()
        val fixes = Array(steps + 1) { k ->
            solve(p, k.toDouble() / steps).also {
                if (Figure.on) {
                    elbows(p, k.toDouble() / steps, it, bound = if (k == 0) 0.0 else TURN)
                    for (side in 0..1) { swivels[side][k] = p.swivel[side]; spins[side][k] = p.spin[side] }
                }
            }
        }
        if (Figure.on) {
            // No elbow or hand turns faster than [TURN] a step, both ways through the move: [elbows] keeps to that, but a
            // free arm drops its turn at once.
            // A flow's last step is its first, so it turns on round from one to the other.
            val laps = if (tempo.flows) 2 else 1
            for (a in swivels + spins) {
                if (tempo.flows) a[steps] = a[0]
                repeat(laps) { for (k in 1..steps) a[k] = a[k].coerceIn(a[k - 1] - TURN, a[k - 1] + TURN); if (tempo.flows) a[0] = a[steps] }
                repeat(laps) { for (k in steps - 1 downTo 0) a[k] = a[k].coerceIn(a[k + 1] - TURN, a[k + 1] + TURN); if (tempo.flows) a[steps] = a[0] }
            }
            for (k in 0..steps) {
                for (side in 0..1) { p.swivel[side] = swivels[side][k]; p.spin[side] = spins[side][k] }
                p.breath = 0.0; p.shift = fixes[k]; p.reset(); p.build(k.toDouble() / steps); p.finish()
                for (j in p.twist.indices) twists[k][j] = Figure.twist(p, j)?.twist ?: 0.0
            }
        }
        fix = arrayOf(DoubleArray(steps + 1) { fixes[it].x }, DoubleArray(steps + 1) { fixes[it].y }, DoubleArray(steps + 1) { fixes[it].z })
        for (j in p.twist.indices) {
            for (k in 1..steps) twists[k][j] += 360 * kotlin.math.round((twists[k - 1][j] - twists[k][j]) / 360)
            val mid = (twists.minOf { it[j] } + twists.maxOf { it[j] }) / 2
            for (t in twists) t[j] -= 360 * kotlin.math.round(mid / 360)
        }
        // Poses through the move (a long flow passes through many more than a rep does).
        val views = if (tempo.flows) maxOf(4, (tempo.period / 0.5).toInt()) else 4
        val ds = (0..views).map { it.toDouble() / views }
        radius = frame(p, ds, center)
        centers = if (tempo.flows) Array(ds.size) { FloatArray(3) } else arrayOf(center, center)
        reach = if (tempo.flows) ds.indices.maxOf { frame(p, listOf(ds[it]), centers[it]) } else radius
    }

    /**
     * The view of a still at [d] of a flow, which moves about (stepping back to lie long, forward to stand tall): centred
     * on that pose, at the one size that holds the largest of them, so a still played on follows the body and never zooms.
     */
    fun still(d: Double): Pair<FloatArray, Float> {
        // Between the poses found once above, as a still played on asks for one every frame.
        val x = d.coerceIn(0.0, 1.0) * (centers.size - 1)
        val i = min(x.toInt(), centers.size - 2)
        return FloatArray(3) { centers[i][it] + (centers[i + 1][it] - centers[i][it]) * (x - i).toFloat() } to reach
    }

    /** Poses at each of [ds]: their box's centre goes in [center], and their point farthest from it, the radius returned. */
    private fun frame(p: Poser, ds: List<Double>, center: FloatArray): Float {
        val lo = DoubleArray(3) { Double.MAX_VALUE }
        val hi = DoubleArray(3) { -Double.MAX_VALUE }
        for (d in ds) {
            pose(p, d)
            p.framed { x, y, z ->
                lo[0] = minOf(lo[0], x); hi[0] = maxOf(hi[0], x); lo[1] = minOf(lo[1], y); hi[1] = maxOf(hi[1], y); lo[2] = minOf(lo[2], z); hi[2] = maxOf(hi[2], z)
            }
        }
        for (k in 0..2) center[k] = ((lo[k] + hi[k]) / 2).toFloat()
        var far = 0.0
        for (d in ds) {
            pose(p, d)
            p.framed { x, y, z -> far = maxOf(far, sqrt(sq(x - center[0]) + sq(y - center[1]) + sq(z - center[2]))) }
        }
        return (far + 0.04).toFloat()
    }
}

/** The hip height standing tall with the knees just short of locked. */
internal const val STAND = 0.93

/** Both feet flat, the balls of the feet [width] apart and [ahead] of the hips, toes turned out [out] degrees. */
internal fun Poser.feet(width: Double = 0.26, ahead: Double = 0.1, out: Double = 8.0, rise: Double = 0.0) {
    for (s in SIDES) plant(s, V(s * width / 2, 0.0, ahead), out, rise)
}

/**
 * A bar level across the body at [bar], held [width] apart (between the fists); [palm] and [elbow] are given for the left arm
 * and mirrored. The fists close around the bar ([Poser.grip]'s bar and [round]); [across] is false for handles that run
 * another way (a dip's bars, a cable's handle), which the palms alone place.
 */
internal fun Poser.hold(bar: V, width: Double, palm: V, elbow: V, across: Boolean = true, round: Int = 0) {
    for (s in SIDES) grip(s, bar + V(s * width / 2, 0.0, 0.0), V(s * elbow.x, elbow.y, elbow.z), V(s * palm.x, palm.y, palm.z), V.LEFT.takeIf { across }, round)
}

/** How far below the shoulders straight arms hold a bar [width] wide that sits [ahead] of them. */
internal fun drop(width: Double, ahead: Double = 0.0): Double {
    val out = width / 2 - Build.SHOULDER
    return sqrt(Build.ARM * Build.ARM - out * out - ahead * ahead) - 0.003
}

/**
 * Pitches the trunk so that, with the hips at [hip], the shoulders land on [sh] (both before any balance shift), the spine
 * bent as given. Distances that don't match the trunk's length are taken up at the hips, which stay on the line toward [hip].
 */
internal fun Poser.trunk(hip: V, sh: V, waist: Double = 0.0, chest: Double = 0.0, side: Double = 0.0, twist: Double = 0.0) {
    pelvis(hip)
    spine(waist, chest, side, twist)
    val q = shoulders() - this[Bone.PELVIS].o
    val w = sh - hip
    pelvis(hip, (atan2(w.z, w.y) - atan2(q.z, q.y)) / DEG)
    spine(waist, chest, side, twist)
    nudge(sh + shift - shoulders())
}

/** How far the hips sit from the shoulders with the spine bent as given. */
internal fun Poser.trunkLength(waist: Double = 0.0, chest: Double = 0.0): Double {
    pelvis(V.ZERO)
    spine(waist, chest)
    return (shoulders() - this[Bone.PELVIS].o).len
}

/** Lowers or lifts the trunk so the lowest point of [bones] rests at height [y] (a bench or seat top). */
internal fun Poser.rest(y: Double, bones: List<Bone> = Bone.TRUNK) = nudge(V(0.0, y + shift.y - lowest(bones), 0.0))

/**
 * How far the skin of [bones] stands out along [n] from [at]: where a flat tip of radius [r], pressed back along [n]
 * toward [at], comes to rest on it. The tip's sides slope away at 45 degrees, so skin beside it counts for less the
 * further off it is, and what rests there moves smoothly as it slides over the body. With [across], a point's distance
 * from the tip's line ignores that direction, for something long lying across the body there (a bar). Negative infinity
 * when no skin is near. What rests on a body is set on this, so it rests on every body's skin, however broad.
 */
internal fun Poser.proud(bones: List<Bone>, at: V, n: V, r: Double = 0.03, across: V? = null): Double {
    var far = Double.NEGATIVE_INFINITY
    skin(bones) { x, y, z ->
        val dx = x - at.x; val dy = y - at.y; val dz = z - at.z
        val along = dx * n.x + dy * n.y + dz * n.z
        var ox = dx - n.x * along; var oy = dy - n.y * along; var oz = dz - n.z * along
        if (across != null) { val a = ox * across.x + oy * across.y + oz * across.z; ox -= across.x * a; oy -= across.y * a; oz -= across.z * a }
        val off = ox * ox + oy * oy + oz * oz
        if (off < (r + 0.15) * (r + 0.15)) far = maxOf(far, along - (sqrt(off) - r).coerceAtLeast(0.0))
    }
    return far
}

/**
 * How far the skin of [bones] must back off along -[n] to be clear of a rod of radius [r] through [c], lying along
 * [across]; 0 when it is clear already. Skin points lie a centimetre or so apart, so the rod is taken that much thicker
 * to be sure of meeting one, and a point counts for nothing as it enters that margin and for all of itself once inside
 * the rod proper: so what a pose backs off by never jumps as the body slides past the rod.
 */
internal fun Poser.sunk(bones: List<Bone>, c: V, n: V, r: Double, across: V): Double {
    val wide = r + 0.008
    var deep = 0.0
    skin(bones) { x, y, z ->
        val dx = x - c.x; val dy = y - c.y; val dz = z - c.z
        val along = dx * n.x + dy * n.y + dz * n.z
        val a = dx * across.x + dy * across.y + dz * across.z
        val ox = dx - n.x * along - across.x * a; val oy = dy - n.y * along - across.y * a; val oz = dz - n.z * along - across.z * a
        val off = sqrt(ox * ox + oy * oy + oz * oz)
        if (off < wide) deep = maxOf(deep, ((wide - off) / (wide - r)).coerceAtMost(1.0) * (along + sqrt(wide * wide - off * off)))
    }
    return deep
}

/**
 * Moves the trunk and head back until none of their skin is inside a bar of radius [r] lying across the body through
 * [bar]: a chest or a chin comes up to a bar, never through it. Call it before placing the limbs.
 */
internal fun Poser.behind(bar: V, r: Double) {
    val over = sunk(Bone.TRUNK, bar, V.FWD, r, V.LEFT)
    if (over > 0) nudge(V(0.0, 0.0, -over))
}

/**
 * Lays the [s] palm on the skin of [b], [down] metres along it from its joint and [out] degrees round from its front
 * toward its outside, the fingers along the bone and the elbow toward [elbow]: on that body's own skin, however full
 * the part is.
 */
internal fun Poser.palmOn(s: Int, b: Bone, down: Double, elbow: V, out: Double = 0.0) {
    val f = this[b]
    // A left limb's outside is its frame's -x, a right one's its +x. The tip is as wide as the hand is long, so its heel
    // and fingers rest on a part that swells under them too.
    val n = f.z.turn(f.y, if (b.name.endsWith("_L")) -out else out)
    fun on(t: Double) = f.at(0.0, t, 0.0).let { it + n * proud(listOf(b), it, n, 0.08).coerceAtLeast(0.03) }
    val back = f.y.across(n).unit() * 0.075 - n * 0.022
    fun short(at: V) = (at - back - shoulder(s)).len > Build.UPPER_ARM + Build.FOREARM
    var at = on(down)
    // Past a straight arm's reach the palm rests as far down the limb as the arm reaches.
    if (short(at)) {
        var lo = 0.0; var hi = down
        repeat(10) { val t = (lo + hi) / 2; if (short(on(t))) hi = t else lo = t }
        at = on(lo)
    }
    palm(s, at, f.y, elbow, n)
}

/**
 * Lays the [s] palm on the back of the other hand, its fingers the way its arm reaches, so the wrist never bends sideways
 * to line them up (across the other hand's when [crossed], as clasped hands lie), and the elbow toward [elbow]: one hand
 * resting on the other, clear of it and of what it lies on ([under]).
 */
internal fun Poser.palmOnHand(s: Int, elbow: V, under: List<Bone> = emptyList(), crossed: Boolean = false) {
    val b = Bone.hand(-s)
    val f = this[b]
    val c = f.at(0.0, 0.075, 0.0)
    palm(s, c - f.z * proud(under + b, c, -f.z, 0.06).coerceAtLeast(0.02), if (crossed) -f.y else c - shoulder(s), elbow, -f.z)
}

/** The lowest of the skin of [bones] that lies between [back] and [front] along z: what of them sits on a seat that long. */
internal fun Poser.under(bones: List<Bone>, back: Double, front: Double): Double {
    var low = Double.MAX_VALUE
    skin(bones) { _, y, z -> if (z in back..front && y < low) low = y }
    return low
}

/**
 * Lifts the trunk until the thighs rest on a seat (its top at [y], from [back] to [front] along z) rather than in it, and
 * places the legs again with [legs]: a seat is set under the pelvis, and fuller thighs reach lower than it does.
 */
internal fun Poser.sitOn(y: Double, back: Double, front: Double, legs: Poser.() -> Unit) {
    legs()
    // Lifting the hips tips the thighs about the knees, so it takes a pass or two to settle.
    repeat(3) {
        val low = under(listOf(Bone.THIGH_L, Bone.THIGH_R), back, front)
        if (low < y - 0.001) { nudge(V(0.0, y - low, 0.0)); legs() }
    }
}

/** How far behind the spine a back pad's face lies to rest on the back's own skin: the furthest back the trunk's skin reaches from [at], within [r] of it. */
internal fun Poser.backOf(at: V, front: V, r: Double = 0.3) = proud(listOf(Bone.PELVIS, Bone.WAIST, Bone.CHEST), at, -front, r).coerceAtLeast(0.08)

/** The bones whose skin a [Motion] lifts out of the floor: all but the hands and feet, which the moves set on it. */
private val SETTLES = Bone.entries.filter { b -> SIDES.none { b == Bone.hand(it) || b == Bone.foot(it) || b == Bone.toes(it) } }

/** Whether [b]'s skin might reach the floor: bent flesh strays a little past where it reaches at rest. */
private fun Poser.near(b: Bone) = has(b) && this[b].let { f -> minOf(f.o.y, f.at(0.0, Figure.length(b), 0.0).y) } < Figure.reach(b) + 0.05

object Motions {
    private val defs: Map<String, () -> Motion> = LIFTS + ACCESSORIES + GYM + BODYWEIGHT + HOLDS + ONE_SIDED + STRETCHES

    private fun generic() = Motion(Tempo(1.4, 0.6, 1.4, 0.8), balance = true) { d ->
        pelvis(V(0.0, STAND, 0.0), pitch = 4.0)
        spine(waist = -8.0, chest = 5.0)
        for (s in SIDES) arm(s, raise = 10 + 70 * d, plane = 90.0, elbow = 10.0)
        feet()
    }

    /** Solved per figure and body, since the [Figure] mesh rests on the floor and fills the camera's view differently from the pieces. */
    private val made = java.util.concurrent.ConcurrentHashMap<Pair<String, String?>, Motion>()

    /** True when [id] has its own motion rather than the generic one. */
    fun known(id: String) = id in defs

    /** [id] with case, separators and a plural "s" on each word dropped, so "pull_ups", "Pull-ups" and "pullup" all meet. */
    private fun fold(id: String) = id.lowercase().split(Regex("[^a-z0-9]+")).joinToString("") { it.removeSuffix("s") }

    private val folded = defs.keys.associateBy(::fold)

    /** The id of [id]'s own motion, or of the known exercise a custom id spells differently (a custom "pull_ups" is "pull_up"); null when there is none. */
    fun resolve(id: String): String? = id.takeIf { it in defs } ?: folded[fold(id)]

    /** The motion for an exercise or stretch id; an unknown id gets a generic arm raise. Safe off the main thread: two callers may both solve one, and the first kept wins. */
    fun of(id: String): Motion = (id to Figure.shape.takeIf { Figure.on }).let { k -> made[k] ?: (defs[id]?.invoke() ?: generic()).let { made.putIfAbsent(k, it) ?: it } }

    /** The motion for a stretch. */
    fun of(move: StretchMove): Motion = of(move.id)

    /**
     * A dynamic stretch's rep: the catalog's own [StretchMove.pacing], else its motion's: easing out is the stretch, the pause
     * at the far end the hold, and easing back with the rest at the start the release. A flow is one phase. A still stretch's
     * motion is slowed to follow while paused, so played as reps it takes [Pacing.DYNAMIC].
     */
    fun pacing(move: StretchMove): Pacing = move.pacing ?: of(move).tempo.let {
        when {
            it === HOLD_TEMPO -> Pacing.DYNAMIC
            it.flows -> Pacing(it.period, 0.0, 0.0)
            else -> Pacing(it.out, it.pause, it.back + it.rest)
        }
    }

    /**
     * Seconds into [move]'s motion at [at] in its reps, phase by phase: the stretch eases out, the hold stays at the far end
     * and the release eases back, however long the pacing makes each.
     */
    fun motionSec(move: StretchMove, at: RepPosition): Double {
        val t = of(move).tempo
        val parts = if (t.flows) listOf(t.period, 0.0, 0.0) else listOf(t.out, t.pause, t.back + t.rest)
        return at.rep * t.period + parts.take(at.phase.ordinal).sum() + at.phaseFraction * parts[at.phase.ordinal]
    }
}
