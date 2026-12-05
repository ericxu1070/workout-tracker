package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.form.Motions
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** With Remove animations on, an opened form figure holds still: no rep, no circling camera, no frame clock. */
@OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class FormStillTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>(effectContext = object : MotionDurationScale { override val scaleFactor = 0f })

    private fun frame(): Bitmap {
        rule.waitForIdle()
        val v = rule.activity.window.decorView
        return Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { rule.runOnUiThread { v.draw(android.graphics.Canvas(it)) } }
    }

    @Test fun theFigureHoldsStill() {
        rule.mainClock.autoAdvance = false
        rule.setContent { GzTheme(Palettes.dark) { FormView(Motions.of("squat"), Modifier.size(240.dp)) } }
        rule.mainClock.advanceTimeBy(100)
        val a = frame()
        rule.mainClock.advanceTimeBy(700)
        assertTrue("the figure moved", a.sameAs(frame()))
    }
}
