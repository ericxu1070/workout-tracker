package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** An exercise page's figure shows the muscles it works lit while it stands still (Remove animations); a library row's stays plain. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class WorkedGlowStillTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    /** How many pixels of [id]'s figure, page-sized, take the Dark Blue accent's hue. */
    private fun lit(id: String, playing: Boolean?): Int {
        val p = Palettes.darkBlue
        var view: android.view.View? = null
        val shown = mutableStateOf(playing)
        rule.setContent { view = LocalView.current; GzTheme(p) { FigureWell(id, Modifier.size(379.dp, 237.dp), playing = shown.value) } }
        return rule.runOnIdle {
            val v = view!!
            val img = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) }
            val px = IntArray(img.width * img.height).also { img.getPixels(it, 0, img.width, 0, 0, img.width, img.height) }
            px.count { (it and 255) - (it shr 16 and 255) > 70 }
        }
    }

    /** A plain figure's few pixels of that hue, along its anti-aliased edges. */
    private val edge = 50

    @Test fun aStillPageLightsTheMusclesItWorks() = lit("squat", playing = false).let { assertTrue("$it lit", it > 20 * edge) }

    @Test fun aRowStaysPlain() = lit("squat", playing = null).let { assertTrue("$it lit", it < edge) }

    @Test fun aMoveThatNamesNoMuscleStaysPlain() = lit("arms", playing = false).let { assertTrue("$it lit", it < edge) }
}
