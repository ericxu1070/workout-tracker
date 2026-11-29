package dev.gzclp.tracker.form

import kotlin.math.pow

/**
 * Ten concept figures to choose the form viewer's figure from: each a [Rigid] of simple rounded solids fixed to the 19 bones,
 * with no face, and each built another way. None is worn by the app; ConceptShots draws them and ConceptFormTest checks them.
 *
 * A shape is given in its bone's frame: y runs along the bone from its joint, z is its front. On a limb hanging at rest x
 * points to the figure's right, so the outside of the [s] limb is at -s along x.
 *
 * The moves set the joints where the old pieces' skin met the floor and the bar, so a shape that is to rest where they did
 * keeps inside these: a forearm ends no more than [PAST] beyond the wrist, which a flat hand holds that far off the floor;
 * an open hand lies between [BACK] and [PALM] along its z, its palm's side, and a fist is centred at y = [Build.GRIP] and
 * thick enough to hold a bar or a handle well inside it, where a hand as thin as the open one would have the bar at its skin;
 * whatever is centred on a knee is no more than [KNEE] in radius, the height a kneeling knee is held at; a foot's y runs to
 * the toes and its z is its top, with the sole at [SOLE] and the top no higher than [INSTEP], and past the ball of the foot
 * (y = [Build.BALL]) the toes carry on, on their own bone, so a lifted heel sinks nothing into the floor.
 */
object Concepts {
    private const val SOLE = -Build.ANKLE
    private const val PAST = 0.02
    private const val PALM = 0.022
    private const val BACK = -0.013
    private const val KNEE = 0.056
    private const val INSTEP = 0.015

    /** An open hand as a bead pressed flat: [r] across and as thick as the floor under the palm and the back of the hand allow. */
    private fun flatBead(r: Double) = blob(r, r, (PALM - BACK) / 2).at(y = Build.GRIP, z = (PALM + BACK) / 2)

    /** The open hand resting its palm on the floor at z = 0.022, and the fist, each as [shape] gives it. */
    private fun Sketch.hands(open: (Int) -> Shape, fist: (Int) -> Shape) { both(Bone::hand, false, open); both(Bone::hand, true, fist) }

    /**
     * 1. Every bone one capsule, from one family of radii, with a gap at each joint that holds however the joint turns: one
     * capsule ends in a ball centred on the joint, and the next starts a gap past that ball. Hips and shoulders are each a
     * capsule laid across, from joint to joint, and the trunk stands between them.
     */
    val capsules = capsules("capsules")

    /**
     * The capsules with the Gender and Build settings: [limb] and [body] scale how thick the arms and legs and the trunk
     * are, [hips] and [shoulders] the capsules across them. The bones keep their lengths, so no setting changes a height or a width between joints.
     */
    private fun capsules(name: String, limb: Double = 1.0, body: Double = 1.0, hips: Double = 1.0, shoulders: Double = 1.0) = rigid(name) {
        val g = 0.008
        // What is centred on a knee stays within [KNEE] whatever the build.
        val hip = 0.07 * hips; val yoke = 0.058 * shoulders; val trunk = 0.104 * body; val thigh = minOf(0.058 * limb, KNEE + 0.004); val shin = 0.047 * limb
        val arm = 0.047 * limb; val fore = 0.04 * limb; val hand = 0.03
        val sh = Build.CHEST - Build.SHOULDER_DROP
        add(Bone.PELVIS, pill(2 * Build.HIP, hip).along(V(-Build.HIP, 0.0, 0.0), V(Build.HIP, 0.0, 0.0)))
        // From a gap above the hips to a gap under the shoulders, which sit a chest's length less their drop above the waist's far end.
        val low = hip - Build.PELVIS + g + trunk
        add(Bone.WAIST, pill(Build.WAIST + sh - yoke - g - trunk - low, trunk, deep = 0.88).at(y = low))
        add(Bone.CHEST, pill(2 * Build.SHOULDER, yoke).along(V(-Build.SHOULDER, sh, 0.02), V(Build.SHOULDER, sh, 0.02)))
        add(Bone.NECK, pill(0.02, 0.04).at(y = 0.05))
        add(Bone.HEAD, ball(0.125).at(y = 0.135, z = 0.015))
        both(Bone::arm) { pill(Build.UPPER_ARM - (yoke + arm + g), arm).at(y = yoke + arm + g) }
        both(Bone::forearm) { pill(Build.FOREARM + PAST - fore - (arm + fore + g), fore).at(y = arm + fore + g) }
        hands({ pill(0.034, hand, deep = 0.58).at(y = PAST + hand + g, z = 0.004) }, { pill(0.022, 0.034).at(y = PAST + 0.034 + g) })
        both(Bone::thigh) { pill(Build.THIGH - (hip + thigh + g), thigh).at(y = hip + thigh + g) }
        both(Bone::shin) { pill(Build.SHIN - shin - (thigh + shin + g), shin).at(y = thigh + shin + g) }
        both(Bone::foot) { pill(0.135, 0.034).along(V(0.0, -0.02, SOLE + 0.034), V(0.0, 0.115, SOLE + 0.034), V.UP) }
        both(Bone::toes) { pill(0.04, 0.02).along(V(-0.02, 0.04, 0.0), V(0.02, 0.04, 0.0)) }
    }

    /** 2. A lay figure: a ball at every joint, and between them tubes that taper to the far end, each end sunk in a ball. */
    val layFigure = rigid("lay-figure") {
        add(Bone.PELVIS, blob(0.125, 0.085, 0.095).at(y = 0.045))
        add(Bone.WAIST, ball(0.072).at(y = 0.085))
        add(Bone.CHEST, pill(0.15, 0.105, 0.132, deep = 0.78, flat = 0.5).at(y = 0.075))
        add(Bone.NECK, pill(0.09, 0.032, 0.028, flat = 0.3).at(y = -0.01))
        add(Bone.HEAD, blob(0.085, 0.1, 0.098, top = 0.125).at(y = 0.09, z = 0.015))
        both(Bone::arm) { ball(0.056) }
        both(Bone::arm) { pill(0.25, 0.036, 0.03, flat = 0.3).at(y = 0.03) }
        both(Bone::forearm) { ball(0.044) }
        both(Bone::forearm) { pill(0.215, 0.03, 0.022, flat = 0.3).at(y = 0.02) }
        both(Bone::hand) { ball(0.024).at(z = PALM - 0.025) }
        hands({ blob(0.036, 0.056, (PALM - BACK) / 2).at(y = 0.08, z = (PALM + BACK) / 2) }, { blob(0.036, 0.055, 0.031).at(y = 0.07) })
        both(Bone::thigh) { ball(0.074) }
        both(Bone::thigh) { pill(0.37, 0.054, 0.04, flat = 0.3).at(y = 0.03) }
        both(Bone::shin) { ball(KNEE) }
        both(Bone::shin) { pill(0.385, 0.04, 0.028, flat = 0.3).at(y = 0.025) }
        both(Bone::foot) { ball(0.041) }
        both(Bone::foot) { pill(0.125, 0.03, 0.026).along(V(0.0, -0.005, SOLE + 0.03), V(0.0, 0.12, SOLE + 0.026), V.UP) }
        both(Bone::toes) { pill(0.03, 0.02, deep = 0.9).along(V(-0.015, 0.035, 0.0), V(0.015, 0.035, 0.0)) }
    }

    /**
     * Balls strung down a bone [len] long: one of radius [r0] on its joint, then [n] more, each touching the last and [k]
     * its size, the last touching a ball of radius [next] on the joint at the far end.
     */
    private fun Sketch.string(bone: Bone, len: Double, r0: Double, next: Double, n: Int, k: Double = 0.9) {
        add(bone, ball(r0))
        // A hair larger than touching, so two balls meet in a small ring and not in one point.
        var r = (len - r0 - next) / (2 * (0 until n).sumOf { k.pow(it) }) * 1.03
        var y = r0 - r * 0.03
        repeat(n) { add(bone, ball(r).at(y = y + r)); y += 2 * r / 1.03; r *= k }
    }

    /** 3. Beads on a string: balls only, shrinking down each limb, with one on every joint for its neighbours to turn about. */
    val beads = rigid("beads") {
        add(Bone.PELVIS, ball(0.118).at(y = 0.03))
        add(Bone.WAIST, ball(0.098).at(y = 0.09))
        add(Bone.CHEST, ball(0.14).at(y = 0.15))
        add(Bone.NECK, ball(0.046).at(y = 0.05))
        add(Bone.HEAD, ball(0.12).at(y = 0.125, z = 0.01))
        for (s in SIDES) {
            string(Bone.arm(s), Build.UPPER_ARM, 0.058, 0.047, 2)
            string(Bone.forearm(s), Build.FOREARM + PAST, 0.047, 0.0, 3)
            string(Bone.thigh(s), Build.THIGH, 0.08, KNEE, 2, 0.88)
            string(Bone.shin(s), Build.SHIN - 0.012, KNEE, 0.0, 4)
        }
        hands({ flatBead(0.04) }, { ball(0.04).at(y = Build.GRIP) })
        both(Bone::foot) { ball(0.045).at(y = 0.04, z = SOLE + 0.045) }
    }

    /** 4. A toy of rounded boxes: a box to a bone, a clear gap at each joint and a short pin through it for the hinge. */
    val boxes = rigid("boxes") {
        /** A pin [half] to either side of the bone, across it at [y]. */
        fun pin(y: Double, half: Double, r: Double = 0.016, z: Double = 0.0) = pill(2 * half, r, flat = 0.25).along(V(-half, y, z), V(half, y, z))
        add(Bone.PELVIS, block(0.13, 0.05, 0.078, 0.03).at(y = 0.075))
        add(Bone.PELVIS, pin(0.0, 0.15))
        add(Bone.WAIST, block(0.1, 0.055, 0.068, 0.028).at(y = 0.1))
        add(Bone.CHEST, block(0.122, 0.118, 0.085, 0.035).at(y = 0.155))
        add(Bone.CHEST, pin(Build.CHEST - Build.SHOULDER_DROP, 0.2, z = 0.02))
        add(Bone.NECK, pill(0.1, 0.03, flat = 0.25).at(y = 0.0))
        add(Bone.HEAD, block(0.1, 0.1, 0.1, 0.035).at(y = 0.115, z = 0.01))
        both(Bone::arm) { block(0.045, 0.118, 0.045, 0.02).at(y = 0.152) }
        both(Bone::arm) { pin(Build.UPPER_ARM, 0.045, 0.014) }
        both(Bone::forearm) { block(0.04, 0.092, 0.04, 0.018).at(y = 0.122) }
        both(Bone::forearm) { pin(Build.FOREARM, 0.036, 0.011) }
        both(Bone::hand) { block(0.036, 0.042, 0.02, 0.014).at(y = 0.07) }
        both(Bone::thigh) { block(0.062, 0.187, 0.06, 0.026).at(y = 0.215, z = -0.008) }
        both(Bone::thigh) { pin(Build.THIGH, 0.06) }
        both(Bone::shin) { block(0.05, 0.187, 0.046, 0.022).at(y = 0.215, z = -0.01) }
        both(Bone::shin) { pin(Build.SHIN, 0.05, 0.014) }
        both(Bone::foot) { block(0.046, 0.095, 0.0265, 0.016).at(y = 0.04, z = SOLE + 0.0265) }
        both(Bone::toes) { block(0.046, 0.024, 0.018, 0.012).at(y = 0.034) }
    }

    /**
     * 5. A paper doll: flat cards 2 cm thick, each rounded on its joints and lying over the next one there, as cut card
     * does, with a little air between the two so the upper card keeps its edge.
     */
    val paper = rigid("paper") {
        val over = 0.026
        add(Bone.PELVIS, card(0.145, -0.07, 0.11, 0.07))
        add(Bone.WAIST, card(0.11, -0.03, 0.2, 0.06).at(z = over))
        add(Bone.CHEST, card(0.16, -0.01, 0.29, 0.07))
        add(Bone.NECK, card(0.036, -0.02, 0.115, 0.036).at(z = -over))
        add(Bone.HEAD, card(0.105, 0.0, 0.225, 0.105))
        both(Bone::arm) { card(0.046, -0.046, Build.UPPER_ARM + 0.046, 0.046).at(z = over) }
        // A forearm turns about its own length with the palm; set halfway round, its card is never seen edge on from both the front and the side.
        both(Bone::forearm) { s -> card(0.039, -0.039, Build.FOREARM + PAST, 0.039).at(Frame.WORLD.twist(s * 45.0)) }
        both(Bone::hand) { card(0.04, 0.0, 0.14, 0.04).at(z = 0.008) }
        both(Bone::thigh) { card(0.068, -0.068, Build.THIGH + 0.055, 0.055).at(z = over) }
        both(Bone::shin) { card(0.052, -0.052, Build.SHIN + 0.035, 0.035) }
        both(Bone::foot) { card(0.046, -0.06, 0.135, 0.046).at(z = SOLE + 0.01) }
        both(Bone::toes) { card(0.046, 0.0, 0.06, 0.03).at(z = -0.008) }
    }

    /** 6. A stick figure with some body to it: rods of one radius, small balls on the joints, larger ones for hands, feet and head. */
    val stick = rigid("stick") {
        val r = 0.017
        fun rod(from: V, to: V) = pill((to - from).len, r).along(from, to)
        fun rod(len: Double) = pill(len, r)
        add(Bone.PELVIS, ball(0.062).at(y = 0.03))
        add(Bone.PELVIS, rod(V(-Build.HIP, 0.0, 0.0), V(Build.HIP, 0.0, 0.0)))
        add(Bone.PELVIS, rod(V(0.0, 0.03, 0.0), V(0.0, Build.PELVIS, -0.01)))
        add(Bone.WAIST, rod(Build.WAIST))
        add(Bone.CHEST, rod(Build.CHEST))
        add(Bone.CHEST, ball(0.078).at(y = 0.13, z = 0.01))
        val sh = V(Build.SHOULDER, Build.CHEST - Build.SHOULDER_DROP, 0.02)
        add(Bone.CHEST, rod(V(-sh.x, sh.y, sh.z), sh))
        add(Bone.NECK, rod(Build.NECK))
        add(Bone.HEAD, ball(0.125).at(y = 0.115, z = 0.01))
        both(Bone::arm) { ball(0.032) }
        both(Bone::arm) { rod(Build.UPPER_ARM) }
        both(Bone::forearm) { ball(0.03) }
        both(Bone::forearm) { rod(Build.FOREARM) }
        hands({ flatBead(0.04) }, { ball(0.04).at(y = Build.GRIP) })
        both(Bone::hand) { rod(Build.GRIP) }
        both(Bone::thigh) { ball(0.036) }
        both(Bone::thigh) { rod(Build.THIGH) }
        both(Bone::shin) { ball(0.034) }
        both(Bone::shin) { rod(Build.SHIN) }
        both(Bone::foot) { ball(0.028) }
        both(Bone::foot) { rod(V.ZERO, V(0.0, 0.065, SOLE + 0.042)) }
        both(Bone::foot) { blob(0.042, 0.062, 0.042).at(y = 0.065, z = SOLE + 0.042) }
    }

    /**
     * 7. A chibi bean: a very large head on a trunk whose three parts swell into one bean, with thick limbs. The bones keep
     * their lengths, so the head is as large as the shoulders let it be and the figure stands about five heads tall, not three.
     */
    val chibi = rigid("chibi") {
        add(Bone.PELVIS, blob(0.15, 0.115, 0.125).at(y = 0.035))
        add(Bone.WAIST, blob(0.152, 0.13, 0.128).at(y = 0.085, z = 0.005))
        add(Bone.CHEST, blob(0.148, 0.155, 0.122).at(y = 0.12))
        add(Bone.HEAD, ball(0.185).at(y = 0.14, z = 0.02))
        both(Bone::arm) { pill(Build.UPPER_ARM, 0.062, 0.054) }
        both(Bone::forearm) { pill(Build.FOREARM + PAST - 0.042, 0.047, 0.042) }
        hands({ blob(0.05, 0.056, (PALM - BACK) / 2).at(y = Build.GRIP, z = (PALM + BACK) / 2) }, { ball(0.052).at(y = Build.GRIP) })
        both(Bone::thigh) { pill(Build.THIGH, 0.094, KNEE + 0.002) }
        both(Bone::shin) { pill(Build.SHIN - 0.02, 0.049, 0.044).at(z = -0.006) }
        both(Bone::foot) { blob(0.06, 0.09, 0.045).at(y = 0.04, z = SOLE + 0.045) }
    }

    /**
     * 8. A heroic wedge: a small head, a chest as broad as the shoulders that narrows sharply to the waist, and limbs that
     * are cones, each wide where it starts and narrow where it ends, the next one starting wide over that end so no joint shows.
     */
    val hero = rigid("hero") {
        // The trunk in three parts that cross each other squarely, so each joint is hidden without two surfaces lying along
        // each other: hips with a rounded top, a ball for the waist, and the chest's narrow end sunk in that ball.
        add(Bone.PELVIS, domed(20, 0.045, 0.06, listOf(Ring(-0.05, 0.088, 0.078), Ring(-0.01, 0.132, 0.1), Ring(0.03, 0.138, 0.102), Ring(0.07, 0.126, 0.096), Ring(0.105, 0.108, 0.086))))
        add(Bone.WAIST, blob(0.098, 0.095, 0.082).at(y = 0.075))
        add(
            Bone.CHEST,
            domed(24, 0.03, 0.035, listOf(Ring(-0.075, 0.082, 0.068), Ring(-0.035, 0.098, 0.08), Ring(0.005, 0.118, 0.092), Ring(0.045, 0.138, 0.102, 0.004), Ring(0.085, 0.158, 0.11, 0.008), Ring(0.125, 0.178, 0.115, 0.01), Ring(0.165, 0.194, 0.116, 0.01), Ring(0.2, 0.2, 0.112, 0.01), Ring(0.23, 0.196, 0.104, 0.008), Ring(0.255, 0.178, 0.092, 0.004))),
        )
        add(Bone.NECK, pill(0.09, 0.05, 0.042).at(y = -0.01))
        add(Bone.HEAD, blob(0.074, 0.09, 0.088, top = 0.115).at(y = 0.085, z = 0.015))
        both(Bone::arm) { pill(Build.UPPER_ARM, 0.068, 0.04) }
        both(Bone::forearm) { pill(Build.FOREARM + PAST - 0.029, 0.053, 0.029) }
        hands({ pill(0.085, 0.038, 0.024, deep = 0.55).at(y = 0.01) }, { pill(0.06, 0.036, 0.032, deep = 0.9).at(y = 0.03) })
        both(Bone::thigh) { pill(Build.THIGH, 0.098, 0.045) }
        both(Bone::shin) { pill(Build.SHIN, KNEE, 0.032).at(z = -0.006) }
        both(Bone::foot) { pill(0.125, 0.04, 0.022).along(V(0.0, -0.01, SOLE + 0.04), V(0.0, 0.115, SOLE + 0.022), V.UP) }
        both(Bone::toes) { pill(0.045, 0.02, 0.014).at(y = 0.0, z = -0.004) }
    }

    /** 9. Twisted balloons: every bone a fat ellipsoid that swells in its middle and pinches to almost nothing on each joint. */
    val balloons = rigid("balloons") {
        /** A balloon down a bone [len] long, [r] thick in its middle, reaching [past] beyond each joint. */
        fun balloon(len: Double, r: Double, past: Double = 0.012, deep: Double = 1.0) = blob(r, len / 2 + past, r * deep).at(y = len / 2)
        add(Bone.PELVIS, blob(0.145, 0.12, 0.115).at(y = 0.0))
        add(Bone.CHEST, blob(0.165, 0.245, 0.125).at(y = 0.055))
        add(Bone.NECK, balloon(Build.NECK, 0.045, 0.02))
        add(Bone.HEAD, ball(0.118).at(y = 0.105, z = 0.01))
        both(Bone::arm) { balloon(Build.UPPER_ARM, 0.062) }
        both(Bone::forearm) { balloon(Build.FOREARM, 0.052, 0.004) }
        hands({ blob(0.04, 0.072, (PALM - BACK) / 2).at(y = 0.064, z = (PALM + BACK) / 2) }, { blob(0.04, 0.068, 0.032).at(y = 0.064) })
        both(Bone::thigh) { balloon(Build.THIGH, 0.088).at(z = -0.01) }
        both(Bone::shin) { balloon(Build.SHIN, 0.064).at(z = -0.016) }
        both(Bone::foot) { blob(0.05, 0.1, 0.04).at(y = 0.045, z = SOLE + 0.04) }
    }

    /**
     * 10. Muscle masses: an anatomy of ellipsoids, one to a muscle group and each fixed to its bone, over a core that fills
     * the trunk. Where a stretch is felt lights the whole of each mass it reaches.
     */
    val muscles = muscles("muscles")

    /** The muscle masses with the Build setting: [m] scales how thick every muscle is, [core] the trunk under them and [chest] the pectorals again. */
    private fun muscles(name: String, m: Double = 1.0, core: Double = 1.0, chest: Double = 1.0) = rigid(name, whole = true) {
        /** A muscle: a [blob] [m] times as thick. */
        fun mass(rx: Double, ry: Double, rz: Double, top: Double = ry, k: Double = m) = blob(rx * k, ry, rz * k, top)
        add(Bone.HEAD, blob(0.078, 0.095, 0.092, top = 0.12).at(y = 0.088, z = 0.015))
        add(Bone.NECK, mass(0.05, 0.075, 0.052).at(y = 0.04))
        // The chest: ribcage, pectorals, lats and the upper back.
        add(Bone.CHEST, blob(0.128 * core, 0.155, 0.092 * core).at(y = 0.125))
        both({ Bone.CHEST }) { s -> mass(0.088, 0.068, 0.05, k = m * chest).at(s * 0.076, 0.168, 0.066) }
        both({ Bone.CHEST }) { s -> mass(0.066, 0.135, 0.062).at(s * 0.102, 0.105, -0.042) }
        add(Bone.CHEST, mass(0.145, 0.078, 0.055).at(y = 0.225, z = -0.048))
        // The waist: abdomen in front, lower back behind.
        add(Bone.WAIST, blob(0.098 * core, 0.118, 0.07 * core).at(y = 0.085, z = 0.03))
        add(Bone.WAIST, blob(0.115 * core, 0.11, 0.07 * core).at(y = 0.085, z = -0.03))
        // The hips and glutes.
        add(Bone.PELVIS, blob(0.142 * core, 0.088, 0.092 * core).at(y = 0.035))
        both({ Bone.PELVIS }) { s -> mass(0.085, 0.092, 0.082).at(s * 0.076, 0.0, -0.052) }
        // Deltoid, biceps and triceps.
        both(Bone::arm) { s -> mass(0.062, 0.078, 0.066).at(-s * 0.012, 0.04, 0.0) }
        both(Bone::arm) { mass(0.041, 0.105, 0.042).at(y = 0.175, z = 0.021) }
        both(Bone::arm) { mass(0.041, 0.115, 0.042).at(y = 0.165, z = -0.022) }
        both(Bone::forearm) { mass(0.044, 0.07, 0.042, top = 0.185).at(y = 0.068) }
        hands({ blob(0.037, 0.06, (PALM - BACK) / 2).at(y = 0.07, z = (PALM + BACK) / 2) }, { blob(0.037, 0.056, 0.031).at(y = 0.072) })
        // Quadriceps and hamstrings, calf and shin.
        both(Bone::thigh) { mass(0.074, 0.215, 0.064).at(y = 0.215, z = 0.03) }
        both(Bone::thigh) { mass(0.064, 0.2, 0.06).at(y = 0.225, z = -0.036) }
        both(Bone::shin) { mass(0.052, 0.105, 0.052, top = 0.23).at(y = 0.125, z = -0.024) }
        both(Bone::shin) { mass(0.036, 0.215, 0.036).at(y = 0.225, z = 0.016) }
        both(Bone::foot) { blob(0.047, 0.1, 0.04).at(y = 0.045, z = SOLE + 0.04) }
    }

    val all = listOf(capsules, layFigure, beads, boxes, paper, stick, chibi, hero, balloons, muscles)

    /**
     * What the app's Gender and Build settings could do to two of the concepts, where a build is only a few numbers: the
     * capsules male or female, each athletic (the concept as it is, for the male), normal or bodybuilder, and the muscle
     * masses in the three builds. Scaled alone, the masses do not make a female figure: that would take masses of its own.
     */
    val builds = listOf(
        capsules("capsules-male-normal", limb = 0.92, body = 1.1, hips = 1.04, shoulders = 0.95),
        capsules("capsules-male-bodybuilder", limb = 1.22, body = 1.1, shoulders = 1.2),
        capsules("capsules-female", limb = 0.9, body = 0.9, hips = 1.08, shoulders = 0.86),
        capsules("capsules-female-normal", limb = 0.88, body = 0.98, hips = 1.14, shoulders = 0.84),
        capsules("capsules-female-bodybuilder", limb = 1.08, body = 0.96, hips = 1.1, shoulders = 1.02),
        muscles("muscles-normal", m = 0.93, core = 1.1, chest = 0.92),
        muscles("muscles-bodybuilder", m = 1.24, core = 1.04, chest = 1.06),
    )
}
