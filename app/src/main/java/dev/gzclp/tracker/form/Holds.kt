package dev.gzclp.tracker.form

import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/** An isometric hold eases a short way into its position, stays there a good while, then lets go, as a held stretch does. */
internal val HOLDING = Tempo(2.0, 5.0, 1.5, 1.0)

/**
 * Rests the [s] hand on the side of the hip, on that body's own skin: the fingers forward and down, the elbow out and a little
 * back, as a lifter steadies the body with the free hand.
 */
internal fun Poser.handOnHip(s: Int) {
    val p = this[Bone.PELVIS]
    val out = p.x * s.toDouble()
    val at = p.at(s * 0.04, 0.1, 0.01)
    palm(s, at + out * (proud(listOf(Bone.PELVIS, Bone.WAIST), at, out, 0.08).coerceAtLeast(0.03) + 0.006), p.z - p.y * 0.5, out - p.z * 0.6, out)
}

/**
 * A side plank on the left forearm, the elbow under the shoulder and the feet stacked on their sides, the right hand on the hip:
 * the hips rise off a sag until the body is straight from ankles to head.
 */
private fun sidePlank(): Motion {
    val add = 1.5
    var toes: List<V>? = null
    return Motion(HOLDING, ground = true, yaw = 15f, side = L) { d ->
        fun pose(t: Double) {
            val legs = Build.THIGH + Build.SHIN - 0.004
            val len = trunkLength()
            val elbow = V(0.0, 0.045, -0.02) + shift
            val sh = elbow + V.UP * Build.UPPER_ARM
            val reach = len + legs * cos(add * DEG)
            val side = Build.SHOULDER - Build.HIP + legs * sin(add * DEG)
            val a = atan2(side, reach) + asin(((sh.y - shift.y - 0.05) / sqrt(reach * reach + side * side)).coerceIn(-1.0, 1.0))
            val up = V(cos(a), sin(a), 0.0)
            val left = V(sin(a), -cos(a), 0.0)
            val mid = sh - left * Build.SHOULDER
            val hips = mid - up * len
            val ankles = SIDES.map { s -> hips + left * (s * Build.HIP) + (left * (-s * sin(add * DEG)) - up * cos(add * DEG)) * legs }
            val sag = hips + left * lerp(0.1, 0.0, t)
            pelvis(Frame.along(sag, mid - sag, V.FWD))
            spine()
            head(tilt = lerp(8.0, 0.0, t))
            nudge(sh - shoulder(L))
            for ((s, at) in SIDES.zip(ankles)) {
                val r = (at - hip(s)).len
                val knee = 180.0 - acos(((Build.THIGH * Build.THIGH + Build.SHIN * Build.SHIN - r * r) / (2 * Build.THIGH * Build.SHIN)).coerceIn(-1.0, 1.0)) / DEG
                val toe = toes?.get(if (s == L) 0 else 1)
                fun off(twist: Double, ankle: Double): Double {
                    var aim = at - hip(s)
                    repeat(3) { legToward(s, aim, knee = knee, ankle = ankle, twist = twist); aim += at - this[Bone.foot(s)].o }
                    return if (toe == null) -(this[Bone.foot(s)].y dot V.FWD) else (this[Bone.toes(s)].o - at - toe).len
                }
                var twist = 0.0
                var ankle = 0.0
                var step = 16.0
                repeat(8) {
                    twist = listOf(twist - step, twist, twist + step).minBy { off(it, ankle) }
                    if (toe != null) ankle = listOf(ankle - step, ankle, ankle + step).minBy { off(twist, it) }
                    step /= 2
                }
                off(twist, ankle)
            }
        }
        if (toes == null) {
            pose(1.0)
            toes = SIDES.map { s -> this[Bone.toes(s)].o - this[Bone.foot(s)].o }
        }
        pose(d)
        palm(L, V(0.0, 0.022, Build.FOREARM + 0.055) + shift, V.FWD, V(0.0, -1.0, -0.4))
        handOnHip(R)
    }
}

/**
 * A forearm plank: the elbows under the shoulders, the forearms flat and the body up on the toes; the hips lift out of a sag
 * until the body is one line from heels to head.
 */
private fun plank() = Motion(HOLDING, yaw = 60f) { d ->
    val ball = -1.3
    val rise = 75.0
    val y = 0.045 + Build.UPPER_ARM
    val ank = ankle(V(0.0, 0.0, ball), rise)
    val legs = 0.855
    val len = legs + trunkLength()
    val sh = V(0.0, y, ank.z + sqrt(len * len - (y - ank.y) * (y - ank.y)))
    trunk(reach(ank, sh, legs, len - legs, V.UP), sh, waist = lerp(-10.0, 0.0, d))
    head(nod = lerp(-4.0, -10.0, d))
    for (s in SIDES) palm(s, V(s * (Build.SHOULDER - 0.03), 0.022, sh.z + Build.FOREARM + 0.055), V.FWD, V(s * 0.3, -1.0, -0.4))
    for (s in SIDES) plant(s, V(s * 0.1, 0.0, ball), rise = rise, knee = V.DOWN)
}

/** A wall sit: the back flat on a wall, sliding down it until the thighs are level over shins standing upright, the hands on the thighs. */
private fun wallSit(): Motion {
    var wall = Double.NaN
    return Motion(HOLDING) { d ->
        fun pose(t: Double) {
            pelvis(V(0.0, lerp(0.68, 0.5, t), 0.0), pitch = -2.0)
            spine(waist = -2.0, chest = 2.0)
            head(nod = 4.0)
            for (s in SIDES) plant(s, V(s * 0.15, 0.0, 0.57), 8.0)
        }
        if (wall.isNaN()) wall = listOf(0.0, 0.5, 1.0).minOf { t ->
            pose(t)
            var back = Double.POSITIVE_INFINITY
            skin(listOf(Bone.PELVIS, Bone.WAIST, Bone.CHEST)) { _, _, z -> back = minOf(back, z) }
            back
        }
        pose(d)
        for (s in SIDES) palmOn(s, Bone.thigh(s), 0.26, V(s * 0.6, 0.0, -1.0))
        block(Frame.WORLD.moved(V(0.0, 0.75, wall - 0.05)), 1.0, 1.5, 0.1)
    }
}

/** Parallettes' bar height. */
private const val LOW_BARS = 0.24

/** An L-sit on parallettes: pressed up on straight arms, the shoulders pushed down, the straight legs rising to level. */
private fun lSit() = Motion(HOLDING, balance = true, yaw = 50f) { d ->
    val width = 0.5
    shoulders(up = -0.03)
    val sh = V(0.0, LOW_BARS + drop(width), 0.0)
    trunk(sh - V(0.0, cos(8 * DEG), sin(8 * DEG)) * 0.5, sh, waist = 10.0, chest = 4.0)
    head(nod = 8.0)
    hold(V(0.0, LOW_BARS, 0.0), width, V(-1.0, 0.0, 0.0), V(0.15, 0.0, -1.0), across = false)
    for (s in SIDES) leg(s, raise = lerp(80.0, 92.0, d), plane = 91.0, knee = 2.0, ankle = -30.0)
    for (s in SIDES) {
        val x = s * width / 2
        rod(V(x, LOW_BARS, -0.17), V(x, LOW_BARS, 0.17), 0.017)
        for (z in listOf(-0.13, 0.13)) rod(V(x, 0.02, z), V(x, LOW_BARS, z), 0.015)
        rod(V(x, 0.02, -0.2), V(x, 0.02, 0.2), 0.02)
    }
}

/** A hollow hold: on the back, the lower back pressed down while the shoulders, arms overhead and straight legs lift off the floor. */
private fun hollowHold() = Motion(HOLDING, ground = true, yaw = 70f) { d ->
    pelvis(V(0.0, 0.12, 0.0), pitch = -90.0)
    spine(waist = lerp(4.0, 12.0, d), chest = lerp(4.0, 10.0, d))
    head(nod = lerp(12.0, 22.0, d))
    for (s in SIDES) arm(s, raise = lerp(168.0, 174.0, d), plane = 90.0, elbow = 4.0, pronate = 0.0)
    for (s in SIDES) leg(s, raise = lerp(8.0, 18.0, d), plane = 91.0, knee = 2.0, ankle = -30.0)
}

/** A superman hold: face down, the chest, arms overhead and straight legs lifting off the floor together, the neck long. */
private fun supermanHold() = Motion(HOLDING, ground = true, yaw = 70f) { d ->
    pelvis(V(0.0, 0.12, 0.0), pitch = 90.0)
    spine(waist = lerp(-8.0, -14.0, d), chest = lerp(-7.0, -12.0, d))
    head(nod = lerp(4.0, 8.0, d))
    for (s in SIDES) arm(s, raise = lerp(166.0, 170.0, d), plane = 90.0, elbow = 6.0, pronate = 0.0)
    for (s in SIDES) leg(s, raise = lerp(-8.0, -16.0, d), plane = 91.0, knee = 2.0, ankle = -40.0)
}

internal val HOLDS: Map<String, () -> Motion> = mapOf(
    "plank" to { plank() },
    "side_plank" to { sidePlank() },
    "wall_sit" to { wallSit() },
    "l_sit" to { lSit() },
    "hollow_hold" to { hollowHold() },
    "superman_hold" to { supermanHold() },
)
