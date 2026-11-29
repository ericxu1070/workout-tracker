package dev.gzclp.tracker.form

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.stretch.StretchMoves
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import java.io.File
import kotlin.math.max
import kotlin.math.sqrt

/**
 * Every exercise and stretch on every body, swept for what a person's body cannot do: a part inside another part, inside
 * its gear or under the floor ([Clip]); a joint bent past its range ([angles]); and a part that jumps between two moments
 * of the move. Each kind has one limit for every move. A move that cannot meet it is named in clip-allow.tsv with how far
 * it goes and why, so it cannot go further unseen.
 *
 * SWEEP=\$PWD/build/review/sweep ./gradlew testDebugUnitTest --tests 'dev.gzclp.tracker.form.ClippingTest' also writes
 * every measurement there: clip-<body>.tsv (each pose), joints-<body>.tsv (each move's range of every angle),
 * jumps-<body>.tsv, and over-<body>.tsv (what is past a limit, in clip-allow.tsv's own columns).
 */
@RunWith(Parameterized::class)
class ClippingTest(private val body: String) {
    @Before fun on() { Figure.on = true; Figure.shape = body }
    @After fun off() { Figure.on = true; Figure.shape = "male" }

    private val ids = (Catalog.all.map { it.id } + StretchMoves.ALL.map { it.id }).filter { id -> System.getenv("SWEEP_MOVES")?.ifEmpty { null }?.split(",")?.contains(id) ?: true }
    private val out = System.getenv("SWEEP")?.let { File(it).apply { mkdirs() } }
    private val allow = HashMap<Pair<String, String>, Double>().apply {
        ClippingTest::class.java.getResourceAsStream("clip-allow.tsv")!!.bufferedReader().forEachLine { line ->
            val c = line.split('\t')
            if (c.size >= 3 && !line.startsWith("#")) this[c[0] to c[1]] = c[2].toDouble()
        }
    }

    /** Fails naming every (move, kind) in [worst] (a value and where it was measured) past its limit and its allowance. */
    private fun hold(worst: Map<Pair<String, String>, Pair<Double, String>>, limit: (String) -> Double, unit: String) {
        val over = worst.filter { (k, w) -> w.first > max(limit(k.second), allow[k] ?: 0.0) }.toSortedMap(compareBy({ it.first }, { it.second }))
        out?.let { dir ->
            File(dir, "over-$body.tsv").appendText(worst.filter { (k, w) -> w.first > limit(k.second) }.entries.joinToString("") { (k, w) -> "${k.first}\t${k.second}\t${"%.1f".format(w.first)}\t${w.second}\n" })
        }
        assertTrue(over.entries.joinToString("\n", "$body:\n") { (k, w) -> "${k.first} ${k.second}: ${"%.1f".format(w.first)} $unit at ${w.second} (limit ${limit(k.second)}, allowed ${allow[k] ?: 0.0})" }, over.isEmpty())
    }

    @Test fun noPartIsInsideAnotherItsGearOrTheFloor() {
        // The moves are measured side by side, each thread with its own figure to pose.
        val clips = ThreadLocal.withInitial { Clip() to Poser() }
        val found = ids.parallelStream().map { id ->
            val (clip, p) = clips.get()
            val m = Motions.of(id)
            id to (0..20).flatMap { k ->
                m.pose(p, k / 20.0)
                clip.measure(p)
                listOf("self" to clip.self, "fold" to clip.fold, "hard" to clip.hard, "soft" to clip.soft, "floor" to clip.floor).filter { it.second.deep > 0 }.map { (kind, f) -> Triple(k / 20.0, kind, f) }
            }
        }.toList()
        val rows = StringBuilder("move\td\tkind\tmm\twhat\n")
        val worst = HashMap<Pair<String, String>, Pair<Double, String>>()
        for ((id, poses) in found) for ((d, kind, f) in poses) {
            rows.append("$id\t$d\t$kind\t${"%.1f".format(f.deep * 1000)}\t${f.what}\n")
            if (f.deep * 1000 > (worst[id to kind]?.first ?: 0.0)) worst[id to kind] = f.deep * 1000 to "d=$d ${f.what}"
        }
        out?.let { File(it, "clip-$body.tsv").writeText(rows.toString()) }
        hold(worst, { DEEP.getValue(it) }, "mm")
    }

    /**
     * A fold has no limit, so this holds the one a pose does not ask for: standing with the arms left to hang, the upper
     * arm lies on the ribs, pressed in no further than [HANG] (it measured 19 to 30 mm across the bodies, 2026-11-29).
     */
    @Test fun aHangingArmRestsOnTheRibs() {
        val clip = Clip(); val p = Poser()
        Motion(Tempo(1.0, 0.0, 1.0, 0.0)) { pelvis(V(0.0, STAND, 0.0)); feet() }.pose(p, 0.0)
        clip.measure(p)
        val deep = clip.folds.filter { (k, _) -> "ARM_" in k && "FOREARM" !in k && ("CHEST" in k || "WAIST" in k) }.values.maxOrNull() ?: 0.0
        assertTrue("$body: a hanging upper arm lies ${"%.0f".format(deep * 1000)} mm in the ribs", deep * 1000 <= HANG)
    }

    @Test fun noJointBendsPastWhatAPersonCan() {
        val p = Poser()
        val rows = StringBuilder("move\tjoint\tmin\tmax\n")
        val worst = HashMap<Pair<String, String>, Pair<Double, String>>()
        for (id in ids) {
            val m = Motions.of(id)
            val range = LinkedHashMap<String, DoubleArray>()
            for (k in 0..20) {
                m.pose(p, k / 20.0)
                for ((name, a) in p.angles()) {
                    range.getOrPut(name) { doubleArrayOf(a, a) }.let { it[0] = minOf(it[0], a); it[1] = maxOf(it[1], a) }
                    val joint = name.removeSuffix(" L").removeSuffix(" R")
                    val (lo, hi) = RANGE.getValue(joint)
                    val past = maxOf(lo - a, a - hi)
                    if (past > (worst[id to joint]?.first ?: 0.0)) worst[id to joint] = past to "d=${k / 20.0} $name ${"%.0f".format(a)} (range ${"%.0f".format(lo)} to ${"%.0f".format(hi)})"
                }
            }
            for ((name, r) in range) rows.append("$id\t$name\t${"%.0f".format(r[0])}\t${"%.0f".format(r[1])}\n")
        }
        out?.let { File(it, "joints-$body.tsv").writeText(rows.toString()) }
        // A twentieth of a degree: a pose set exactly on a limit lands a rounding error either side of it.
        hold(worst, { 0.05 }, "degrees past")
    }

    /**
     * A move is played in 200 steps of its own time. A step that carries a vertex further than a fast move does is halved
     * seven times toward where it moves most: a smooth move's last sliver (a 25 600th of it) carries nothing visibly, and a
     * jump is still all there. And no joint turns faster than a person's does ([SPIN]), which catches a limb that spins
     * half a turn about its own length in a few frames without ever jumping.
     */
    @Test fun noPartJumpsOrSpinsBetweenTwoMomentsOfAMove() {
        val n = Figure.mesh.verts
        val p = Poser()
        var a = FloatArray(n * 3); var b = FloatArray(n * 3)
        var who = 0
        fun at(m: Motion, d: Double, into: FloatArray) { m.pose(p, d); Figure.pose(p, into) }
        fun moved(x: FloatArray, y: FloatArray): Double {
            var far = 0f
            for (v in 0 until n) {
                val dx = x[v * 3] - y[v * 3]; val dy = x[v * 3 + 1] - y[v * 3 + 1]; val dz = x[v * 3 + 2] - y[v * 3 + 2]
                val d = dx * dx + dy * dy + dz * dz
                if (d > far) { far = d; who = v }
            }
            return sqrt(far.toDouble()) * 1000
        }
        // Each bone's turn from its parent's frame, as a matrix in rows.
        fun turns() = Array(Bone.entries.size) { i ->
            val c = p[Bone.entries[i]]; val q = p[PARENT[i]]
            doubleArrayOf(q.x dot c.x, q.x dot c.y, q.x dot c.z, q.y dot c.x, q.y dot c.y, q.y dot c.z, q.z dot c.x, q.z dot c.y, q.z dot c.z)
        }
        val rows = StringBuilder("move\td\tkind\tvalue\tbone\n")
        val worst = HashMap<Pair<String, String>, Pair<Double, String>>()
        for (id in ids) {
            val m = Motions.of(id)
            val t = m.tempo
            // A rep eases out and back along the same poses, so its quicker way sets the pace; a flow runs straight through.
            fun d(k: Int) = if (t.flows) k / 200.0 else jerk(k / 200.0)
            val sec = (if (t.flows) t.period else minOf(t.out, t.back)) / 200
            fun look(from: Double, to: Double, x0: FloatArray, y0: FloatArray) {
                if (moved(x0, y0) < LOOK) return
                var lo = from; var hi = to; var x = x0.copyOf(); var y = y0.copyOf()
                repeat(7) {
                    val mid = (lo + hi) / 2
                    val c = FloatArray(n * 3).also { at(m, mid, it) }
                    if (moved(x, c) >= moved(c, y)) { hi = mid; y = c } else { lo = mid; x = c }
                }
                val jump = moved(x, y)
                if (jump < JUMP / 2) return
                rows.append("$id\t${"%.4f".format(lo)}\tjump\t${"%.1f".format(jump)}\t${Bone.entries[Figure.lead[who]]}\n")
                if (jump > (worst[id to "jump"]?.first ?: 0.0)) worst[id to "jump"] = jump to "d=${"%.4f".format(lo)} ${Bone.entries[Figure.lead[who]]}"
            }
            at(m, 0.0, a)
            val start = a.copyOf()
            var last = turns()
            for (k in 1..200) {
                at(m, d(k), b)
                look(d(k - 1), d(k), a, b)
                a = b.also { b = a }
                val now = turns()
                for (i in now.indices) {
                    val spin = Math.toDegrees(kotlin.math.acos((((0..8).sumOf { now[i][it] * last[i][it] } - 1) / 2).coerceIn(-1.0, 1.0))) / sec
                    if (spin > SPIN / 2) rows.append("$id\t${"%.4f".format(d(k - 1))}\tspin\t${"%.0f".format(spin)}\t${Bone.entries[i]}\n")
                    if (spin > (worst[id to "spin"]?.first ?: 0.0)) worst[id to "spin"] = spin to "d=${"%.4f".format(d(k - 1))} ${Bone.entries[i]}"
                }
                last = now
            }
            // A flow plays straight through and starts again, so its end must be its start.
            if (t.flows) moved(a, start).let { if (it > JUMP) worst[id to "jump"] = max(it, worst[id to "jump"]?.first ?: 0.0) to "from its end to its start" }
        }
        out?.let { File(it, "jumps-$body.tsv").writeText(rows.toString()) }
        hold(worst, { if (it == "jump") JUMP else SPIN }, "mm, or degrees a second")
    }

    companion object {
        @JvmStatic @Parameterized.Parameters(name = "{0}") fun bodies() = Figure.bodies.filter { System.getenv("SWEEP_BODIES")?.ifEmpty { null }?.split(",")?.contains(it) ?: true }

        /**
         * How deep, in mm, skin may run into each kind of thing. The viewer's ink line is 1.5 dp in a 240 dp card that shows
         * a sphere about 1.1 m in radius, so the line is about 15 mm of the figure wide and a third of it is 5 mm: under
         * that, a part in a rigid thing (the floor, a bar, a plate) reads as resting on it. Flesh gives, and so does a pad or
         * a foam roller, so two soft things may share twice that. What a pose builds in the pad's tone counts as soft, which
         * takes in the plain boxes and walls of the stretches.
         */
        val DEEP = mapOf("self" to 10.0, "fold" to Double.MAX_VALUE, "soft" to 10.0, "hard" to 5.0, "floor" to 5.0)

        /** The step, in mm over a 200th of a move, past which it is looked at closer, and the most a vertex may move in a 25 600th. */
        const val LOOK = 10.0

        /** The most, in mm, a hanging upper arm and the ribs may press into each other. */
        const val HANG = 35.0
        const val JUMP = 10.0

        /**
         * The fastest a joint may turn, in degrees a second of the move's own tempo: about the quickest a trained arm
         * or leg moves under load. A limb that flips half a turn in a few frames turns several times that.
         */
        const val SPIN = 1000.0

        /** Each bone's parent, by ordinal; the pelvis is its own. */
        private val PARENT = Bone.entries.map { b ->
            when (b) {
                Bone.PELVIS, Bone.WAIST -> Bone.PELVIS
                Bone.CHEST -> Bone.WAIST
                Bone.NECK -> Bone.CHEST
                Bone.HEAD -> Bone.NECK
                Bone.ARM_L, Bone.ARM_R -> Bone.CHEST
                Bone.FOREARM_L -> Bone.ARM_L
                Bone.FOREARM_R -> Bone.ARM_R
                Bone.HAND_L -> Bone.FOREARM_L
                Bone.HAND_R -> Bone.FOREARM_R
                Bone.THIGH_L, Bone.THIGH_R -> Bone.PELVIS
                Bone.SHIN_L -> Bone.THIGH_L
                Bone.SHIN_R -> Bone.THIGH_R
                Bone.FOOT_L -> Bone.SHIN_L
                Bone.FOOT_R -> Bone.SHIN_R
                Bone.TOES_L -> Bone.FOOT_L
                Bone.TOES_R -> Bone.FOOT_R
            }
        }

        /** Each joint's range in degrees, as [angles] measures it. */
        val RANGE = mapOf(
            "neck bend" to (0.0 to 70.0), "neck turn" to (-85.0 to 85.0), "spine bend" to (0.0 to 95.0), "spine turn" to (-60.0 to 60.0),
            "elbow" to (-5.0 to 155.0), "forearm" to (-15.0 to 195.0), "wrist" to (-80.0 to 95.0), "wrist side" to (-35.0 to 35.0),
            "arm behind" to (-90.0 to 70.0), "arm across" to (-90.0 to 75.0), "arm turn" to (-180.0 to 180.0),
            "knee" to (-5.0 to 160.0), "hip raise" to (0.0 to 140.0), "hip behind" to (-90.0 to 35.0), "hip across" to (-90.0 to 35.0),
            "hip turn" to (-180.0 to 180.0), "ankle" to (-75.0 to 48.0), "ankle side" to (-40.0 to 40.0), "toes" to (-45.0 to 95.0),
        )
    }
}
