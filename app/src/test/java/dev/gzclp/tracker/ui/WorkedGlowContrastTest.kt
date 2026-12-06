package dev.gzclp.tracker.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.sqrt

/**
 * The muscles a move works stand off the rest of the figure in every theme, Liquid Glass too: the lit body and the lit
 * highlight lie at least [MIN] apart in Oklab, and further than a stretch's paler glow does.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class WorkedGlowContrastTest {
    private val themes = Palettes.all + Palettes.all.map { it.glassed }

    private fun far(a: Int, b: Int): Float {
        val x = Color(a).convert(ColorSpaces.Oklab); val y = Color(b).convert(ColorSpaces.Oklab)
        val dl = x.red - y.red; val da = x.green - y.green; val db = x.blue - y.blue
        return sqrt(dl * dl + da * da + db * db)
    }

    @Test fun theWorkedMusclesReadAgainstTheBody() {
        for (p in themes) {
            val t = Tones(p, look)
            val body = t.body.last(); val at = (HOT * (t.worked.size - 1)).toInt()
            val worked = far(body, t.worked[at]); val stretch = far(body, t.accent[at])
            assertTrue("${p.id} %.3f < $MIN".format(worked), worked >= MIN)
            assertTrue("${p.id} %.3f <= stretch's %.3f".format(worked, stretch), worked > stretch)
        }
    }

    private companion object { const val MIN = 0.08f }
}
