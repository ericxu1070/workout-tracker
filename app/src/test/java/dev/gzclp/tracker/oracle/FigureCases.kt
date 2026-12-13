package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.form.ACCESSORIES
import dev.gzclp.tracker.form.BODYWEIGHT
import dev.gzclp.tracker.form.Body
import dev.gzclp.tracker.form.Bone
import dev.gzclp.tracker.form.Figure
import dev.gzclp.tracker.form.Focus
import dev.gzclp.tracker.form.Frame
import dev.gzclp.tracker.form.GYM
import dev.gzclp.tracker.form.HOLDS
import dev.gzclp.tracker.form.L
import dev.gzclp.tracker.form.LIFTS
import dev.gzclp.tracker.form.Motion
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.form.ONE_SIDED
import dev.gzclp.tracker.form.Poser
import dev.gzclp.tracker.form.R
import dev.gzclp.tracker.form.SIDES
import dev.gzclp.tracker.form.STRETCHES
import dev.gzclp.tracker.form.Tempo
import dev.gzclp.tracker.form.V
import dev.gzclp.tracker.form.Worked
import dev.gzclp.tracker.form.angles
import dev.gzclp.tracker.form.buried
import dev.gzclp.tracker.form.cost
import dev.gzclp.tracker.form.jerk
import dev.gzclp.tracker.form.past
import dev.gzclp.tracker.form.phase
import dev.gzclp.tracker.form.spline
import dev.gzclp.tracker.oracle.EngineCasesB.j
import dev.gzclp.tracker.stretch.StretchMoves
import kotlinx.serialization.json.JsonElement
import java.util.Random

/**
 * Seeded inputs and the Kotlin outputs for the 3D figure (`form/`), one list per `oracle/cases/figure_<name>.json`: the
 * mesh each body reads, seeded poses skinned and costed, every move's solved poses at four points of its rep, a few moves
 * on every body, and the muscles and stretches each lights. A double is rounded to 1e-9, below the 1e-6 m the Dart
 * replay holds it to.
 */
object FigureCases {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf(
        "figure_rig" to ::rig,
        "figure_lifts" to { moves((LIFTS + ACCESSORIES + GYM).keys) },
        "figure_bodyweight" to { moves((BODYWEIGHT + HOLDS + ONE_SIDED).keys) },
        "figure_stretches" to { moves(STRETCHES.keys) },
        "figure_bodies" to ::bodies,
        "figure_focus" to ::focus,
    )

    /** Where in a rep each move is posed: both ends and two points between the 1/32 steps it is solved at. */
    private val DS = listOf(0.0, 0.41, 0.77, 1.0)

    private fun case(input: Map<String, Any?>, out: Any?): JsonElement = j(mapOf("in" to input, "out" to out))

    private fun n(x: Double): Any = if (x.isFinite()) Math.round(x * 1e9) / 1e9 else x.toString()

    private fun v(x: V) = listOf(n(x.x), n(x.y), n(x.z))

    /** A seeded input as drawn, so the replay starts where Kotlin did. */
    private fun raw(x: V) = listOf(x.x, x.y, x.z)

    private fun frame(f: Frame) = v(f.o) + v(f.x) + v(f.y) + v(f.z)

    private fun <T> withBody(body: String, block: () -> T): T {
        val was = Figure.shape
        Figure.shape = body
        try { return block() } finally { Figure.shape = was }
    }

    /** About 60 vertices spread over the mesh, the same on every body. */
    private fun sample(nv: Int, count: Int = 60) = (0 until count).map { (it * nv) / count + (it * 7) % 13 }

    private fun skinned(p: Poser, normals: Boolean): List<Any> {
        val nv = Figure.mesh.verts
        val pos = FloatArray(nv * 3)
        val norm = FloatArray(nv * 3)
        Figure.pose(p, pos, if (normals) norm else null)
        return sample(nv).flatMap { i ->
            val at = (0..2).map { n(pos[i * 3 + it].toDouble()) }
            if (normals) at + (0..2).map { n(norm[i * 3 + it].toDouble()) } else at
        }
    }

    private fun gear(p: Poser) = p.gear.map { g ->
        val kind = when (g.mesh) { Body.rod -> "rod"; Body.ball -> "ball"; Body.box -> "box"; else -> "?" }
        listOf(kind, g.tone.name, g.held, g.seen, g.piece, n(g.sx), n(g.sy), n(g.sz)) + frame(g.frame)
    }

    /** A pose's solver state, its 19 frames, its gear and a sample of its skin. */
    private fun pose(p: Poser): Map<String, Any?> = mapOf(
        "shift" to v(p.shift),
        "swivel" to p.swivel.map(::n), "spin" to p.spin.map(::n), "twist" to p.twist.map(::n), "strain" to n(p.strain),
        "fist" to SIDES.map { p.closed(it) }, "curl" to SIDES.map { n(p.curled(it)) },
        "frames" to Bone.entries.map { frame(p[it]) },
        "gear" to gear(p),
        "skin" to skinned(p, normals = false),
    )

    private fun tempo(t: Tempo) = listOf(n(t.out), n(t.pause), n(t.back), n(t.rest), t.flows, n(t.period))

    private fun motion(id: String): Map<String, Any?> {
        val m: Motion = Motions.of(id)
        val p = Poser()
        val t = m.tempo
        return mapOf(
            "tempo" to tempo(t),
            "at" to listOf(0.0, 0.37, 1.9, t.period * 0.61, t.period * 1.27, -0.45).map { n(t.at(it)) },
            "balance" to m.balance, "ground" to m.ground, "yaw" to m.yaw?.toDouble(), "side" to m.side,
            "center" to m.center.map { n(it.toDouble()) }, "radius" to n(m.radius.toDouble()),
            "still" to DS.map { d -> m.still(d).let { (c, r) -> c.map { n(it.toDouble()) } + n(r.toDouble()) } },
            "poses" to DS.map { d -> m.pose(p, d); pose(p) },
        )
    }

    /** Each move solved on [ids]' body, several at once: each thread poses its own figure, and the cases come out in [ids]' order. */
    private fun solved(ids: Collection<String>): List<Map<String, Any?>> = ids.toList().parallelStream().map { motion(it) }.toList()

    private fun moves(ids: Collection<String>): List<JsonElement> {
        val all = ids.sorted()
        return withBody("male") { all.zip(solved(all)).map { (id, out) -> case(mapOf("id" to id, "body" to "male"), out) } }
    }

    /** Moves that sit, lie, hang, press or flow on every body but the man, whose own cases are the other files. */
    private fun bodies(): List<JsonElement> {
        val ids = listOf("squat", "bench", "deadlift", "pull_up", "plank", "hamstrings_pancake", "shoulders_foam_roll_rear", "dumbbell_curl")
        return Figure.bodies.filter { it != "male" }.flatMap { body ->
            withBody(body) { ids.zip(solved(ids)).map { (id, out) -> case(mapOf("id" to id, "body" to body), out) } }
        }
    }

    private fun Random.between(a: Double, b: Double) = a + (b - a) * nextDouble()

    private fun Random.dir() = V(between(-1.0, 1.0), between(-1.0, 1.0), between(-1.0, 1.0)).unit()

    /**
     * A pose put together from the Poser's own calls at seeded angles and targets, as a move would: the trunk, then each arm
     * swung, gripping or laid flat, and each leg swung, standing or kneeling, with seeded elbow turns and shoulder twists.
     */
    private fun seeded(r: Random): Pair<Poser, Map<String, Any?>> {
        val p = Poser()
        val calls = ArrayList<Any?>()
        fun call(name: String, vararg args: Any?) { calls.add(listOf(name) + args.toList()) }
        val at = V(r.between(-0.2, 0.2), r.between(0.3, 1.0), r.between(-0.2, 0.2))
        val pitch = r.between(-90.0, 100.0); val yaw = r.between(-40.0, 40.0); val roll = r.between(-30.0, 30.0)
        p.breath = if (r.nextBoolean()) 0.0 else r.nextDouble()
        for (k in 0..1) { p.swivel[k] = if (r.nextInt(3) == 0) 0.0 else r.between(-60.0, 60.0); p.spin[k] = if (r.nextInt(3) == 0) 0.0 else r.between(-30.0, 30.0) }
        for (k in 0..1) p.twist[k] = r.between(-250.0, 250.0)
        p.pelvis(at, pitch, yaw, roll); call("pelvis", raw(at), pitch, yaw, roll)
        val waist = r.between(-20.0, 30.0); val chest = r.between(-20.0, 30.0); val side = r.between(-20.0, 20.0); val twist = r.between(-40.0, 40.0)
        p.spine(waist, chest, side, twist); call("spine", waist, chest, side, twist)
        val nod = r.between(-30.0, 40.0); val turn = r.between(-40.0, 40.0); val tilt = r.between(-20.0, 20.0); val retract = r.between(0.0, 12.0)
        p.head(nod, turn, tilt, retract); call("head", nod, turn, tilt, retract)
        if (r.nextBoolean()) {
            val up = if (r.nextBoolean()) null else r.between(-0.02, 0.05); val fwd = r.between(-0.04, 0.04); val s = listOf(0, L, R)[r.nextInt(3)]
            p.shoulders(up, fwd, s); call("shoulders", up, fwd, s)
        }
        for (s in SIDES) when (r.nextInt(4)) {
            0 -> {
                val raise = r.between(0.0, 180.0); val plane = r.between(-30.0, 140.0); val tw = r.between(-40.0, 90.0); val elbow = r.between(0.0, 140.0)
                val pronate = r.between(0.0, 180.0); val wrist = r.between(-30.0, 30.0); val fist = r.nextBoolean(); val clear = if (r.nextBoolean()) null else r.between(0.0, 25.0)
                if (clear == null) p.arm(s, raise, plane, tw, elbow, pronate, wrist, fist) else p.arm(s, raise, plane, tw, elbow, pronate, wrist, fist, clear)
                call("arm", s, raise, plane, tw, elbow, pronate, wrist, fist, clear)
            }
            1, 2 -> {
                val to = p.shoulder(s) + r.dir() * r.between(0.25, 0.62)
                val elbow = r.dir(); val palm = r.dir()
                val bar = when (r.nextInt(3)) { 0 -> null; 1 -> V.LEFT; else -> V.UP }
                val round = if (bar == null) 0 else r.nextInt(3) - 1
                p.grip(s, to, elbow, palm, bar, round); call("grip", s, raw(to), raw(elbow), raw(palm), bar?.let(::raw), round)
                if (r.nextBoolean()) { val c = r.nextDouble(); p.curl(s, c); call("curl", s, c) }
            }
            else -> {
                val to = p.shoulder(s) + r.dir() * r.between(0.3, 0.6)
                val fingers = r.dir(); val elbow = r.dir(); val ground = if (r.nextBoolean()) V.UP else r.dir()
                p.palm(s, to, fingers, elbow, ground); call("palm", s, raw(to), raw(fingers), raw(elbow), raw(ground))
                if (r.nextBoolean()) { val c = r.nextDouble(); p.curl(s, c); call("curl", s, c) }
            }
        }
        for (s in SIDES) when (r.nextInt(3)) {
            0 -> {
                val raise = r.between(-20.0, 120.0); val plane = r.between(0.0, 120.0); val tw = r.between(-30.0, 30.0)
                val knee = r.between(0.0, 130.0); val ankle = r.between(-50.0, 30.0); val toes = r.between(-20.0, 40.0)
                p.leg(s, raise, plane, tw, knee, ankle, toes); call("leg", s, raise, plane, tw, knee, ankle, toes)
            }
            1 -> {
                val ball = V(s * r.between(0.05, 0.3), r.between(0.0, 0.2), r.between(-0.3, 0.5))
                val out = r.between(0.0, 25.0); val rise = r.between(-20.0, 60.0); val knee = if (r.nextBoolean()) null else r.dir()
                val ground = if (r.nextBoolean()) V.UP else V(0.0, 0.7, -0.7); val ahead = if (r.nextBoolean()) V.FWD else V.UP; val edge = r.nextBoolean()
                p.plant(s, ball, out, rise, knee, ground, ahead, edge); call("plant", s, raw(ball), out, rise, knee?.let(::raw), raw(ground), raw(ahead), edge)
            }
            else -> {
                val knee = V(s * r.between(0.05, 0.3), r.between(0.04, 0.4), r.between(-0.3, 0.3))
                val ahead = if (r.nextBoolean()) V.FWD else V(r.between(-0.4, 0.4), 0.0, 1.0); val tuck = r.nextBoolean(); val floor = if (r.nextBoolean()) 0.0 else r.between(0.0, 0.5)
                p.kneel(s, knee, ahead, tuck, floor); call("kneel", s, raw(knee), raw(ahead), tuck, floor)
            }
        }
        p.finish()
        val input = mapOf(
            "breath" to p.breath, "swivel" to p.swivel.toList(), "spin" to p.spin.toList(), "twist" to p.twist.toList(), "calls" to calls,
        )
        return p to input
    }

    private fun rig(): List<JsonElement> {
        val bodies = Figure.bodies.map { body ->
            withBody(body) {
                val mesh = Figure.mesh
                val lead = Figure.lead
                val p = Poser()
                case(
                    mapOf("body" to body),
                    mapOf(
                        "verts" to mesh.verts, "tris" to mesh.tris, "edges" to mesh.edges.size,
                        "lead" to Bone.entries.map { b -> lead.count { it == b.ordinal } },
                        "pos" to sample(mesh.verts).flatMap { i -> (0..2).map { n(mesh.pos[i * 3 + it].toDouble()) } },
                        "tri" to sample(mesh.tris).flatMap { t -> (0..2).map { mesh.tri[t * 3 + it].toInt() } },
                        "edge" to sample(mesh.edges.size / 6).flatMap { e -> (0..5).map { mesh.edges[e * 6 + it] } },
                        "hang" to listOf(0.0, 0.035, 0.06, 0.072, 0.11).map { n(p.hang(it)) },
                        "rest" to skinned(Figure.REST, normals = true),
                    ),
                )
            }
        }
        val r = Random(41)
        val posed = listOf("male", "female", "male-normal").flatMap { body ->
            withBody(body) {
                List(if (body == "male") 40 else 6) {
                    val (p, input) = seeded(r)
                    val angles = p.angles()
                    case(
                        input + ("body" to body),
                        mapOf(
                            "strain" to n(p.strain), "frames" to Bone.entries.map { frame(p[it]) },
                            "fist" to SIDES.map { p.closed(it) }, "hand" to SIDES.map { v(p.hand(it)) },
                            "skin" to skinned(p, normals = true),
                            "lowest" to listOf(Bone.entries, Bone.TRUNK, listOf(Bone.HAND_L, Bone.FOOT_R), listOf(Bone.ARM_R, Bone.FOREARM_R)).map { n(p.lowest(it)) },
                            "com" to v(p.com()),
                            "angles" to angles.keys.toList(), "degrees" to angles.values.map(::n),
                            "buried" to SIDES.map { n(p.buried(it)) }, "past" to SIDES.map { n(p.past(it)) }, "cost" to SIDES.map { n(p.cost(it)) },
                        ),
                    )
                }
            }
        }
        val tempos = listOf(Tempo(1.7, 0.25, 1.2, 1.0), Tempo(2.0, 5.0, 1.5, 1.0), Tempo(0.0, 1.0, 0.0, 0.0), Tempo(6.0, 0.0, 0.0, 0.0, from = 0.25), Tempo(41.0, 0.0, 0.0, 0.0, from = 0.37))
        val curves = case(
            mapOf("x" to List(41) { -0.25 + it * 0.0375 }.map(::n), "keys" to listOf(0.1, 0.9, -0.3, 0.45), "tempos" to tempos.map(::tempo), "from" to listOf(null, null, null, 0.25, 0.37)),
            mapOf(
                "jerk" to List(41) { -0.25 + it * 0.0375 }.map { n(jerk(it)) },
                "phase" to List(41) { -0.25 + it * 0.0375 }.map { n(phase(it, 0.2, 0.7)) },
                "spline" to List(41) { -0.25 + it * 0.0375 }.map { n(spline(it, 0.1, 0.9, -0.3, 0.45)) },
                "at" to tempos.map { t -> List(37) { -3.0 + it * 0.83 }.map { n(t.at(it)) } },
            ),
        )
        val ids = (Catalog.all.map { it.id } + StretchMoves.ALL.map { it.id } +
            listOf("pull_ups", "Pull-ups", "pullup", "PULL UPS", "Squats", "bench-press", "dead_hangs", "chin-up", "", "unknown", "curl", "Dip", "skull crushers", "rdl"))
        val resolve = case(mapOf("ids" to ids), mapOf("resolve" to ids.map { Motions.resolve(it) }, "known" to ids.map { Motions.known(it) }))
        return bodies + posed + curves + resolve
    }

    /** Every 120th vertex: a muscle or stretch lights a patch some 10 cm across, so most of a figure's lit skin falls between them. */
    private fun shares(f: FloatArray?) = f?.let { s -> (0 until s.size step 120).map { n(s[it].toDouble()) } }

    private fun focus(f: Focus?) = f?.let {
        mapOf(
            "reach" to n(it.reach), "worked" to it.worked, "held" to it.held,
            "spots" to it.spots.map { s -> listOf(s.bone.name) + v(s.at) + listOf(n(s.reach), n(s.weight)) },
            "figure" to shares(it.figure),
        )
    }

    private fun focus(): List<JsonElement> {
        val ids = (Catalog.all.map { it.id } + listOf("pull_ups", "unknown")).distinct()
        val worked = listOf("male", "female").flatMap { body -> withBody(body) { ids.map { case(mapOf("id" to it, "body" to body), focus(Worked.of(it))) } } }
        val stretches = withBody("male") { StretchMoves.ALL.map { case(mapOf("stretch" to it.id, "body" to "male"), focus(it.focus)) } }
        val strength = case(
            mapOf("tempos" to listOf(Tempo(1.7, 0.25, 1.2, 1.0), Tempo(0.0, 5.0, 0.0, 0.0), Tempo(6.0, 0.0, 0.0, 0.0, from = 0.25)).map(::tempo), "from" to listOf(null, null, 0.25)),
            listOf(Tempo(1.7, 0.25, 1.2, 1.0), Tempo(0.0, 5.0, 0.0, 0.0), Tempo(6.0, 0.0, 0.0, 0.0, from = 0.25)).map { t ->
                listOf(-0.2, 0.0, 0.3, 0.77, 1.0, 1.4).flatMap { d -> listOf(true, false).map { n(Worked.strength(t, d, it).toDouble()) } }
            },
        )
        return worked + stretches + strength
    }
}
