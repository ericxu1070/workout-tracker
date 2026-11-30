package dev.gzclp.tracker.form

import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/** The plain, weighted and assisted versions of a bodyweight exercise, which differ in their gear and sometimes their setup. */
internal enum class Kind { PLAIN, WEIGHTED, ASSISTED }

/** A pull-up bar's height. */
private const val BAR = 2.25

/** A dip belt around the hips with a 10 kg plate hanging on its chain in front of the thighs. */
private fun Poser.belt() {
    val p = this[Bone.PELVIS]
    // The belt lies on the hips' own skin all the way round: how far out that is in each of ten directions, at the belt's height.
    val out = DoubleArray(10) { 0.08 }
    skin(listOf(Bone.PELVIS, Bone.WAIST, Bone.THIGH_L, Bone.THIGH_R)) { x, y, z ->
        val dx = x - p.o.x; val dy = y - p.o.y; val dz = z - p.o.z
        val lx = dx * p.x.x + dy * p.x.y + dz * p.x.z; val lz = dx * p.z.x + dy * p.z.y + dz * p.z.z
        if (kotlin.math.abs(dx * p.y.x + dy * p.y.y + dz * p.y.z - 0.07) < 0.03) {
            val k = ((kotlin.math.atan2(lx, lz) / DEG / 36).let { kotlin.math.round(it).toInt() } + 10) % 10
            out[k] = maxOf(out[k], sqrt(lx * lx + lz * lz))
        }
    }
    val ring = (0 until 10).map { k -> (k * 36 * DEG).let { a -> (maxOf(out[k], (out[(k + 1) % 10] + out[(k + 9) % 10]) / 2) + 0.018).let { p.at(it * sin(a), 0.07, it * cos(a)) } } }
    for (k in 0 until 10) rod(ring[k], ring[(k + 1) % 10], 0.014, Tone.RUBBER)
    // The plate hangs on its chain in front of the thighs and rests on them when they lift.
    val fwd = p.z.across(V.UP).unit(V.FWD)
    val hung = V(p.o.x, p.o.y - 0.36, p.o.z)
    val plate = hung + fwd * maxOf(0.2, proud(listOf(Bone.THIGH_L, Bone.THIGH_R, Bone.SHIN_L, Bone.SHIN_R), hung, fwd, 0.17) + 0.03)
    for (s in SIDES) rod(ring[if (s == L) 1 else 9], plate + V.UP * 0.15, 0.006)
    disc(plate, fwd, 0.165, 0.035)
}

/** A point just off the front of the [s] shin's skin, [down] metres below the knee: where a band loops under a bent leg. */
private fun Poser.underShin(s: Int, down: Double) =
    this[Bone.shin(s)].let { it.at(0.0, down, proud(listOf(Bone.shin(s), Bone.thigh(s)), it.at(0.0, down, 0.0), it.z) + 0.016) }

/** A resistance band looped over [top] and under both bent knees. */
private fun Poser.band(top: V) {
    val k = SIDES.map { underShin(it, 0.07) }
    // It hangs down the front of the body, which holds it out: how far forward the body's front stands near its middle,
    // in slices 2 cm tall from the bar down. Each point of skin holds the band off by its clearance up and down as well
    // as forward, so it also clears a surface that slopes, like the top of a thigh near the knee.
    val front = DoubleArray(96) { Double.NEGATIVE_INFINITY }
    val off = 0.016
    skin(Bone.TRUNK + listOf(Bone.THIGH_L, Bone.THIGH_R, Bone.SHIN_L, Bone.SHIN_R)) { x, y, z ->
        if (kotlin.math.abs(x) < 0.15) for (i in ((top.y - y - off) / 0.02).toInt()..((top.y - y + off) / 0.02).toInt()) {
            if (i in front.indices && z + off > front[i]) front[i] = z + off
        }
    }
    for ((i, s) in SIDES.withIndex()) {
        val from = top + V(s * 0.03, 0.0, 0.0)
        // It ends under the shin folded back behind the knee, passing over the front of the knee on the way.
        val cap = k[i]
        // Pulled taut over the body it runs straight between the slices that stand proudest of the line from the bar to
        // the shin: their hull, found from the top down.
        val drop = from.y - cap.y
        val hull = arrayListOf(from)
        for (j in 1..front.size) {
            val y = top.y - (j + 0.5) * 0.02
            val p = if (j == front.size || y < cap.y + 0.004) cap else if (front[j] == Double.NEGATIVE_INFINITY) continue else V(lerp(from.x, cap.x, (from.y - y) / drop), y, front[j])
            // The last point lies behind the line from the one before it to this one, so the band lifts off it.
            while (hull.size > 1 && hull[hull.size - 2].let { a -> (hull.last().z - a.z) * (a.y - p.y) <= (p.z - a.z) * (a.y - hull.last().y) }) hull.removeAt(hull.size - 1)
            hull += p
            if (p === cap) break
        }
        for (j in 1 until hull.size) rod(hull[j - 1], hull[j], 0.008, Tone.RUBBER)
    }
    rod(k[0], k[1], 0.008, Tone.RUBBER)
}

/** Hanging legs: together and a little ahead, toes pointed; bent at the knee to sit in a band. */
private fun Poser.dangle(kind: Kind, lift: Double) {
    for (s in SIDES) {
        // In a band the thighs hang near upright behind it, the shins folded back onto it.
        if (kind == Kind.ASSISTED) leg(s, raise = 12 + lift, plane = 91.0, knee = 95.0, ankle = -25.0)
        else leg(s, raise = 6 + lift, plane = 91.0, knee = 5 + lift, ankle = -30.0)
    }
}

/** A pull-up (pronated, 1.5 shoulder widths) or chin-up (supinated, about shoulder width), from a dead hang to the chin over the bar. */
private fun pull(kind: Kind, chin: Boolean) = Motion(Tempo(1.0, 0.4, 1.6, 0.6), balance = true) { d ->
    val width = if (chin) 0.4 else 0.62
    shoulders(up = 0.03 * (1 - d), fwd = -0.02 * d)
    val sh = V(0.0, lerp(BAR - drop(width), BAR - 0.13, d), -0.07 * d)
    trunk(sh + V(0.0, -0.5, 0.02 + 0.04 * d), sh, waist = -4.0 * d, chest = -6.0 * d)
    head(nod = -14 * d)
    behind(V(0.0, BAR, 0.0), 0.016)
    hold(V(0.0, BAR, 0.0), width, V(0.0, 0.4, if (chin) -1.0 else 1.0), if (chin) V(0.3, -0.3, 1.0) else V(1.0, -0.2, 0.25))
    dangle(kind, 5 * d)
    pullUpBar()
    when (kind) {
        Kind.WEIGHTED -> belt()
        Kind.ASSISTED -> band(V(0.0, BAR, 0.0))
        Kind.PLAIN -> {}
    }
}

/** A bar at [BAR] running between the tops of two uprights. */
private fun Poser.pullUpBar() {
    rod(V(-0.62, BAR, 0.0), V(0.62, BAR, 0.0), 0.016)
    for (s in SIDES) rod(V(s * 0.62, 0.0, 0.0), V(s * 0.62, BAR + 0.05, 0.0), 0.03)
}

/** A push-up on the toes with the body straight from heels to head, pivoting about the toes; weighted adds a plate on the back, assisted puts the hands on a box. */
private fun pushUp(kind: Kind) = Motion(Tempo(1.6, 0.3, 1.0, 0.6)) { d ->
    val box = if (kind == Kind.ASSISTED) 0.45 else 0.0
    val rise = 75.0 - box * 45
    // On a box the body slopes, so the feet stand further back: the chest comes down to the box's near edge, and the arms
    // start square to the body rather than upright.
    val ball = if (kind == Kind.ASSISTED) -1.3 else -1.39
    val ank = ankle(V(0.0, 0.0, ball), rise)
    val len = 0.855 + trunkLength()
    val y = lerp(box + if (kind == Kind.ASSISTED) 0.5 else 0.56, box + 0.19, d)
    val sh = V(0.0, y, ank.z + sqrt(len * len - (y - ank.y) * (y - ank.y)))
    trunk(reach(ank, sh, 0.855, len - 0.855, V.UP), sh)
    head(nod = -10.0)
    for (s in SIDES) palm(s, V(s * 0.24, box, 0.0), V.FWD, V(s * 0.7, 0.3, -1.0))
    for (s in SIDES) plant(s, V(s * 0.1, 0.0, ball), rise = rise, knee = V.DOWN)
    when (kind) {
        // The plate lies on the back's own skin.
        Kind.WEIGHTED -> this[Bone.CHEST].let { c -> c.at(0.0, 0.12, 0.0).let { disc(it - c.z * (proud(listOf(Bone.WAIST, Bone.CHEST), it, -c.z, 0.17) + 0.02), c.z, 0.17, 0.04) } }
        Kind.ASSISTED -> block(0.0, 0.1, 0.7, box, 0.4)
        Kind.PLAIN -> {}
    }
}

/**
 * A handstand press: upside down on straight arms, the body straight from hands to heels, lowering until the head nears the
 * floor between the hands, the elbows travelling forward and out.
 */
private fun handstandPress() = Motion(Tempo(2.0, 0.3, 1.2, 0.6)) { d ->
    val len = trunkLength()
    val sh = V(0.0, lerp(drop(0.6) - 0.06, 0.36, d), lerp(0.0, 0.08, d))
    trunk(sh + V.UP * len, sh)
    head(nod = -25.0)
    for (s in SIDES) palm(s, V(s * 0.3, 0.0, -0.06), -V.FWD, V(s * 0.8, 0.2, -0.6))
    for (s in SIDES) leg(s, raise = 3.0, plane = 0.0, ankle = -40.0)
}

/** Parallel-bar height for dips. */
private const val DIP = 1.2

/** A dip from straight arms down until the upper arms are level, the chest leaning forward as the elbows travel back. */
private fun dip(kind: Kind) = Motion(Tempo(2.0, 0.3, 1.0, 0.6), balance = true) { d ->
    shoulders(up = lerp(-0.02, 0.02, d))
    val sh = V(0.0, lerp(DIP + drop(0.5), DIP + 0.33, d), 0.26 * d)
    val lean = lerp(6.0, 24.0, d) * DEG
    trunk(sh - V(0.0, cos(lean), sin(lean)) * 0.51, sh)
    head(nod = 12.0)
    hold(V(0.0, DIP, 0.0), 0.5, V(-1.0, 0.0, 0.0), V(0.15, 0.0, -1.0), across = false)
    for (s in SIDES) leg(s, raise = 20.0, plane = 95.0, knee = 85.0, ankle = -20.0)
    for (s in SIDES) {
        rod(V(s * 0.25, DIP, -0.5), V(s * 0.25, DIP, 0.45), 0.02)
        rod(V(s * 0.25, 0.0, -0.45), V(s * 0.25, DIP, -0.45), 0.03)
        rod(V(s * 0.25, 0.0, 0.4), V(s * 0.25, DIP, 0.4), 0.03)
    }
    when (kind) {
        Kind.WEIGHTED -> belt()
        Kind.ASSISTED -> {
            // The band hangs from each bar, down the outside of each shin and across under both.
            val k = SIDES.map { s -> underShin(s, 0.1).let { u -> u + V(s * (proud(listOf(Bone.shin(s)), V(this[Bone.shin(s)].o.x, u.y, u.z), V(s * 1.0, 0.0, 0.0), 0.04) + 0.012), 0.0, 0.0) } }
            rod(V(0.25, DIP, k[0].z), k[0], 0.008, Tone.RUBBER)
            rod(k[0], k[1], 0.008, Tone.RUBBER)
            rod(k[1], V(-0.25, DIP, k[1].z), 0.008, Tone.RUBBER)
        }
        Kind.PLAIN -> {}
    }
}

/**
 * A strict muscle-up through four positions: a dead hang, a high pull with the chest to the bar, the transition with the
 * chest rolling over it, and the support with straight arms. The hands turn over the bar and the elbows swing from out to back.
 */
private fun muscleUp(kind: Kind) = Motion(Tempo(2.2, 0.6, 2.4, 0.8)) { d ->
    val sh = V(0.0, spline(d, BAR - drop(0.6), BAR - 0.08, BAR + 0.12, BAR + drop(0.6) - 0.04), spline(d, 0.0, -0.12, 0.1, 0.0))
    val lean = spline(d, 0.0, -18.0, 35.0, 14.0) * DEG
    shoulders(up = spline(d, 0.03, 0.0, 0.01, -0.04))
    trunk(sh - V(0.0, cos(lean), sin(lean)) * 0.51, sh)
    head(nod = spline(d, 0.0, -15.0, 20.0, 5.0))
    behind(V(0.0, BAR, 0.0), 0.016)
    // The hands stay closed over the bar and turn about it with the forearms, from hanging under it to pressing down on it.
    hold(V(0.0, BAR, 0.0), 0.6, V.FWD, lerp(V(1.0, -0.2, 0.25), V(0.3, 0.0, -1.0), phase(d, 0.4, 0.7)), round = 1)
    dangle(kind, spline(d, 0.0, 25.0, 45.0, 5.0))
    pullUpBar()
    when (kind) {
        Kind.WEIGHTED -> belt()
        Kind.ASSISTED -> band(V(0.0, BAR, 0.0))
        Kind.PLAIN -> {}
    }
}

/** The inverted-row bar's height. */
private const val LOW = 0.95

/**
 * An inverted row under a bar, the body a straight plank pivoting on the heels until the chest meets the bar; weighted adds a
 * plate on the stomach, assisted bends the knees with the feet flat so the body pivots at the knees.
 */
private fun invertedRow(kind: Kind) = Motion(Tempo(1.0, 0.4, 1.6, 0.6)) { d ->
    val bar = V(0.0, LOW, 0.0)
    shoulders(fwd = lerp(0.03, -0.04, d))
    /** Lays the body out with the shoulders [reach] under the bar and stands the feet. */
    fun lie(reach: Double) {
        if (kind == Kind.ASSISTED) {
            val knee = V(0.0, 0.5, 0.75)
            val sh = reach(bar, knee, reach, 0.94, V.DOWN)
            trunk(knee + (sh - knee).unit() * Build.THIGH, sh)
            for (s in SIDES) plant(s, V(s * 0.12, 0.0, 0.955), knee = V.UP)
        } else {
            // The heel is close to a 2.5 cm circle 5 cm behind and below the ankle, rolling in place on the floor.
            fun ankle(u: V) = V(0.0, 0.025, 1.2) + (V.UP.across(u).unit() + u) * 0.05
            var ankle = ankle(V.BACK)
            repeat(2) { ankle = ankle((reach(bar, ankle, reach, 1.365, V.DOWN) - ankle).unit()) }
            val sh = reach(bar, ankle, reach, 1.365, V.DOWN)
            val u = (sh - ankle).unit()
            trunk(ankle + u * 0.855, sh)
            val toes = V.UP.across(u).unit()
            for (s in SIDES) plant(s, ankle + V(s * 0.1, 0.0, 0.0) + toes * Build.BALL - u * Build.ANKLE, ground = u, ahead = V.UP)
        }
    }
    val reach = lerp(0.615, 0.17, d)
    lie(reach)
    // The pull ends with the chest's own skin on the bar: a deeper chest stops that much lower.
    val over = sunk(listOf(Bone.CHEST, Bone.WAIST), bar, this[Bone.CHEST].z, 0.016, V.LEFT)
    if (over > 0) lie(reach + over)
    head(nod = 10.0)
    hold(bar, 0.5, V(0.0, 0.0, 1.0), V(0.5, -1.0, 0.2))
    rod(V(-0.65, LOW, 0.0), V(0.65, LOW, 0.0), 0.016)
    for (s in SIDES) rod(V(s * 0.6, 0.0, 0.0), V(s * 0.6, 1.1, 0.0), 0.03)
    // The plate lies on the stomach's own skin.
    if (kind == Kind.WEIGHTED) this[Bone.WAIST].let { w -> w.at(0.0, 0.05, 0.0).let { disc(it + w.z * (proud(listOf(Bone.PELVIS, Bone.WAIST, Bone.CHEST), it, w.z, 0.17) + 0.02), w.z, 0.17, 0.04) } }
}

/** A pistol squat on the left leg, the right held straight out in front; weighted holds a goblet dumbbell, assisted holds a post. */
private fun pistol(kind: Kind) = Motion(Tempo(2.0, 0.3, 1.4, 0.8), balance = true) { d ->
    val pitch = lerp(4.0, 38.0, d)
    pelvis(V(0.0, lerp(STAND, 0.32, d), -0.18 * d), pitch = pitch)
    spine(waist = lerp(-6.0, 10.0, d), chest = 4.0)
    head(nod = lerp(5.0, -10.0, d))
    plant(L, V(0.1, 0.0, 0.12), 10.0)
    leg(R, raise = lerp(55.0, 95.0 + pitch, d), knee = lerp(25.0, 0.0, d), ankle = 15.0)
    when (kind) {
        Kind.WEIGHTED -> {
            // Held upright against the chest's own skin.
            // Held upright in front of the chest, off its own skin, and out ahead as a counterweight where the thigh comes up under it.
            val c = this[Bone.CHEST].let { f -> f.at(0.0, lerp(0.14, 0.24, d), 0.0).let { it + f.z * (proud(listOf(Bone.CHEST), it, f.z, 0.1) + lerp(0.08, 0.38, d)) } }
            // And over the leg held out under it: its lower head a hand's breadth above that leg's own skin.
            var leg = 0.0
            skin(listOf(Bone.THIGH_R, Bone.SHIN_R)) { x, y, z -> if (kotlin.math.abs(z - c.z) < 0.1 && kotlin.math.abs(x - c.x) < 0.12 && y > leg) leg = y }
            val held = V(c.x, maxOf(c.y, leg + 0.19), c.z)
            for (s in SIDES) grip(s, held + V(s * 0.03, 0.0, 0.0), V(s * 0.3, -1.0, 0.2), V(-s * 1.0, 0.0, 0.0))
            dumbbell(held, V.UP, 0.07)
            carry(0.15, held)
        }
        Kind.ASSISTED -> {
            rod(V(0.1, 0.0, 0.45), V(0.1, 1.5, 0.45), 0.025)
            // The hands slide down the post with the body to the height of its chest, below the face and above the leg held out.
            val y = lerp(1.1, this[Bone.CHEST].at(0.0, 0.18, 0.0).y, d)
            for (s in SIDES) grip(s, V(0.1 + s * 0.035, y, 0.45), V(s * 0.5, -0.8, -0.3), V(-s * 1.0, 0.0, 0.0))
        }
        Kind.PLAIN -> for (s in SIDES) arm(s, raise = lerp(70.0, 100.0 + pitch / 2, d), plane = 85.0, elbow = 10.0, fist = true)
    }
}

internal val BODYWEIGHT: Map<String, () -> Motion> = buildMap {
    fun three(id: String, make: (Kind) -> Motion) {
        put(id) { make(Kind.PLAIN) }
        put("weighted_$id") { make(Kind.WEIGHTED) }
        put("assisted_$id") { make(Kind.ASSISTED) }
    }
    three("pull_up") { pull(it, chin = false) }
    three("chin_up") { pull(it, chin = true) }
    three("push_up") { pushUp(it) }
    three("dip") { dip(it) }
    three("muscle_up") { muscleUp(it) }
    three("inverted_row") { invertedRow(it) }
    three("pistol_squat") { pistol(it) }
    put("handstand_press") { handstandPress() }
}
