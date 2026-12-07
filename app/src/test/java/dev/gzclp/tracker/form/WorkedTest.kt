package dev.gzclp.tracker.form

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.Muscles
import dev.gzclp.tracker.stretch.StretchMoves
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.sign

/** The figure lights the muscles `log/Muscles.kt` gives a move: each muscle where it sits, what it trains full, what helps at [Worked.HELPS]. */
class WorkedTest {
    private val mesh = Figure.mesh
    private val n = mesh.verts

    /** Each muscle lit alone at full strength, per vertex, on both sides, the left ([L]) or the right ([R]). The nape follows the head, so the traps reach it. */
    private val sided = listOf(0, L, R).associateWith { side -> Muscle.entries.associateWith { Focus(0.1, *Worked.spots(listOf(it), 1.0, side).toTypedArray()).figure } }
    private val alone = sided.getValue(0)

    /** The side [id]'s figure works, 0 for both. */
    private fun side(id: String) = Motions.of(id).side

    /** Which way a muscle's fully lit skin faces at rest: its normal's mean toward the front, the back, or out of the body's side. */
    private enum class Face { FRONT, BACK, OUT, IN, ANY }

    private val where: Map<Muscle, Pair<Set<String>, Face>> = mapOf(
        Muscle.CHEST to (setOf("CHEST") to Face.FRONT),
        Muscle.SHOULDERS to (setOf("ARM", "CHEST") to Face.OUT),
        Muscle.REAR_DELTS to (setOf("ARM", "CHEST") to Face.BACK),
        Muscle.BICEPS to (setOf("ARM") to Face.FRONT),
        Muscle.TRICEPS to (setOf("ARM") to Face.BACK),
        Muscle.FOREARMS to (setOf("FOREARM", "HAND") to Face.ANY),
        Muscle.ABS to (setOf("WAIST", "CHEST") to Face.FRONT),
        Muscle.OBLIQUES to (setOf("WAIST", "CHEST", "PELVIS") to Face.OUT),
        Muscle.TRAPS to (setOf("CHEST", "NECK", "HEAD") to Face.BACK),
        Muscle.UPPER_BACK to (setOf("CHEST") to Face.BACK),
        Muscle.LOWER_BACK to (setOf("WAIST", "PELVIS") to Face.BACK),
        Muscle.GLUTES to (setOf("PELVIS", "THIGH") to Face.BACK),
        Muscle.QUADS to (setOf("THIGH") to Face.FRONT),
        Muscle.HAMSTRINGS to (setOf("THIGH") to Face.BACK),
        Muscle.ADDUCTORS to (setOf("THIGH") to Face.IN),
        Muscle.CALVES to (setOf("SHIN") to Face.BACK),
    )

    @Test fun eachMuscleLightsWhereItSits() {
        assertEquals(Muscle.entries.toSet(), where.keys)
        for ((m, w) in alone) {
            val core = (0 until n).filter { w[it] >= 0.99f }
            assertTrue("$m lights ${core.size} vertices", core.size >= 20)
            val (bones, face) = where.getValue(m)
            for (i in core) assertTrue("$m lights ${Bone.entries[Figure.lead[i]]} at ${mesh.pos[i * 3]} ${mesh.pos[i * 3 + 1]} ${mesh.pos[i * 3 + 2]}", Bone.entries[Figure.lead[i]].name.removeSuffix("_L").removeSuffix("_R") in bones)
            val left = core.count { mesh.pos[it * 3] > 0 }
            assertTrue("$m lights $left of ${core.size} on the left", abs(left - core.size / 2.0) < core.size * 0.15)
            fun mean(f: (Int) -> Float) = core.sumOf { f(it).toDouble() } / core.size
            val z = mean { mesh.norm[it * 3 + 2] }
            val out = mean { mesh.norm[it * 3] * sign(mesh.pos[it * 3]) }
            when (face) {
                Face.FRONT -> assertTrue("$m faces $z forward", z > 0.3)
                Face.BACK -> assertTrue("$m faces $z forward", z < -0.3)
                Face.OUT -> assertTrue("$m faces $out out", out > 0.3)
                Face.IN -> assertTrue("$m faces $out out", out < -0.3)
                Face.ANY -> {}
            }
        }
    }

    /** Every catalog move, a new one too: one with no muscles in `log/Muscles.kt` would ship plain. */
    @Test fun everyCatalogMoveLightsItsMuscles() {
        for (e in Catalog.all) {
            val f = Worked.of(e.id)
            assertNotNull("${e.id} has no highlight", f)
            assertEquals("${e.id} peaks", 1f, f!!.figure.max(), 1e-3f)
        }
    }

    /** Every move, vertex by vertex; then the squat by name: quads and glutes full, lower back faint, chest, arms, hamstrings and calves plain. */
    @Test fun aMoveLightsWhatItTrainsFullWhatHelpsFaintAndNothingElse() {
        for (e in Catalog.all) {
            val t = Muscles.of(e.id) ?: continue
            val lit = Worked.of(e.id)!!.figure
            val helps = t.secondary - t.primary.toSet()
            val one = sided.getValue(side(e.id))
            for (i in 0 until n) {
                val trains = t.primary.maxOf { one.getValue(it)[i] }
                val helped = helps.maxOfOrNull { one.getValue(it)[i] } ?: 0f
                assertEquals("${e.id} vertex $i", maxOf(trains, (Worked.HELPS * helped).toFloat()), lit[i], 1e-4f)
            }
        }
        val squat = Worked.of("squat")!!.figure
        fun peak(m: Muscle, only: Boolean = true) = (0 until n).filter { alone.getValue(m)[it] >= 0.99f && (!only || Muscle.entries.none { o -> o != m && alone.getValue(o)[it] > 0f }) }.maxOfOrNull { squat[it] } ?: Float.NaN
        assertEquals(1f, peak(Muscle.QUADS), 1e-4f)
        assertEquals(1f, peak(Muscle.GLUTES, only = false), 1e-4f)
        assertEquals(Worked.HELPS.toFloat(), peak(Muscle.LOWER_BACK), 1e-4f)
        for (m in listOf(Muscle.CHEST, Muscle.BICEPS, Muscle.HAMSTRINGS, Muscle.CALVES)) assertEquals("$m", 0f, peak(m), 0f)
    }

    @Test fun theHighlightRisesWithTheRepWhileTheFigureMoves() {
        val rep = Tempo(1.0, 0.3, 1.5, 0.5)
        val start = Worked.strength(rep, 0.0, moving = true)
        val far = Worked.strength(rep, 1.0, moving = true)
        assertEquals(Worked.FLOOR, start, 0f)
        assertEquals(1f, far, 0f)
        assertTrue("$start < ${Worked.strength(rep, 0.5, moving = true)} < $far", start < Worked.strength(rep, 0.5, moving = true) && Worked.strength(rep, 0.5, moving = true) < far)
        for (d in listOf(0.0, 0.5, 1.0)) {
            assertEquals("still at $d", 1f, Worked.strength(rep, d, moving = false), 0f)
            assertEquals("a hold at $d", 1f, Worked.strength(Tempo(0.0, 30.0, 0.0, 0.0), d, moving = true), 0f)
        }
        assertEquals("a flow", 1f, Worked.strength(Tempo(2.0, 0.0, 0.0, 0.0, from = 0.0), 0.2, moving = true), 0f)
    }

    /** A hold does not move, so its figure lights full from the start of its settle, not rising with it. */
    @Test fun aCatalogHoldLightsFullFromTheStart() {
        for (m in Catalog.all) Worked.of(m.id)?.let { assertEquals(m.id, m.id in Catalog.hold, it.held) }
        assertTrue(Catalog.hold.containsAll(listOf("plank", "side_plank", "wall_sit")))
    }

    @Test fun aMoveThatNamesNoMuscleDrawsPlain() {
        assertNull(Muscles.of("zzz_custom_move"))
        assertNull(Worked.of("zzz_custom_move"))
    }

    /** Which way a move's figure works is a fact of the figure, so each one-sided move's names it, the left or the right. */
    @Test fun everyOneSidedMoveNamesTheSideItWorks() {
        for (id in Catalog.oneSided) assertTrue("$id works ${side(id)}", side(id) == L || side(id) == R)
    }

    private fun limb(b: Bone, side: Int) = b.name.endsWith(if (side == L) "_L" else "_R")
    private fun key(s: Spot) = listOf(s.bone, s.at.x, s.at.y, s.at.z)

    /**
     * A one-sided move lights no spot on its idle arm or leg, and on the trunk lights its idle side only where a muscle runs down
     * the middle (abs, lower back); the side plank, down on its left forearm, lights that side's obliques, shoulder and glute.
     */
    @Test fun aOneSidedMoveLightsOnlyTheSideThatWorks() {
        val middle = Worked.spots(Worked.MIDLINE, 1.0).map(::key).toSet()
        val moves = Catalog.all.map { it.id }.filter { Muscles.of(it) != null && side(it) != 0 }
        assertTrue(moves.toSet().containsAll(Catalog.oneSided + "side_plank"))
        for (id in moves) {
            val side = side(id)
            val spots = Worked.of(id)!!.spots
            for (s in spots) {
                assertTrue("$id lights its idle ${s.bone}", !limb(s.bone, -side))
                if (!limb(s.bone, side)) assertTrue("$id lights its idle side's ${s.bone} at ${s.at}", s.at.x * side >= 0 || key(s) in middle)
            }
            assertTrue("$id lights its working limb", spots.any { limb(it.bone, side) } || Muscles.of(id)!!.primary.all { it in Worked.MIDLINE })
        }
        val plank = Worked.of("side_plank")!!.spots.map { it.bone to (it.at.x * L > 0) }.toSet()
        assertTrue(plank.containsAll(listOf(Bone.WAIST to true, Bone.ARM_L to true, Bone.PELVIS to true)))
    }

    /** A move done with both sides lights each spot on both: every one has its mirror. */
    @Test fun aTwoSidedMoveLightsBothSides() {
        for (e in Catalog.all) {
            if (side(e.id) != 0) continue
            val spots = Worked.of(e.id)?.spots ?: continue
            val keys = spots.map(::key).toSet()
            for (s in spots) assertTrue("${e.id} lights ${s.bone} at ${s.at} without its mirror", key(s.mirrored()) in keys)
        }
        assertTrue(Worked.of("squat")!!.spots.map { it.bone }.containsAll(listOf(Bone.THIGH_L, Bone.THIGH_R)))
    }

    /**
     * Standing at rest, each adductor spot, the exercises' and the three adductor stretches', sits on the side of its thigh facing
     * the other leg; and a stretch's glow, wider than a muscle's, lights none of the thigh's outside fully.
     */
    @Test fun theAdductorsLightTheInnerThigh() {
        val rest = Poser().apply { pelvis(V(0.0, STAND, 0.0)); finish() }
        val stretches = listOf("hips_foam_roll_adductors", "hips_cossack_squat", "hips_rocking_frog").map { StretchMoves.of(it)!! }
        val spots = Worked.spots(listOf(Muscle.ADDUCTORS), 1.0).map { "adductors" to it } + stretches.flatMap { m -> m.focus.spots.map { m.id to it } }
        for ((what, s) in spots) {
            val thigh = rest[s.bone]
            assertTrue("$what on ${s.bone}", s.bone == Bone.THIGH_L || s.bone == Bone.THIGH_R)
            val at = thigh.at(s.at.x, s.at.y, s.at.z).x
            val axis = thigh.at(0.0, s.at.y, 0.0).x
            assertTrue("$what at ${s.at} on ${s.bone} sits at x $at, its thigh's middle at $axis", abs(at) < abs(axis))
        }
        for (m in stretches) {
            val w = m.focus.figure
            val full = (0 until n).filter { w[it] >= 0.99f && Bone.entries[Figure.lead[it]].name.startsWith("THIGH") }
            val inward = full.map { -mesh.norm[it * 3] * sign(mesh.pos[it * 3]) }
            assertTrue("${m.id} lights ${full.size} vertices", full.size >= 20)
            assertTrue("${m.id} lights ${inward.count { it < -0.3 }} facing out", inward.none { it < -0.3 })
            assertTrue("${m.id} faces ${inward.average()} in", inward.average() > 0.3)
        }
    }
}
