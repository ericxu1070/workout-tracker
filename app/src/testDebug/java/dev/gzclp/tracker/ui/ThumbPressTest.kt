package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Read off real pixels: a finger on a pill selector's segment draws nothing there, no gray press pill and no give, in Liquid Glass (Loaded,
 * where a press sinks deeper) or Performance. The press showed a gray pill under the tapped segment before the sliding pill reached it.
 * The pill stays put here (a segmented control picks as the finger lifts; the tab bar's caller declines the tab), so any change is the press.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ThumbPressTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    /** Pixels under [label]'s segment (its label's box, widened to the segment's height) before and while a finger rests on it: they must match. */
    private fun assertPressDrawsNothing(p: Palette, label: String, content: @Composable () -> Unit) {
        rule.setContent { CompositionLocalProvider(LocalMotion provides remember { Motion(if (p.glass) LoadedEffects else emptySet()) }) { GzTheme(p) { content() } } }
        rule.waitForIdle()
        val b = rule.onNodeWithText(label).fetchSemanticsNode().boundsInRoot
        val px = rule.density.density
        // The label and a margin round it, inside its segment: where the press pill drew.
        val area = Rect(b.left - 8 * px, b.top - 4 * px, b.right + 8 * px, b.bottom + 4 * px)
        fun shot(): IntArray {
            val v = rule.activity.window.decorView
            val bmp = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { rule.runOnUiThread { v.draw(Canvas(it)) } }
            val w = area.width.toInt()
            return IntArray(w * area.height.toInt()).also { bmp.getPixels(it, 0, w, area.left.toInt(), area.top.toInt(), w, area.height.toInt()) }
        }
        val before = shot()
        rule.onRoot().performTouchInput { down(b.center) }
        rule.mainClock.advanceTimeBy(100)
        val pressed = shot()
        rule.onRoot().performTouchInput { up() }
        assertEquals("pixels that changed under the finger", 0, before.indices.count { before[it] != pressed[it] })
    }

    @Composable private fun segmented() = Segmented(listOf("Day", "Week", "Month"), 0, {}, Modifier.padding(Space.lg))

    @Test fun segmentedInLoaded() = assertPressDrawsNothing(Palettes.glass, "Month") { segmented() }
    @Test fun segmentedInLightLoaded() = assertPressDrawsNothing(Palettes.light.glassed, "Month") { segmented() }
    @Test fun segmentedInPerformance() = assertPressDrawsNothing(Palettes.light, "Month") { segmented() }
    @Test fun tabBarInLoaded() = assertPressDrawsNothing(Palettes.glass, "History") { TabBar(Tab.Workout) {} }
    @Test fun tabBarInPerformance() = assertPressDrawsNothing(Palettes.dark, "History") { TabBar(Tab.Workout) {} }
}
