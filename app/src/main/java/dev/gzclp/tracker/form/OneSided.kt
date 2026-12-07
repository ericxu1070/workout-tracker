package dev.gzclp.tracker.form

/** An upright from the floor at [x], [z], tall enough to hold at any height, with a pulley at [at] and its cable to [to]. */
private fun Poser.upright(x: Double, z: Double, at: V, to: V) {
    rod(V(x, 0.0, z), V(x, 2.0, z), 0.022)
    rod(V(x, at.y, z), at, 0.025)
    disc(at, V.LEFT, 0.045, 0.03, Tone.METAL)
    cable(at, to)
}

/** The [s] fist closed round an upright at [x], [z], at height [y], the elbow toward [elbow]. */
private fun Poser.holdUpright(s: Int, x: Double, z: Double, y: Double, elbow: V) =
    grip(s, V(x, y, z), elbow, V(-s * 1.0, 0.0, -0.3), V.UP)

/** A short handle across the [s] fist. */
private fun Poser.handle(s: Int) {
    val h = hand(s)
    rod(h - this[Bone.hand(s)].x * 0.06, h + this[Bone.hand(s)].x * 0.06, 0.012)
}

/** One arm or one leg works, the left; the free hand rests where a lifter puts it. */
internal val ONE_SIDED: Map<String, () -> Motion> = mapOf(
    "single_leg_deadlift" to {
        Motion(Tempo(2.0, 0.4, 1.4, 0.8), balance = true, side = L) { d ->
            val pitch = lerp(4.0, 76.0, d)
            pelvis(V(0.0, lerp(STAND, 0.87, d), 0.0), pitch = pitch)
            spine(waist = -4.0, chest = 4.0)
            head(nod = lerp(4.0, -14.0, d))
            plant(L, V(0.1, 0.0, 0.1), 6.0)
            leg(R, raise = lerp(-10.0, -2.0, d), plane = 88.0, knee = lerp(35.0, 6.0, d), ankle = 10.0)
            arm(R, raise = pitch, plane = 90.0, elbow = 5.0, fist = true, clear = hang(0.06))
            dumbbell(hand(R), this[Bone.HAND_R].x, 0.06)
            arm(L, raise = lerp(20.0, 70.0, d), plane = lerp(10.0, -10.0, d), elbow = 12.0)
            carry(0.12, hand(R))
        }
    },
    "single_leg_calf_raise" to {
        Motion(Tempo(1.0, 0.6, 1.6, 0.6), balance = true, side = L) { d ->
            val rise = lerp(-18.0, 35.0, d)
            pelvis(V(0.0, 0.07 + STAND + ankle(V.ZERO, rise).y - Build.ANKLE, 0.0))
            spine(waist = -6.0, chest = 3.0)
            plant(L, V(0.1, 0.1, 0.1), 8.0, rise = rise, edge = true)
            leg(R, raise = 2.0, plane = 90.0, knee = 75.0, ankle = -20.0)
            arm(L, raise = 4.0, plane = 30.0, elbow = 5.0, fist = true, clear = hang(0.06))
            dumbbell(hand(L), this[Bone.HAND_L].x, 0.06)
            holdUpright(R, -0.4, 0.2, 1.2, V(-0.6, -1.0, -0.5))
            rod(V(-0.4, 0.0, 0.2), V(-0.4, 2.0, 0.2), 0.022)
            carry(0.15, hand(L))
            block(0.1, 0.23, 0.36, 0.1, 0.3)
        }
    },
    "single_arm_rear_delt_fly" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true, side = L) { d ->
            val hip = V(0.0, 0.86, -0.15)
            trunk(hip, hip + V(0.0, 0.215, 0.462), waist = -3.0, chest = 3.0)
            head(nod = -12.0)
            plant(L, V(0.15, 0.0, 0.0), 8.0)
            plant(R, V(-0.15, 0.0, 0.2), 8.0)
            arm(L, raise = lerp(65.0, 92.0, d), plane = lerp(90.0, 0.0, d), elbow = 20.0, fist = true)
            dumbbell(hand(L), this[Bone.HAND_L].x, 0.05)
            palmOn(R, Bone.THIGH_R, 0.32, V(-1.0, 0.4, -0.2))
            carry(0.05, hand(L))
        }
    },
    "single_arm_cable_rear_delt_fly" to {
        Motion(Tempo(1.0, 0.4, 1.6, 0.6), balance = true, side = L) { d ->
            stand(2.0)
            arm(L, raise = 85.0, plane = lerp(128.0, -4.0, d), elbow = 8.0, pronate = 90.0, fist = true)
            handle(L)
            holdUpright(R, -0.58, 0.32, 1.15, V(-0.6, -0.8, -0.6))
            upright(-0.58, 0.32, V(-0.5, 1.42, 0.62), hand(L))
        }
    },
    "single_arm_lateral_raise" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true, side = L) { d ->
            stand(4.0)
            arm(L, raise = lerp(12.0, 85.0, d), plane = 25.0, elbow = 15.0, fist = true, clear = hang(0.06))
            dumbbell(hand(L), this[Bone.HAND_L].x, 0.06)
            handOnHip(R)
            carry(0.05, hand(L))
        }
    },
    "single_arm_cable_lateral_raise" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true, side = L) { d ->
            pelvis(V(0.0, STAND, 0.0), pitch = 4.0, roll = 5.0)
            spine(waist = -6.0, chest = 3.0, side = 4.0)
            feet(0.3, 0.1, 8.0)
            arm(L, raise = lerp(14.0, 85.0, d), plane = 25.0, elbow = 15.0, fist = true, clear = hang(0.06))
            handle(L)
            holdUpright(R, -0.5, 0.28, 1.05, V(-0.6, -1.0, -0.4))
            upright(-0.5, 0.28, V(-0.44, 0.12, 0.28), hand(L))
        }
    },
    "single_arm_cable_curl" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true, side = L) { d ->
            stand(2.0)
            shoulders(fwd = -0.01)
            arm(L, raise = 8 + 8 * d, plane = 80.0, elbow = lerp(8.0, 140.0, d), pronate = 0.0, fist = true, clear = hang(0.05))
            handle(L)
            handOnHip(R)
            tower(0.2, 0.7, V(0.2, 0.12, 0.62), hand(L))
        }
    },
    "single_arm_dumbbell_curl" to {
        Motion(Tempo(1.0, 0.3, 1.8, 0.6), balance = true, side = L) { d ->
            stand(2.0)
            arm(L, raise = 5 + 10 * d, plane = 80.0, elbow = lerp(8.0, 135.0, d), pronate = lerp(90.0, 0.0, phase(d, 0.1, 0.5)), fist = true, clear = lerp(hang(0.072), hang(), phase(d, 0.05, 0.45)))
            dumbbell(hand(L), this[Bone.HAND_L].x, 0.06)
            handOnHip(R)
            carry(0.07, hand(L))
        }
    },
)
