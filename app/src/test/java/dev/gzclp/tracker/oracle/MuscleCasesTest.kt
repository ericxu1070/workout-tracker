package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.ui.BodyPaths
import dev.gzclp.tracker.ui.muscleAt
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * `oracle/cases/muscle_at.json` is what `muscleAt` gives now on a grid of pixel centers over each body view, with no slop and
 * with a finger's (50 units, about 12 dp on the Exercises map). A point whose four neighbours one unit away answer differently
 * is left out: the Kotlin test rounds to whole units and Flutter's does not, so they may part within a unit of an edge.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class MuscleCasesTest {
    @Test
    fun casesMatchTheCheckedInFile() {
        val file = File("../oracle/cases/muscle_at.json")
        val now = EngineCasesB.text(cases())
        if (System.getProperty("gzclp.updateGolden") != null) return file.writeText(now)
        assertEquals("stale oracle/cases/muscle_at.json; rerun with -PgzclpUpdateGolden=1", true, file.exists() && file.readText() == now)
    }

    private fun cases() = listOf("mf", "mb", "ff", "fb").flatMap { id ->
        val v = BodyPaths.views.getValue(id)
        listOf(0f to 24, 50f to 32).map { (slop, step) ->
            fun at(x: Float, y: Float) = v.muscleAt(x, y, slop)?.name
            val points = (0 until (v.h / step).toInt()).flatMap { j ->
                (0 until (v.w / step).toInt()).mapNotNull { i ->
                    val x = v.x + i * step + step / 2 + 0.5f
                    val y = v.y + j * step + step / 2 + 0.5f
                    val m = at(x, y)
                    val edge = listOf(x - 1 to y, x + 1 to y, x to y - 1, x to y + 1).any { (a, b) -> at(a, b) != m }
                    if (edge) null else listOf(x.toDouble(), y.toDouble(), m)
                }
            }
            EngineCasesB.j(mapOf("in" to mapOf("view" to id, "slop" to slop.toDouble()), "out" to points))
        }
    }
}
