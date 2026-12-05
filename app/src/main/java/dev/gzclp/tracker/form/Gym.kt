package dev.gzclp.tracker.form

import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/** Upright on a machine's seat, its top at [seat], leaning back [lean] degrees, with [legs] placed (the feet flat ahead); then the seat and back pad. */
private fun Poser.seated(lean: Double = 0.0, seat: Double = 0.5, pad: Boolean = true, legs: Poser.() -> Unit = { for (s in SIDES) plant(s, V(s * 0.2, 0.0, 0.5), 10.0) }) {
    pelvis(V(0.0, 0.6, 0.0), pitch = -lean)
    spine(waist = -4.0, chest = 2.0)
    head(nod = 4.0)
    rest(seat, listOf(Bone.PELVIS))
    sitOn(seat, -0.22, 0.24, legs)
    val hip = this[Bone.PELVIS].o
    block(Frame.WORLD.moved(V(0.0, seat - 0.04, hip.z + 0.02)), 0.4, 0.08, 0.46)
    block(0.0, hip.z - 0.02, 0.1, seat - 0.08, 0.1, Tone.METAL)
    if (pad) {
        val sh = shoulders()
        val front = this[Bone.CHEST].z
        val mid = lerp(hip, sh, 0.6)
        block(Frame.along(mid - front * (backOf(mid, front) + 0.04), (sh - hip).unit(), front), 0.4, 0.75, 0.08)
    }
}

/** A flat bench under the back, as the bench press lies on it, with the feet planted beyond its end. */
private fun Poser.flatBench() {
    shoulders(up = -0.015, fwd = -0.03)
    trunk(V(0.0, 0.6, 0.3), V(0.0, 0.62, -0.2), waist = -10.0, chest = -8.0)
    head(nod = 22.0)
    rest(PAD, listOf(Bone.PELVIS, Bone.CHEST))
    for (s in SIDES) plant(s, V(s * 0.3, 0.0, 0.85), 18.0)
    block(Frame.WORLD.moved(V(0.0, PAD - 0.04, -0.12)), 0.29, 0.08, 1.2)
    block(0.0, -0.45, 0.12, PAD - 0.08, 0.12, Tone.METAL)
    block(0.0, 0.3, 0.12, PAD - 0.08, 0.12, Tone.METAL)
}

/** Reclined on a bench raised [back] degrees from flat, as the incline press sits; the bench is built under the body. */
private fun Poser.inclineBench(back: Double = 55.0) {
    val hip = V(0.0, 0.55, 0.15)
    val a = back * DEG
    trunk(hip, hip + V(0.0, 0.51 * sin(a), -0.51 * cos(a)), waist = -8.0, chest = -6.0)
    head(nod = 10.0)
    for (s in SIDES) plant(s, V(s * 0.25, 0.0, 0.75), 12.0)
    val sh = shoulders()
    val front = this[Bone.CHEST].z
    val up = (sh - hip).unit()
    block(Frame.along(lerp(hip, sh, 0.55) - front * (backOf(lerp(hip, sh, 0.55), front) + 0.04), up, front), 0.25, 0.7, 0.08)
    val seat = minOf(lowest(listOf(Bone.PELVIS)), under(listOf(Bone.THIGH_L, Bone.THIGH_R), hip.z - 0.1, hip.z + 0.26))
    block(Frame.WORLD.moved(V(0.0, seat - 0.04, hip.z + 0.08)), 0.29, 0.08, 0.36)
    block(0.0, hip.z + 0.05, 0.1, seat - 0.08, 0.1, Tone.METAL)
}

/**
 * Dumbbells pressed from beside the chest to straight arms over the shoulders, the forearms upright under them, lying on
 * whatever bench was set: the elbows swing out, back and toward the hips as they lower.
 */
private fun Poser.dumbbellPress(d: Double) {
    val sh = shoulders()
    val front = this[Bone.CHEST].z
    val down = (this[Bone.PELVIS].o - sh).unit()
    for (s in SIDES) {
        val out = (V(s * 0.75, 0.0, 0.0) + down * 0.55 - front * 0.55).unit()
        val el = shoulder(s) + lerp(V.UP, out, d).unit() * Build.UPPER_ARM
        grip(s, el + V.UP * (Build.FOREARM + Build.GRIP), out, V.FWD)
        dumbbell(hand(s), V.LEFT, 0.07)
    }
}

/** A barbell pressed from the chest's own skin, [at] up the chest bone, to straight arms over the shoulders, [grip] wide. */
private fun Poser.barPress(d: Double, grip: Double, at: Double, pole: V) {
    val sh = shoulders()
    val top = V(0.0, sh.y + drop(grip), sh.z + 0.02)
    val chest = this[Bone.CHEST].let { c -> c.at(0.0, at, 0.0).let { it + c.z * (proud(listOf(Bone.CHEST), it, c.z, 0.026, V.LEFT) + 0.014) } }.let { V(0.0, it.y, it.z) }
    val bar = V(0.0, lerp(top.y, chest.y, d), lerp(top.z, chest.z, d * d))
    hold(bar, grip, V(0.0, 0.3, 1.0), pole)
    barbell(bar)
    for (s in SIDES) rod(V(s * 0.55, 0.0, top.z - 0.08), V(s * 0.55, top.y + 0.05, top.z - 0.08), 0.03)
}

/** Both arms swept round at shoulder height, from [from] to [to] degrees ahead of straight out, the elbows bent [elbow]. */
private fun Poser.sweep(d: Double, from: Double, to: Double, elbow: Double) {
    for (s in SIDES) arm(s, raise = 85.0, plane = lerp(from, to, d), elbow = elbow, pronate = 90.0, fist = true)
}

/**
 * A pec deck, or with [reverse] the same machine faced the other way: seated, the arms swing together in front of the chest
 * at shoulder height, or out from there to the sides. The handles hang from the machine's arms above the shoulders.
 */
private fun pecDeck(reverse: Boolean) = Motion(Tempo(1.0, 0.4, 1.6, 0.6)) { d ->
    seated(if (reverse) -12.0 else 4.0, pad = !reverse)
    if (reverse) {
        val c = this[Bone.CHEST]
        val at = c.at(0.0, -0.03, 0.0)
        block(Frame.along(at + c.z * (proud(listOf(Bone.CHEST, Bone.WAIST), at, c.z, 0.2) + 0.04), c.y, c.z), 0.36, 0.2, 0.08)
        sweep(d, 88.0, -2.0, 12.0)
    } else sweep(d, 0.0, 84.0, 25.0)
    val sh = shoulders()
    for (s in SIDES) {
        val h = hand(s)
        rod(h - V.UP * 0.08, h + V.UP * 0.08, 0.014)
        rod(h + V.UP * 0.08, V(s * 0.08, sh.y + 0.42, sh.z + if (reverse) 0.35 else -0.05), 0.02)
    }
    block(Frame.WORLD.moved(V(0.0, sh.y + 0.46, sh.z + if (reverse) 0.35 else -0.05)), 0.3, 0.08, 0.12, Tone.METAL)
}

/** A cable from a pulley at [pulley] on a post beside it to the [s] hand, which holds a short handle across its fist. */
private fun Poser.handle(s: Int, pulley: V) {
    val h = hand(s)
    rod(h - this[Bone.hand(s)].x * 0.06, h + this[Bone.hand(s)].x * 0.06, 0.012)
    tower(pulley.x + s * 0.06, pulley.z, pulley, h)
}

internal val GYM: Map<String, () -> Motion> = mapOf(
    "pec_deck" to { pecDeck(reverse = false) },
    "reverse_pec_deck" to { pecDeck(reverse = true) },
    "cable_rear_delt_fly" to {
        Motion(Tempo(1.0, 0.4, 1.6, 0.6), balance = true) { d ->
            stand(2.0)
            sweep(d, 84.0, -4.0, 8.0)
            for (s in SIDES) {
                val h = hand(s)
                rod(h - this[Bone.hand(s)].x * 0.06, h + this[Bone.hand(s)].x * 0.06, 0.012)
                tower(-s * 0.95, 0.85, V(-s * 0.9, 1.4, 0.85), h)
            }
        }
    },
    "dumbbell_bench_press" to {
        Motion(Tempo(1.6, 0.3, 1.1, 0.9)) { d ->
            flatBench()
            dumbbellPress(d)
        }
    },
    "incline_bench_press" to {
        Motion(Tempo(1.6, 0.3, 1.1, 0.9)) { d ->
            shoulders(up = -0.01, fwd = -0.03)
            inclineBench()
            val front = this[Bone.CHEST].z
            val down = (this[Bone.PELVIS].o - shoulders()).unit()
            barPress(d, 0.62, 0.17, V(0.75, 0.0, 0.0) + down * 0.55 - front * 0.55)
        }
    },
    "close_grip_bench_press" to {
        Motion(Tempo(1.6, 0.3, 1.1, 0.9)) { d ->
            flatBench()
            barPress(d, 0.42, 0.11, V(0.35, -1.0, 0.7))
        }
    },
    "machine_chest_press" to {
        Motion(Tempo(1.0, 0.3, 1.6, 0.6)) { d ->
            seated(8.0)
            val sh = shoulders()
            val c = this[Bone.CHEST]
            val y = sh.y - 0.12
            val skin = proud(listOf(Bone.CHEST), V(0.0, y, c.o.z), V.FWD, 0.15)
            for (s in SIDES) {
                val near = V(s * 0.26, y, c.o.z + skin + 0.1)
                val far = V(s * 0.2, y, sh.z + sqrt(Build.ARM * Build.ARM - 0.12 * 0.12 - 0.02 * 0.02) - 0.03)
                val h = lerp(near, far, d)
                grip(s, h, V(s * 1.0, -0.5, -0.4), V(-s * 1.0, 0.0, 0.0))
                rod(h - V.UP * 0.07, h + V.UP * 0.07, 0.014)
                val out = V(s * 0.56, h.y - 0.07, h.z)
                rod(h - V.UP * 0.07, out, 0.02)
                rod(out, V(s * 0.56, sh.y + 0.25, sh.z - 0.2), 0.02)
                rod(V(s * 0.56, 0.0, sh.z - 0.2), V(s * 0.56, 1.9, sh.z - 0.2), 0.03)
            }
        }
    },
    "dumbbell_shoulder_press" to { shoulderPress(machine = false) },
    "machine_shoulder_press" to { shoulderPress(machine = true) },
    "cable_lateral_raise" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true) { d ->
            stand(4.0)
            arm(L, raise = lerp(14.0, 85.0, d), plane = 25.0, elbow = 15.0, fist = true, clear = hang(0.06))
            handle(L, V(-0.4, 0.12, 0.3))
        }
    },
    "t_bar_row" to {
        Motion(Tempo(0.9, 0.3, 1.5, 0.6), balance = true, yaw = 80f) { d ->
            shoulders(fwd = lerp(0.03, -0.04, d))
            val hip = V(0.0, 0.86, -0.2)
            trunk(hip, hip + V(0.0, 0.3, 0.41), waist = -3.0, chest = 3.0)
            head(nod = -12.0)
            val sh = shoulders()
            val hang = V(0.0, sh.y - drop(0.14), sh.z)
            val touch = this[Bone.CHEST].let { c -> c.at(0.0, 0.0, 0.0).let { it + c.z * (proud(listOf(Bone.CHEST, Bone.WAIST), it, c.z, 0.06) + 0.16) } }.let { V(0.0, it.y, it.z) }
            val h = lerp(hang, touch, d)
            carry(0.5, h)
            hold(h, 0.14, V(-1.0, 0.0, 0.0), V(0.7, 0.5, -0.8), across = false)
            val pivot = V(0.0, 0.03, -0.95)
            val along = (h - pivot).unit()
            val end = h + along * 0.34
            rod(pivot, end, 0.025)
            for (s in SIDES) rod(h + V(s * 0.07, 0.0, 0.0), h + along * 0.06 + V.UP * 0.03, 0.012)
            disc(end - along * 0.05, along, 0.165, 0.06)
            disc(pivot, V.LEFT, 0.06, 0.08, Tone.METAL)
            feet(0.5, 0.05, 15.0)
        }
    },
    "chest_supported_row" to {
        Motion(Tempo(0.9, 0.3, 1.5, 0.6)) { d ->
            shoulders(fwd = lerp(0.04, -0.04, d))
            val a = 45.0 * DEG
            val hip = V(0.0, 0.82, -0.3)
            trunk(hip, hip + V(0.0, 0.51 * cos(a), 0.51 * sin(a)), waist = -2.0, chest = 2.0)
            head(nod = -20.0)
            for (s in SIDES) plant(s, V(s * 0.14, 0.0, hip.z - 0.42), 8.0, rise = 25.0)
            val c = this[Bone.CHEST]
            val mid = lerp(hip, shoulders(), 0.55)
            block(Frame.along(mid + c.z * (proud(listOf(Bone.PELVIS, Bone.WAIST, Bone.CHEST), mid, c.z, 0.3) + 0.04), c.y, c.z), 0.3, 0.75, 0.08)
            block(0.0, mid.z + 0.25, 0.1, mid.y - 0.2, 0.1, Tone.METAL)
            for (s in SIDES) {
                val sh = shoulder(s)
                val h = lerp(V(sh.x + s * 0.03, sh.y - 0.6, sh.z + 0.02), sh + V(s * 0.06, -0.2, -0.22), d)
                grip(s, h, V(s * 0.3, 0.6, -1.0), V(-s * 1.0, 0.0, 0.0))
                dumbbell(h, V.FWD, 0.06)
            }
        }
    },
    "straight_arm_pulldown" to {
        Motion(Tempo(1.0, 0.4, 1.6, 0.6), balance = true) { d ->
            stand(18.0, 0.32)
            for (s in SIDES) arm(s, raise = lerp(118.0, 22.0, d), plane = 84.0, elbow = 8.0, pronate = 180.0, fist = true, clear = 4.0)
            val mid = (hand(L) + hand(R)) * 0.5
            rod(mid + V(-0.32, 0.0, 0.0), mid + V(0.32, 0.0, 0.0), 0.014)
            tower(0.0, 1.25, V(0.0, 2.1, 1.15), mid)
        }
    },
    "shrug" to {
        Motion(Tempo(0.8, 0.6, 1.2, 0.6), balance = true) { d ->
            stand(2.0)
            shoulders(up = lerp(-0.01, 0.05, d))
            for (s in SIDES) arm(s, raise = 4.0, plane = 30.0, elbow = 5.0, fist = true, clear = hang(0.06))
            bells()
            carry(0.3, (hand(L) + hand(R)) * 0.5)
        }
    },
    "preacher_curl" to {
        Motion(Tempo(1.0, 0.3, 2.0, 0.6)) { d ->
            seated(4.0, pad = false)
            val slope = 30.0 * DEG
            val arm = V(0.0, -sin(slope), cos(slope))
            val face = V(0.0, cos(slope), sin(slope))
            val tilt = lerp(25.0, 140.0, d) * DEG - slope
            val fore = V(0.0, sin(tilt), cos(tilt))
            for (s in SIDES) {
                val el = shoulder(s) + (arm + V(s * 0.12, 0.0, 0.0)).unit() * Build.UPPER_ARM
                grip(s, el + fore * (Build.FOREARM + Build.GRIP), V(s * 0.2, -0.6, -0.4), V(0.0, cos(tilt), -sin(tilt)), V.LEFT)
            }
            val at = (shoulder(L) + shoulder(R)) * 0.5 + arm * 0.33
            val pad = at - face * (proud(listOf(Bone.ARM_L, Bone.ARM_R), at, -face, 0.12, V.LEFT) + 0.03)
            block(Frame.along(pad, arm, face), 0.5, 0.2, 0.06)
            val edge = pad + arm * 0.1 - face * 0.03
            val post = V(0.0, edge.y, maxOf(edge.z, this[Bone.SHIN_L].o.z + 0.16))
            rod(edge, post, 0.03)
            rod(post, V(0.0, 0.0, post.z), 0.03)
            val mid = (hand(L) + hand(R)) * 0.5
            barbell(mid, plate = 0.14, half = 0.38, sleeve = 0.16)
        }
    },
    "incline_dumbbell_curl" to {
        Motion(Tempo(1.0, 0.3, 2.0, 0.6)) { d ->
            inclineBench(64.0)
            for (s in SIDES) {
                arm(s, raise = 26.0, plane = -90.0, elbow = lerp(10.0, 120.0, d), pronate = 0.0, fist = true, clear = 22.0)
                dumbbell(hand(s), this[Bone.hand(s)].x, 0.06)
            }
        }
    },
    "cable_curl" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true) { d ->
            pelvis(V(0.0, STAND, 0.0), pitch = 2.0)
            spine(waist = -6.0, chest = 3.0)
            shoulders(fwd = -0.01)
            for (s in SIDES) arm(s, raise = 8 + 8 * d, plane = 80.0, elbow = lerp(8.0, 140.0, d), pronate = 0.0, fist = true, clear = hang().coerceAtMost(9.0))
            val mid = (hand(L) + hand(R)) * 0.5
            rod(mid + V(-0.3, 0.0, 0.0), mid + V(0.3, 0.0, 0.0), 0.014)
            tower(0.0, 0.7, V(0.0, 0.12, 0.62), mid)
            feet(0.3, 0.1, 8.0)
        }
    },
    "dumbbell_curl" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true) { d ->
            stand(2.0)
            for (s in SIDES) arm(s, raise = 5 + 10 * d, plane = 80.0, elbow = lerp(8.0, 135.0, d), pronate = lerp(90.0, 0.0, phase(d, 0.1, 0.5)), fist = true, clear = lerp(hang(0.072), hang(), phase(d, 0.05, 0.45)))
            bells()
            carry(0.15, (hand(L) + hand(R)) * 0.5)
        }
    },
    "skullcrusher" to {
        Motion(Tempo(1.8, 0.3, 1.0, 0.6)) { d ->
            flatBench()
            val turn = lerp(8.0, 112.0, d) * DEG
            val up = V(0.0, cos(12 * DEG), -sin(12 * DEG))
            for (s in SIDES) {
                val el = shoulder(s) + (up + V(s * 0.08, 0.0, 0.0)).unit() * Build.UPPER_ARM
                val h = el + V(-s * 0.03, cos(12 * DEG + turn), -sin(12 * DEG + turn)) * (Build.FOREARM + Build.GRIP)
                grip(s, h, V(s * 0.2, 0.0, 1.0), V(0.0, sin(turn), cos(turn)), V.LEFT)
            }
            barbell((hand(L) + hand(R)) * 0.5, plate = 0.14, half = 0.38, sleeve = 0.16)
        }
    },
    "front_squat" to {
        Motion(Tempo(1.7, 0.25, 1.2, 1.0), balance = true) { d ->
            pelvis(V(0.0, lerp(STAND - 0.015, 0.45, d), -0.14 * d), pitch = 4 + 26 * d)
            spine(waist = -10 + 6 * d, chest = 6.0)
            head(nod = 4 + 6 * d)
            shoulders(up = 0.03)
            val c = this[Bone.CHEST]
            val top = c.at(0.0, 0.22, 0.0)
            val bar = (top + c.z * (proud(listOf(Bone.CHEST), top, c.z, 0.06, V.LEFT) + 0.05)).let { V(0.0, it.y, it.z) }
            carry(0.9, bar)
            hold(bar, 0.52, V(0.0, 1.0, -0.2), V(0.45, 0.0, 1.0))
            barbell(bar)
            feet(0.42, 0.12, 22.0)
        }
    },
    "hack_squat" to {
        Motion(Tempo(1.7, 0.3, 1.2, 0.9), yaw = 60f) { d ->
            val lean = 22.0 * DEG
            val up = V(0.0, cos(lean), -sin(lean))
            val hip = V(0.0, 0.88, -0.05) - up * (0.38 * d)
            trunk(hip, hip + up * trunkLength(-4.0, 2.0), waist = -4.0, chest = 2.0)
            head(nod = 6.0)
            for (s in SIDES) plant(s, V(s * 0.15, 0.06, 0.45), 15.0)
            val front = this[Bone.CHEST].z
            val sh = shoulders()
            val mid = lerp(hip, sh, 0.5)
            val sled = mid - front * (backOf(mid, front) + 0.04)
            block(Frame.along(sled, up, front), 0.32, 0.9, 0.08)
            for (s in SIDES) {
                val top = shoulder(s) + V.UP * (proud(listOf(Bone.CHEST), shoulder(s), V.UP, 0.06) + 0.045)
                block(Frame.WORLD.moved(top), 0.12, 0.08, 0.22)
                val h = V(s * 0.3, sh.y - 0.02, sh.z + 0.12)
                grip(s, h, V(s * 0.6, -1.0, -0.2), V(-s * 1.0, 0.0, 0.0))
                rod(h - V.UP * 0.08, h + V.UP * 0.08, 0.014)
                val behind = sled - front * 0.07 + V(s * 0.2, 0.0, 0.0)
                val rail = behind - up * (behind.y / up.y)
                rod(rail, rail + up * 2.0, 0.03)
                rod(behind - up * 0.3, behind - up * 0.3 + front * 0.07, 0.02)
            }
            block(Frame.WORLD.moved(V(0.0, 0.03, 0.4)), 0.7, 0.06, 0.6, Tone.METAL)
        }
    },
    "lunge" to {
        Motion(Tempo(1.6, 0.3, 1.2, 0.8), balance = true) { d ->
            pelvis(V(0.0, lerp(0.8, 0.48, d), 0.0), pitch = -2.0)
            spine(waist = -4.0, chest = 3.0)
            head(nod = 4.0)
            plant(L, V(0.09, 0.0, 0.45), 5.0)
            plant(R, V(-0.09, 0.0, -0.42), 0.0, rise = lerp(35.0, 60.0, d), knee = V.DOWN)
            for (s in SIDES) arm(s, raise = 4.0, plane = 30.0, elbow = 5.0, fist = true, clear = hang(0.11))
            bells()
            carry(0.3, (hand(L) + hand(R)) * 0.5)
        }
    },
    "hip_thrust" to {
        Motion(Tempo(1.0, 0.6, 1.6, 0.6)) { d ->
            val a = lerp(-26.0, 0.0, d) * DEG
            val sh = V(0.0, 0.5, 0.0)
            val len = trunkLength(-4.0, 0.0)
            trunk(sh + V(0.0, len * sin(a), len * cos(a)), sh, waist = -4.0)
            head(nod = lerp(30.0, 45.0, d))
            for (s in SIDES) plant(s, V(s * 0.2, 0.0, 0.8), 10.0)
            val p = this[Bone.PELVIS]
            val top = p.at(0.0, -0.02, 0.0)
            val bar = (top + p.z * (proud(listOf(Bone.PELVIS, Bone.WAIST, Bone.THIGH_L, Bone.THIGH_R), top, p.z, 0.08, V.LEFT) + 0.016)).let { V(0.0, it.y, it.z) }
            hold(bar, 0.6, V(0.0, -1.0, 0.0), V(1.0, 0.3, -0.4))
            barbell(bar)
            val back = proud(listOf(Bone.CHEST), V(0.0, sh.y, -0.05), V.DOWN, 0.12)
            block(Frame.WORLD.moved(V(0.0, (sh.y - back - 0.01) / 2, -0.22)), 1.1, sh.y - back - 0.01, 0.36)
        }
    },
    "seated_calf_raise" to {
        Motion(Tempo(1.0, 0.6, 1.6, 0.6)) { d ->
            val rise = lerp(-15.0, 30.0, d)
            seated(-6.0, pad = false) { for (s in SIDES) plant(s, V(s * 0.14, 0.1, 0.45), 6.0, rise = rise, edge = true) }
            val knee = this[Bone.SHIN_L].o
            val top = knee.y + proud(listOf(Bone.THIGH_L, Bone.THIGH_R), V(0.0, knee.y, knee.z - 0.08), V.UP, 0.05, V.LEFT) - knee.y
            val pad = V(0.0, knee.y + top + 0.04, knee.z - 0.08)
            rod(pad + V(-0.25, 0.0, 0.0), pad + V(0.25, 0.0, 0.0), 0.04, Tone.PAD)
            for (s in SIDES) grip(s, pad + V(s * 0.3, 0.0, 0.0), V(s * 1.0, 0.0, -0.4), V.DOWN, V.LEFT)
            for (s in SIDES) rod(pad + V(s * 0.3, -0.0, 0.0), V(s * 0.38, 0.0, pad.z), 0.02)
            block(0.0, 0.54, 0.5, 0.1, 0.22)
        }
    },
    "hip_abduction" to { hipMachine(out = true) },
    "hip_adduction" to { hipMachine(out = false) },
    "back_extension" to {
        Motion(Tempo(1.2, 0.4, 1.6, 0.6)) { d ->
            val pitch = lerp(125.0, 45.0, d)
            pelvis(V(0.0, 0.95, 0.0), pitch = pitch)
            spine(waist = lerp(10.0, -2.0, d), chest = lerp(6.0, 0.0, d))
            head(nod = lerp(10.0, -15.0, d))
            for (s in SIDES) leg(s, raise = pitch - 45.0, ankle = 10.0)
            for (s in SIDES) arm(s, raise = 30.0, plane = 140.0, elbow = 120.0, fist = true)
            val legs = V(0.0, -sin(45 * DEG), -cos(45 * DEG))
            val n = V(0.0, -cos(45 * DEG), sin(45 * DEG))
            val at = this[Bone.PELVIS].o + legs * 0.3
            block(Frame.along(at + n * (proud(listOf(Bone.THIGH_L, Bone.THIGH_R, Bone.PELVIS), at, n, 0.2) + 0.04), legs, -n), 0.36, 0.3, 0.08)
            val ankle = this[Bone.FOOT_L].o
            val back = ankle - legs * 0.06 - n * (proud(listOf(Bone.SHIN_L, Bone.SHIN_R), ankle - legs * 0.06, -n, 0.05) + 0.045)
            rod(V(-0.2, back.y, back.z), V(0.2, back.y, back.z), 0.04, Tone.PAD)
            rod(V(0.0, 0.0, at.z), at + n * 0.15, 0.04)
            rod(V(0.0, 0.0, back.z), V(0.0, back.y, back.z), 0.03)
        }
    },
    "goblet_squat" to {
        Motion(Tempo(1.7, 0.25, 1.2, 1.0), balance = true) { d ->
            pelvis(V(0.0, lerp(STAND - 0.015, 0.46, d), -0.18 * d), pitch = 6 + 30 * d)
            spine(waist = -10 + 6 * d, chest = 6.0)
            head(nod = 6 + 6 * d)
            val c = this[Bone.CHEST]
            val held = c.at(0.0, 0.16, 0.0).let { it + c.z * (proud(listOf(Bone.CHEST), it, c.z, 0.1) + 0.11) }
            for (s in SIDES) grip(s, held + V(s * 0.03, 0.0, 0.0), V(s * 0.25, -1.0, 0.2), V(-s * 1.0, 0.0, 0.0))
            dumbbell(held, V.UP, 0.07)
            carry(0.15, held)
            feet(0.5, 0.12, 25.0)
        }
    },
    "dumbbell_fly" to {
        Motion(Tempo(1.6, 0.3, 1.2, 0.8)) { d ->
            flatBench()
            for (s in SIDES) {
                val dir = lerp(V.UP, V(s * 1.0, -0.12, 0.0), d).unit()
                grip(s, shoulder(s) + dir * (Build.ARM - 0.03), lerp(V(s * 1.0, 0.0, 0.0), V(0.0, -1.0, 0.2), d), lerp(V(-s * 1.0, 0.0, 0.0), V.UP, d))
                dumbbell(hand(s), V.FWD, 0.07)
            }
        }
    },
    "seated_leg_curl" to {
        Motion(Tempo(1.0, 0.5, 1.8, 0.6)) { d ->
            seated(12.0) { for (s in SIDES) leg(s, raise = 84.0, plane = 90.0, knee = lerp(8.0, 100.0, d), ankle = 10.0) }
            val t = this[Bone.THIGH_L]
            val knee = t.at(0.0, Build.THIGH - 0.1, 0.0)
            val top = proud(listOf(Bone.THIGH_L, Bone.THIGH_R), knee, V.UP, 0.05, V.LEFT)
            rod(V(-0.25, knee.y + top + 0.045, knee.z), V(0.25, knee.y + top + 0.045, knee.z), 0.04, Tone.PAD)
            val sh = this[Bone.SHIN_L]
            val at = sh.at(0.0, Build.SHIN - 0.14, 0.0)
            val back = -sh.z
            val roll = at + back * (proud(listOf(Bone.SHIN_L, Bone.SHIN_R, Bone.FOOT_L, Bone.FOOT_R), at, back, 0.08, V.LEFT) + 0.05)
            rod(V(-0.25, roll.y, roll.z), V(0.25, roll.y, roll.z), 0.04, Tone.PAD)
            for (s in SIDES) rod(V(s * 0.27, roll.y, roll.z), V(s * 0.27, knee.y + top + 0.045, knee.z), 0.02)
            val hip = this[Bone.PELVIS].o
            for (s in SIDES) {
                grip(s, V(s * 0.28, 0.56, hip.z), V(s * 0.6, 0.3, -0.6), V(-s * 1.0, 0.0, 0.0))
                rod(V(s * 0.28, 0.48, hip.z - 0.1), V(s * 0.28, 0.48, hip.z + 0.1), 0.014)
            }
        }
    },
    "cable_crunch" to {
        Motion(Tempo(1.0, 0.5, 1.6, 0.6)) { d ->
            pelvis(kneeling(0.26, 0.0, lerp(0.0, 8.0, d)), pitch = lerp(12.0, 30.0, d))
            spine(waist = lerp(4.0, 40.0, d), chest = lerp(4.0, 30.0, d))
            head(nod = lerp(15.0, 35.0, d))
            for (s in SIDES) kneel(s, V(s * 0.13, KNEE, 0.0))
            val head = this[Bone.HEAD]
            for (s in SIDES) {
                val side = head.x * s.toDouble()
                val at = head.at(0.0, 0.06, 0.02).let { it + side * (proud(listOf(Bone.HEAD), it, side, 0.03) + 0.045) }
                grip(s, at, V(s * 0.3, -0.6, 0.8), -side)
            }
            val pulley = V(0.0, 2.0, 0.65)
            val mid = ((hand(L) + hand(R)) * 0.5).let { it + (pulley - it).unit() * 0.5 }
            for (s in SIDES) rod(hand(s), mid, 0.012, Tone.RUBBER)
            tower(0.0, 0.75, pulley, mid)
        }
    },
)

/** A dumbbell or machine press from beside the head to straight arms overhead, seated against an upright back pad. */
private fun shoulderPress(machine: Boolean) = Motion(Tempo(1.2, 0.3, 1.6, 0.8)) { d ->
    seated(6.0)
    head(nod = 2.0)
    for (s in SIDES) {
        val out = V(s * 1.0, -0.2, 0.18).unit()
        val el = shoulder(s) + lerp(out, V(s * 0.12, 1.0, 0.04).unit(), d).unit() * Build.UPPER_ARM
        grip(s, el + V.UP * (Build.FOREARM + Build.GRIP), out, V.FWD)
        val h = hand(s)
        if (machine) {
            rod(h - V.LEFT * 0.1, h + V.LEFT * 0.1, 0.014)
            rod(h + V(s * 0.1, 0.0, 0.0), V(s * 0.42, h.y - 0.1, h.z - 0.2), 0.02)
        } else dumbbell(h, V.LEFT, 0.06)
    }
    if (machine) for (s in SIDES) rod(V(s * 0.42, 0.0, -0.3), V(s * 0.42, 1.9, -0.3), 0.03)
}

/** The hip machine: seated, knees bent over pads, the thighs pressed apart ([out]) or together from apart. */
private fun hipMachine(out: Boolean) = Motion(Tempo(1.0, 0.5, 1.6, 0.6)) { d ->
    val open = if (out) d else 1 - d
    pelvis(V(0.0, 0.6, 0.0), pitch = -14.0)
    spine(waist = -4.0, chest = 2.0)
    head(nod = 8.0)
    rest(0.5, listOf(Bone.PELVIS))
    sitOn(0.5, -0.22, 0.24) { for (s in SIDES) leg(s, raise = 78.0, plane = lerp(if (out) 88.0 else 76.0, 58.0, open), knee = 80.0, ankle = 10.0) }
    val hip = this[Bone.PELVIS].o
    block(Frame.WORLD.moved(V(0.0, 0.46, hip.z + 0.02)), 0.4, 0.08, 0.46)
    block(0.0, hip.z - 0.02, 0.1, 0.42, 0.1, Tone.METAL)
    val sh = shoulders()
    val front = this[Bone.CHEST].z
    val mid = lerp(hip, sh, 0.6)
    block(Frame.along(mid - front * (backOf(mid, front) + 0.04), (sh - hip).unit(), front), 0.4, 0.75, 0.08)
    for (s in SIDES) {
        val t = this[Bone.thigh(s)]
        val at = t.at(0.0, Build.THIGH - 0.06, 0.0)
        val n = (t.y cross V.UP).unit() * (if (out) -s.toDouble() else s.toDouble())
        val pad = at + n * (proud(listOf(Bone.thigh(s), Bone.shin(s)), at, n, 0.14) + 0.03)
        block(Frame.along(pad, V.UP, n), 0.2, 0.24, 0.06)
        val f = this[Bone.foot(s)]
        val sole = V(f.o.x, lowest(listOf(Bone.foot(s), Bone.toes(s))) - 0.015, f.o.z + 0.05)
        block(Frame.WORLD.moved(sole), 0.12, 0.03, 0.22, Tone.METAL)
        val drop = V(pad.x, sole.y, pad.z)
        rod(pad - V.UP * 0.12, drop, 0.015)
        rod(drop, sole + V(n.x, 0.0, n.z).unit() * 0.06, 0.015)
        grip(s, V(s * 0.28, 0.52, hip.z), V(s * 0.6, 0.3, -0.6), V(-s * 1.0, 0.0, 0.0))
        rod(V(s * 0.28, 0.44, hip.z - 0.1), V(s * 0.28, 0.44, hip.z + 0.1), 0.014)
    }
}
