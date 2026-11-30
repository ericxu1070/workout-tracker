package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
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

/**
 * The library's small "Exercises" bar as the list comes back scrolled down from an exercise's page: whole from the list's
 * first frame back, never fading in with the rows showing through it.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class InlineBarReturnTest {
    @get:Rule val rule = createComposeRule()
    @get:Rule val dir = TemporaryFolder()

    /** The bar as drawn now: the top 44 dp (the test window has no status bar). */
    private fun top(name: String): Bitmap {
        val f = File(dir.root, "$name.png")
        rule.onRoot().captureRoboImage(f.path, RoborazziOptions(taskType = RoborazziTaskType.Record))
        return BitmapFactory.decodeFile(f.path).let { Bitmap.createBitmap(it, 0, 0, it.width, it.height * 44 / 891) }
    }

    /** The most any pixel's channel differs between [a] and [b], 0 to 255. */
    private fun most(a: Bitmap, b: Bitmap): Int {
        var m = 0
        for (y in 0 until a.height) for (x in 0 until a.width) {
            val p = a.getPixel(x, y)
            val q = b.getPixel(x, y)
            m = max(m, max(abs(Color.red(p) - Color.red(q)), max(abs(Color.green(p) - Color.green(q)), abs(Color.blue(p) - Color.blue(q)))))
        }
        return m
    }

    @Test fun barIsWholeAsTheListComesBack() {
        var route by mutableStateOf<String?>(null)
        val list = LazyListState()
        val idle = Demo.state.copy(active = null)
        rule.setContent {
            GzTheme(Palettes.light) {
                BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
                    if (r == null) ExercisesScreen(idle, { route = it }, {}, {}, today = Demo.today, list = list)
                    else ExerciseScreen(idle, r, { route = null }, {}, today = Demo.today)
                }
            }
        }
        // Bench press mid-screen, the large title long gone above.
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Bench press") and hasClickAction())
        rule.runOnIdle { runBlocking { list.scrollBy(250f) } }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        val settled = top("settled")
        rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst().performClick()
        rule.mainClock.advanceTimeBy(1500)
        rule.onNodeWithContentDescription("Back").performClick()
        // The page covers the bar for its first two frames; from the third (60 ms) the bar shows, dimmed only by the page's
        // scrim (34 of 255 there, less after). A bar fading in differed by 196 there, and still by 70 at 120 ms.
        rule.mainClock.advanceTimeBy(40)
        for (k in 3..12) {
            rule.mainClock.advanceTimeBy(20)
            val m = most(top("%02d".format(k)), settled)
            assertTrue("the bar differs from its settled look by $m of 255 at ${k * 20} ms back", m < 60)
        }
    }
}
