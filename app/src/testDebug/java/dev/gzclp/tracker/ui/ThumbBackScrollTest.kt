package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.activity.ComponentActivity
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.RoborazziTaskType
import com.github.takahirom.roborazzi.captureRoboImage
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Back from an exercise's page, then the list scrolled at once and on past the page's landing: from 450 ms on, the row's
 * thumbnail is in its row on every frame, in both motion modes (#187). Its well's edges and the row around them are read,
 * where the figure never draws: its pose still eases back to the row's then, by design.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ThumbBackScrollTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    @get:Rule val dir = TemporaryFolder()

    @Test fun performanceThumbStaysInItsRow() = staysInItsRow(false)

    @Test fun loadedThumbStaysInItsRow() = staysInItsRow(true)

    private fun staysInItsRow(loaded: Boolean) {
        var route by mutableStateOf<String?>(null)
        val list = LazyListState()
        val idle = Demo.state.copy(active = null)
        rule.setContent {
            CompositionLocalProvider(LocalMotion provides remember { Motion(if (loaded) LoadedEffects else emptySet()) }) {
                GzTheme(Palettes.light) {
                    BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
                        if (r == null) TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, { route = it }, {}, {}, today = Demo.today, list = list) }
                        else ExerciseScreen(idle, r, { route = null }, {}, today = Demo.today)
                    }
                }
            }
        }
        val row = rule.onAllNodes(hasText(NAME) and hasClickAction())
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText(NAME) and hasClickAction())
        rule.runOnIdle { runBlocking { list.scrollBy(250f) } }
        rule.waitForIdle()
        row.onFirst().performClick()
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.mainClock.advanceTimeBy(1500)
        rule.onNode(hasContentDescription("Back") and hasClickAction()).performClick()
        // Up the list a whole number of pixels a frame, from the fourth frame to past 800 ms, as a finger would keep it going.
        val shots = mutableListOf<Pair<Int, Pair<Rect, Bitmap>>>()
        for (k in 0 until 56) {
            if (k >= 4) rule.runOnIdle { list.dispatchRawDelta(-STEP) }
            rule.mainClock.advanceTimeBy(16)
            val ms = (k + 1) * 16
            if (ms >= 450) shots += ms to (thumb(row.onFirst().fetchSemanticsNode().boundsInRoot) to shot("$ms"))
        }
        rule.mainClock.advanceTimeBy(2000)
        val rest = thumb(row.onFirst().fetchSemanticsNode().boundsInRoot)
        val still = shot("rest")
        for ((ms, s) in shots) {
            val (at, b) = s
            val most = diff(b, at, still, rest)
            assertTrue("${if (loaded) "Loaded" else "Performance"}, $ms ms after Back: the thumbnail is off its row by $most of 255", most <= 16)
        }
    }

    /** The thumbnail's square in a library row at [row]. */
    private fun thumb(row: Rect): Rect {
        val d = rule.density.density
        val size = THUMB.value * d
        val left = row.left + 16 * d
        val top = row.top + (row.height - size) / 2
        return Rect(left, top, left + size, top + size)
    }

    private fun shot(name: String): Bitmap {
        val f = File(dir.root, "$name.png")
        rule.onRoot().captureRoboImage(f.path, RoborazziOptions(taskType = RoborazziTaskType.Record))
        return BitmapFactory.decodeFile(f.path)
    }

    /**
     * The most any channel differs, 0 to 255, between [a] around [ra] and [b] around [rb], two thumbnails' squares: just inside
     * the well's four edges, and just outside them in the row.
     */
    private fun diff(a: Bitmap, ra: Rect, b: Bitmap, rb: Rect): Int {
        var most = 0
        val d = rule.density.density
        for ((dx, dy) in EDGES) {
            val p = a.getPixel((ra.left + dx * d).roundToInt(), (ra.top + dy * d).roundToInt())
            val q = b.getPixel((rb.left + dx * d).roundToInt(), (rb.top + dy * d).roundToInt())
            most = max(most, max(abs(android.graphics.Color.red(p) - android.graphics.Color.red(q)), max(abs(android.graphics.Color.green(p) - android.graphics.Color.green(q)), abs(android.graphics.Color.blue(p) - android.graphics.Color.blue(q)))))
        }
        return most
    }

    private companion object {
        const val NAME = "Bench press"
        const val STEP = 12f
        /** Points on a 56 dp thumbnail, in dp from its corner: inside each edge clear of the rounded corners, then outside each. */
        val EDGES = listOf(3f to 20f, 3f to 36f, 53f to 20f, 53f to 36f, 20f to 3f, 36f to 3f, 20f to 53f, 36f to 53f, -4f to 28f, 60f to 28f, 28f to -4f, 28f to 60f)
    }
}
