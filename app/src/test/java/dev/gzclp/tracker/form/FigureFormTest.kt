package dev.gzclp.tracker.form

import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner

/**
 * Every check in [FormTest] again with the figure drawn and solved as the one [Figure] mesh in each body, to the same limits.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
class FigureFormTest(private val body: String) : FormTest() {
    @Before fun mesh() { Figure.on = true; Figure.shape = body }
    @After fun pieces() { Figure.on = true; Figure.shape = "male" }

    /** Lying or sitting with an arm or leg along the floor, the body rests on it rather than rising off it to lift the limb. */
    @Test fun theBodyRestsOnTheFloorUnderItsLimbs() {
        val p = Poser()
        val bad = mutableListOf<String>()
        for (id in listOf("hamstrings_legs_up_wall", "spine_seated_twist", "hips_seated_piriformis")) {
            val m = Motions.of(id)
            for (k in 0..20) {
                m.pose(p, k / 20.0)
                val gap = p.lowest(Bone.TRUNK + listOf(Bone.THIGH_L, Bone.THIGH_R))
                if (gap > 0.003) bad += "$id d=${k / 20.0}: ${"%.3f".format(gap)} m off the floor"
            }
        }
        assertTrue(bad.joinToString("\n"), bad.isEmpty())
    }

    companion object {
        @JvmStatic @ParameterizedRobolectricTestRunner.Parameters(name = "{0}") fun bodies() = Figure.bodies.map { arrayOf<Any>(it) }
    }
}
