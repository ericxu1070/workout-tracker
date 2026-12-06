package dev.gzclp.tracker.form

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.Muscles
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

    /** Each muscle lit alone at full strength, per vertex. The nape follows the head, so the traps reach it. */
    private val alone = Muscle.entries.associateWith { Focus(0.1, *Worked.spots(listOf(it), 1.0).toTypedArray()).figure }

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
            for (i in 0 until n) {
                val trains = t.primary.maxOf { alone.getValue(it)[i] }
                val helped = helps.maxOfOrNull { alone.getValue(it)[i] } ?: 0f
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
}
