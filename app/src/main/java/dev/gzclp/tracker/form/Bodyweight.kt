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

/**
 * A pull-up (pronated, 1.5 shoulder widths) or chin-up (supinated, about shoulder width), from a dead hang to the chin over the bar.
 * [width] widens the grip, and [archer] carries the chin over toward the left hand as the right arm straightens along the bar;
 * [legs] holds the legs straight out level for an L-sit; [tempo] slows the lowering for a negative.
 */
private fun pull(kind: Kind, chin: Boolean, width: Double = if (chin) 0.4 else 0.62, archer: Boolean = false, legs: Boolean = false, tempo: Tempo = Tempo(1.0, 0.4, 1.6, 0.6)) =
    Motion(tempo, balance = true) { d -> pulling(kind, chin, width, archer, legs, d) }

/** The body of [pull] at [d], from the dead hang (0) to the chin over the bar (1). */
private fun Poser.pulling(kind: Kind, chin: Boolean, width: Double = if (chin) 0.4 else 0.62, archer: Boolean = false, legs: Boolean = false, d: Double) {
    shoulders(up = 0.03 * (1 - d), fwd = -0.02 * d)
    val sh = V(if (archer) 0.24 * d else 0.0, lerp(BAR - drop(width) + if (legs) 0.03 else 0.0, BAR - 0.13, d), -0.07 * d)
    trunk(sh + V(0.0, -0.5, 0.02 + 0.04 * d), sh, waist = -4.0 * d, chest = -6.0 * d, side = if (archer) -8.0 * d else 0.0)
    head(nod = -14 * d)
    behind(V(0.0, BAR, 0.0), 0.016)
    hold(V(0.0, BAR, 0.0), width, V(0.0, 0.4, if (chin) -1.0 else 1.0), if (chin) V(0.3, -0.3, 1.0) else V(1.0, -0.2, 0.25))
    if (legs) for (s in SIDES) leg(s, raise = 88.0, plane = 91.0, knee = 4.0, ankle = -30.0) else dangle(kind, 5 * d)
    pullUpBar()
    when (kind) {
        Kind.WEIGHTED -> belt()
        Kind.ASSISTED -> band(V(0.0, BAR, 0.0))
        Kind.PLAIN -> {}
    }
}

/** A dead hang: on straight arms from an overhand grip, the shoulders letting go up toward the ears as the body sinks into the hang. */
private fun deadHang() = Motion(HOLDING, balance = true) { d ->
    val width = 0.62
    shoulders(up = lerp(-0.02, 0.04, d))
    val sh = V(0.0, BAR - drop(width), 0.0)
    trunk(sh + V(0.0, -0.5, 0.02), sh)
    hold(V(0.0, BAR, 0.0), width, V(0.0, 0.4, 1.0), V(1.0, -0.2, 0.25))
    dangle(Kind.PLAIN, 0.0)
    pullUpBar()
}

/** A flexed-arm hang: the chin held over the bar from an underhand grip, rising the last few centimetres into it. */
private fun flexedArmHang() = Motion(HOLDING, balance = true) { d -> pulling(Kind.PLAIN, chin = true, d = lerp(0.85, 1.0, d)) }

/**
 * A one-arm pull-up on the left hand, palm toward the face, from a dead hang until the chin passes the bar beside the hand. The
 * body hangs with its weight right under that hand, so the hips swing toward it as the head passes it; the right arm hangs free.
 */
private fun oneArmPull() = Motion(Tempo(1.4, 0.4, 2.0, 0.6)) { d ->
    val grip = V(0.05, BAR, 0.0)
    val r = lerp(Build.ARM - 0.003, 0.21, d)
    var at = V.ZERO
    fun body() {
        shoulders(up = lerp(0.02, 0.0, d), fwd = -0.02 * d, side = L)
        pelvis(V(0.0, 1.1, 0.0) + at, pitch = -4.0 * d, roll = -lerp(10.0, 20.0, d))
        spine(waist = -4.0 * d, chest = -6.0 * d, twist = 12.0 * d)
        head(nod = -12.0 * d, turn = -15.0 * d, tilt = -14.0 * (1 - d))
        behind(V(0.0, BAR, 0.0), 0.016)
        dangle(Kind.PLAIN, 5 * d)
        arm(R, raise = 20.0, plane = 30.0, elbow = 25.0)
        arm(L, raise = 170.0, plane = 60.0, elbow = 120.0 * d, fist = true)
    }
    repeat(4) {
        body()
        val c = com()
        val sh = shoulder(L)
        val h = V(c.x, sh.y + kotlin.math.sqrt((r * r - (c.x - sh.x) * (c.x - sh.x) - (c.z - sh.z) * (c.z - sh.z)).coerceAtLeast(0.0)), c.z)
        at += grip - h
    }
    body()
    grip(L, grip, V(0.7, -0.3, 1.0), V(0.0, 0.4, -1.0), V.LEFT)
    pullUpBar()
}

/** Hanging from the bar on straight arms, the shoulder blades drawn down and together so the body rises a few centimetres. */
private fun scapularPull() = Motion(Tempo(0.8, 0.6, 1.0, 0.6), balance = true) { d ->
    val width = 0.62
    shoulders(up = lerp(0.04, -0.04, d))
    val sh = V(0.0, BAR - drop(width), 0.0)
    trunk(sh + V(0.0, -0.5, 0.02), sh, chest = -4.0 * d)
    head(nod = -6 * d)
    hold(V(0.0, BAR, 0.0), width, V(0.0, 0.4, 1.0), V(1.0, -0.2, 0.25))
    dangle(Kind.PLAIN, 0.0)
    pullUpBar()
}

/** Hanging from the bar while the legs rise: [knees] tucked, straight to level, or straight up until the toes reach the bar ([toes]). */
private fun hangingRaise(knees: Boolean, toes: Boolean) = Motion(Tempo(1.0, 0.4, 1.6, 0.6), balance = true) { d ->
    val width = 0.62
    val lift = if (toes) lerp(6.0, 150.0, d) else lerp(6.0, if (knees) 105.0 else 92.0, d)
    shoulders(up = 0.03)
    val sh = V(0.0, BAR - drop(width) + 0.03 * d, 0.0)
    trunk(sh + V(0.0, -0.5, 0.02), sh, waist = if (toes) 30.0 * d else 12.0 * d)
    head(nod = 6 * d)
    hold(V(0.0, BAR, 0.0), width, V(0.0, 0.4, 1.0), V(1.0, -0.2, 0.25))
    for (s in SIDES) leg(s, raise = lift - if (toes) 30.0 * d else 12.0 * d, plane = 91.0, knee = if (knees) lerp(5.0, 110.0, d) else 4.0, ankle = -30.0)
    pullUpBar()
}

/** A bar at [BAR] running between the tops of two uprights. */
private fun Poser.pullUpBar() {
    rod(V(-0.62, BAR, 0.0), V(0.62, BAR, 0.0), 0.016)
    for (s in SIDES) rod(V(s * 0.62, 0.0, 0.0), V(s * 0.62, BAR + 0.05, 0.0), 0.03)
}

/**
 * A push-up on the toes with the body straight from heels to head, pivoting about the toes; weighted adds a plate on the back, assisted
 * puts the hands on a box. [width] sets each hand out from the middle (narrow for a diamond, wide for an archer, who lowers toward
 * the left hand), and [knees] pivots about the knees instead of the toes.
 */
private fun pushUp(kind: Kind, width: Double = 0.24, archer: Boolean = false, knees: Boolean = false, still: Boolean = false) = Motion(Tempo(1.6, 0.3, 1.0, 0.6)) { at ->
    val d = if (still) 0.0 else at
    val box = if (kind == Kind.ASSISTED) 0.45 else 0.0
    val rise = 75.0 - box * 45
    // On a box the body slopes, so the feet stand further back: the chest comes down to the box's near edge, and the arms
    // start square to the body rather than upright.
    val ball = if (kind == Kind.ASSISTED) -1.3 else -1.39
    val top = if (archer) 0.48 else if (kind == Kind.ASSISTED) 0.5 else 0.56
    val y = lerp(box + top, box + if (knees || width < 0.15) 0.24 else 0.19, d)
    if (knees) {
        val knee = V(0.0, KNEE, -0.84)
        val len = Build.THIGH + trunkLength()
        val sh = V(0.0, y, knee.z + sqrt(len * len - (y - knee.y) * (y - knee.y)))
        trunk(reach(knee, sh, Build.THIGH, len - Build.THIGH, V.UP), sh)
        for (s in SIDES) kneel(s, V(s * 0.1, KNEE, knee.z))
    } else {
        val ank = ankle(V(0.0, 0.0, ball), rise)
        val len = 0.855 + trunkLength()
        val sh = V(0.0, y, ank.z + sqrt(len * len - (y - ank.y) * (y - ank.y)))
        trunk(reach(ank, sh, 0.855, len - 0.855, V.UP), sh)
    }
    if (archer) nudge(V(0.14 * d, 0.0, 0.0))
    head(nod = -10.0)
    val inward = width < 0.15
    for (s in SIDES) palm(s, V(s * width, box, 0.0), if (inward) V(-s * 0.7, 0.0, 1.0) else V.FWD, if (inward) V(s * 0.6, 0.3, -1.0) else V(s * 0.7, 0.3, -1.0))
    if (!knees) for (s in SIDES) plant(s, V(s * 0.1, 0.0, ball), rise = rise, knee = V.DOWN)
    when (kind) {
        // The plate lies on the back's own skin.
        Kind.WEIGHTED -> this[Bone.CHEST].let { c -> c.at(0.0, 0.12, 0.0).let { disc(it - c.z * (proud(listOf(Bone.WAIST, Bone.CHEST), it, -c.z, 0.17) + 0.02), c.z, 0.17, 0.04) } }
        Kind.ASSISTED -> block(0.0, 0.1, 0.7, box, 0.4)
        Kind.PLAIN -> {}
    }
}

/**
 * A one-arm push-up on the left hand, set under the chest a little left of the middle, the feet wide for a base and the right
 * hand on the hip: the body lowers in one piece, the shoulders turning a little toward the working hand.
 */
private fun oneArmPushUp() = Motion(Tempo(1.8, 0.3, 1.2, 0.6)) { d ->
    val ball = -1.39
    val rise = 75.0
    val wide = 0.36
    val y = lerp(0.54, 0.3, d)
    val ank = ankle(V(0.0, 0.0, ball), rise)
    val legs = sqrt(0.855 * 0.855 - (wide - Build.HIP) * (wide - Build.HIP))
    val len = legs + trunkLength()
    val sh = V(0.0, y, ank.z + sqrt(len * len - (y - ank.y) * (y - ank.y)))
    trunk(reach(ank, sh, legs, len - legs, V.UP), sh, twist = lerp(-4.0, -10.0, d))
    head(nod = -10.0)
    palm(L, V(0.07, 0.0, -0.04), V.FWD, V(0.5, 0.3, -1.0))
    handOnHip(R)
    for (s in SIDES) plant(s, V(s * wide, 0.0, ball), rise = rise, knee = V.DOWN)
}

/** A pike push-up: hips high over straight legs on the toes, the head lowering toward the floor just ahead of the hands. */
private fun pikePushUp() = Motion(Tempo(1.8, 0.3, 1.2, 0.6)) { d ->
    val ball = -0.95
    val ank = ankle(V(0.0, 0.0, ball), 55.0)
    val sh = V(0.0, lerp(0.56, 0.33, d), lerp(-0.06, 0.06, d))
    trunk(reach(ank, sh, 0.855, trunkLength(), V.UP), sh)
    head(nod = 20.0)
    for (s in SIDES) palm(s, V(s * 0.26, 0.0, 0.0), V.FWD, V(s * 0.6, 0.0, -1.0))
    for (s in SIDES) plant(s, V(s * 0.1, 0.0, ball), rise = 55.0, knee = V.FWD)
}

/** An elevated pike push-up: the toes on a box behind, hips high over the shoulders, the head lowering toward the floor just ahead of the hands. */
private fun elevatedPikePushUp() = Motion(Tempo(1.8, 0.3, 1.2, 0.6)) { d ->
    val ball = -0.8
    val ank = ankle(V(0.0, PAD, ball), 40.0)
    val sh = V(0.0, lerp(0.56, 0.34, d), lerp(-0.04, 0.05, d))
    trunk(reach(ank, sh, 0.855, trunkLength(), V.UP), sh)
    head(nod = 25.0)
    for (s in SIDES) palm(s, V(s * 0.26, 0.0, 0.0), V.FWD, V(s * 0.6, 0.0, -1.0))
    for (s in SIDES) plant(s, V(s * 0.1, PAD, ball), rise = 40.0, knee = V.FWD)
    block(0.0, -0.86, 0.5, PAD, 0.36)
}

/**
 * A wall handstand push-up: upside down with the heels resting on a wall, lowering until the head nears the floor, then pressing
 * back to straight arms. Its [hold] stays up on straight arms, the shoulders pushing up toward the ears as it settles.
 */
private fun wallHandstandPushUp(hold: Boolean = false): Motion {
    var wall = Double.NaN
    return Motion(if (hold) HOLDING else Tempo(2.0, 0.3, 1.2, 0.6), yaw = 80f) { d ->
        val len = trunkLength()
        fun pose(t: Double) {
            if (hold) shoulders(up = lerp(0.0, 0.035, t))
            val sh = V(0.0, lerp(drop(0.6) - 0.06, 0.38, if (hold) 0.0 else t), lerp(0.0, 0.06, if (hold) 0.0 else t))
            trunk(sh + V(0.0, len * cos(12 * DEG), len * sin(12 * DEG)), sh)
            for (s in SIDES) leg(s, raise = 3.0, plane = 0.0, ankle = -40.0)
        }
        if (wall.isNaN()) wall = listOf(0.0, 0.5, 1.0).maxOf { t ->
            pose(t)
            var far = Double.NEGATIVE_INFINITY
            skin(listOf(Bone.FOOT_L, Bone.FOOT_R, Bone.TOES_L, Bone.TOES_R, Bone.SHIN_L, Bone.SHIN_R)) { _, _, z -> far = maxOf(far, z) }
            far
        }
        pose(d)
        head(nod = -25.0)
        for (s in SIDES) palm(s, V(s * 0.3, 0.0, -0.06), V(s * 0.1, 0.0, -1.0), V(s * 0.9, 0.2, -0.5))
        block(Frame.WORLD.moved(V(0.0, 1.1, wall + 0.05)), 1.2, 2.2, 0.1)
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
private fun dip(kind: Kind, rings: Boolean = false) = Motion(Tempo(2.0, 0.3, 1.0, 0.6), balance = true) { d ->
    shoulders(up = lerp(-0.02, 0.02, d))
    val sh = V(0.0, lerp(DIP + drop(0.5), DIP + 0.33, d), 0.26 * d)
    val lean = lerp(6.0, 24.0, d) * DEG
    trunk(sh - V(0.0, cos(lean), sin(lean)) * 0.51, sh)
    head(nod = 12.0)
    hold(V(0.0, DIP, 0.0), 0.5, V(-1.0, 0.0, 0.0), V(0.15, 0.0, -1.0), across = false)
    for (s in SIDES) leg(s, raise = 20.0, plane = 95.0, knee = 85.0, ankle = -20.0)
    for (s in SIDES) if (rings) {
        val across = this[Bone.hand(s)].x
        val out = V(s * 1.0, 0.0, 0.0).across(across).unit()
        val c = hand(s) + out * 0.09
        val ring = (0 until 12).map { k -> (k * 30 * DEG).let { a -> c - out * (0.09 * cos(a)) + across * (0.09 * sin(a)) } }
        for (k in 0 until 12) rod(ring[k], ring[(k + 1) % 12], 0.012, Tone.RUBBER)
        rod(c + out * 0.09, V(c.x + out.x * 0.09, 2.6, c.z + out.z * 0.09), 0.008, Tone.RUBBER)
    } else {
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

/** A bench dip: hands on a bench's front edge behind the hips, which hang clear in front of it, feet flat ahead, the hips lowering until the upper arms are level. */
private fun benchDip() = Motion(Tempo(1.8, 0.3, 1.0, 0.6), yaw = 60f) { d ->
    val sh = V(0.0, lerp(PAD + 0.56, PAD + 0.31, d), lerp(-0.04, 0.04, d))
    trunk(sh + V(0.0, -trunkLength(), 0.22), sh, waist = -4.0)
    head(nod = 6.0)
    for (s in SIDES) palm(s, V(s * 0.21, PAD, -0.06), V.FWD, V(s * 0.2, 0.0, -1.0))
    for (s in SIDES) plant(s, V(s * 0.14, 0.0, 0.92), 6.0)
    block(0.0, -0.3, 0.9, PAD, 0.48)
}

/** A bodyweight squat, arms reaching forward for balance, down until the hips pass the knees. */
private fun airSquat() = Motion(Tempo(1.7, 0.25, 1.2, 1.0), balance = true) { d ->
    pelvis(V(0.0, lerp(STAND - 0.015, 0.46, d), -0.2 * d), pitch = 6 + 36 * d)
    spine(waist = -10 + 8 * d, chest = 6.0)
    head(nod = 6 + 10 * d)
    for (s in SIDES) arm(s, raise = lerp(10.0, 125.0, d), plane = 80.0, elbow = 8.0, fist = true)
    feet(0.42, 0.12, 20.0)
}

/** A Bulgarian split squat on the left leg, the top of the right foot on a bench behind, dropping the back knee toward the floor. */
private fun splitSquat() = Motion(Tempo(1.6, 0.3, 1.2, 0.8)) { d ->
    pelvis(V(0.0, lerp(0.84, 0.5, d), -0.02), pitch = lerp(6.0, 20.0, d))
    spine(waist = -4.0, chest = 3.0)
    head(nod = 4.0)
    plant(L, V(0.1, 0.0, 0.48), 5.0)
    legTo(R, V(-0.1, PAD + Build.ANKLE - 0.02, -0.5), V(0.0, -1.0, 0.2), foot = -70.0)
    for (s in SIDES) arm(s, raise = 4.0, plane = 30.0, elbow = 5.0, fist = true, clear = hang(0.11))
    block(-0.1, -0.74, 0.4, PAD, 0.36)
}

/** A shrimp squat on the left leg, the right knee bent so its foot rises behind, down until that knee meets the floor, both arms reaching forward. */
private fun shrimpSquat() = Motion(Tempo(2.0, 0.3, 1.4, 0.8), balance = true) { d ->
    val pitch = lerp(6.0, 40.0, d)
    pelvis(V(0.0, lerp(STAND, 0.5, d), -0.1 * d), pitch = pitch)
    spine(waist = lerp(-6.0, 6.0, d), chest = 4.0)
    head(nod = lerp(5.0, -5.0, d))
    plant(L, V(0.1, 0.0, 0.14), 10.0)
    leg(R, raise = pitch - 18.0, plane = 90.0, knee = lerp(100.0, 115.0, d), ankle = -40.0)
    for (s in SIDES) arm(s, raise = lerp(40.0, 130.0, d), plane = 80.0, elbow = 8.0, fist = true)
}

/**
 * A glute bridge: lying on the back, knees bent and feet flat, the hips rising until the body is straight from shoulders to knees.
 * Its [hold] starts most of the way up and settles into the top.
 */
private fun gluteBridge(hold: Boolean = false) = Motion(if (hold) HOLDING else Tempo(1.0, 0.6, 1.6, 0.6), ground = true, yaw = 70f) { d ->
    val a = lerp(if (hold) 22.0 else 4.0, 30.0, d) * DEG
    val sh = V(0.0, 0.13, 0.0)
    val len = trunkLength(-4.0, 0.0)
    trunk(sh + V(0.0, len * sin(a), len * cos(a)), sh, waist = -4.0)
    head(nod = lerp(20.0, 35.0, d))
    for (s in SIDES) plant(s, V(s * 0.17, 0.0, 0.92), 8.0)
    for (s in SIDES) palm(s, V(s * 0.27, 0.0, 0.58), V.FWD, V(s * 1.0, 0.3, 0.0))
}

/** A Nordic curl: kneeling with the heels held under a pad, the body straight from knees to head lowering forward under control. */
private fun nordicCurl() = Motion(Tempo(3.5, 0.3, 1.4, 0.8), yaw = 110f) { d ->
    val lean = lerp(0.0, 62.0, d)
    pelvis(kneeling(0.24, 0.0, -lean), pitch = lean)
    spine(waist = -4.0, chest = 2.0)
    head(nod = lerp(0.0, -15.0, d))
    for (s in SIDES) kneel(s, V(s * 0.12, KNEE, 0.0))
    for (s in SIDES) arm(s, raise = 40.0, plane = 80.0, elbow = 120.0, fist = true)
    val heel = this[Bone.FOOT_L].o
    val top = heel.y + proud(listOf(Bone.FOOT_L, Bone.SHIN_L), heel, V.UP, 0.05, V.LEFT) - heel.y + 0.045
    rod(V(-0.25, heel.y + top + 0.02, heel.z), V(0.25, heel.y + top + 0.02, heel.z), 0.06, Tone.RUBBER)
    for (s in SIDES) rod(V(s * 0.25, 0.0, heel.z), V(s * 0.25, heel.y + top + 0.02, heel.z), 0.03)
}

/** An ab wheel rollout from the knees: the wheel rolls out ahead as the hips and arms open, then back under the shoulders. */
private fun abWheel() = Motion(Tempo(1.8, 0.4, 1.4, 0.6)) { d ->
    val wheel = V(0.0, 0.09, lerp(0.58, 1.02, d))
    bridge(kneeling(0.24, 0.0, -lerp(20.0, 52.0, d)), wheel, Build.ARM - 0.02, waist = lerp(14.0, 2.0, d), chest = 6.0)
    head(nod = lerp(10.0, -5.0, d))
    for (s in SIDES) kneel(s, V(s * 0.12, KNEE, 0.0))
    hold(wheel, 0.22, V(0.0, 0.0, -1.0), V(1.0, 0.0, -0.4))
    disc(wheel, V.LEFT, 0.09, 0.06)
    rod(wheel - V(0.16, 0.0, 0.0), wheel + V(0.16, 0.0, 0.0), 0.014)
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
    put("incline_push_up") { pushUp(Kind.ASSISTED) }
    put("knee_push_up") { pushUp(Kind.PLAIN, knees = true) }
    put("diamond_push_up") { pushUp(Kind.PLAIN, width = 0.08) }
    put("archer_push_up") { pushUp(Kind.PLAIN, width = 0.4, archer = true) }
    put("pike_push_up") { pikePushUp() }
    put("elevated_pike_push_up") { elevatedPikePushUp() }
    put("wall_handstand_push_up") { wallHandstandPushUp() }
    put("plank") { pushUp(Kind.PLAIN, still = true) }
    put("scapular_pull_up") { scapularPull() }
    put("negative_pull_up") { pull(Kind.PLAIN, chin = false, tempo = Tempo(0.7, 0.6, 4.0, 0.8)) }
    put("l_sit_pull_up") { pull(Kind.PLAIN, chin = false, legs = true) }
    put("archer_pull_up") { pull(Kind.PLAIN, chin = false, width = 1.0, archer = true) }
    put("bench_dip") { benchDip() }
    put("ring_dip") { dip(Kind.PLAIN, rings = true) }
    put("bodyweight_squat") { airSquat() }
    put("bulgarian_split_squat") { splitSquat() }
    put("shrimp_squat") { shrimpSquat() }
    put("glute_bridge") { gluteBridge() }
    put("nordic_curl") { nordicCurl() }
    put("hanging_knee_raise") { hangingRaise(knees = true, toes = false) }
    put("hanging_leg_raise") { hangingRaise(knees = false, toes = false) }
    put("toes_to_bar") { hangingRaise(knees = false, toes = true) }
    put("ab_wheel_rollout") { abWheel() }
    put("one_arm_push_up") { oneArmPushUp() }
    put("one_arm_pull_up") { oneArmPull() }
    put("dead_hang") { deadHang() }
    put("flexed_arm_hang") { flexedArmHang() }
    put("wall_handstand_hold") { wallHandstandPushUp(hold = true) }
    put("glute_bridge_hold") { gluteBridge(hold = true) }
}
