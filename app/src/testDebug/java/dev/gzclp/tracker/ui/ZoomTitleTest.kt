package dev.gzclp.tracker.ui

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
import kotlin.math.roundToInt

/**
 * An exercise's page shrinking back into its row: as the row shows through, its own name is the only one on it, with no
 * second, larger "Bench press" from the page fading over the row's empty middle.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ZoomTitleTest {
    @get:Rule val rule = createComposeRule()
    @get:Rule val dir = TemporaryFolder()

    @Test fun theRowsNameIsTheOnlyOneAsThePageClosesOntoIt() {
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
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Bench press") and hasClickAction())
        rule.runOnIdle { runBlocking { list.scrollBy(250f) } }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        val row = rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst().fetchSemanticsNode().boundsInRoot
        rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst().performClick()
        rule.mainClock.advanceTimeBy(1500)
        rule.onNodeWithContentDescription("Back").performClick()
        // The row's middle, between the end of its "Top set ..." line (60% across) and its weight (76%): only its plain
        // background is there. 160 and 200 ms in, the page is a little past the row's size and fading; its title, beside its
        // figure, drew right here (172 of 255 from the background at 160 ms).
        rule.mainClock.advanceTimeBy(140)
        for (ms in listOf(160, 200)) {
            rule.mainClock.advanceTimeBy(if (ms == 160) 20 else 40)
            val f = File(dir.root, "$ms.png")
            rule.onRoot().captureRoboImage(f.path, RoborazziOptions(taskType = RoborazziTaskType.Record))
            val b = BitmapFactory.decodeFile(f.path)
            val x0 = (b.width * 0.62f).roundToInt()
            val x1 = (b.width * 0.74f).roundToInt()
            val bg = b.getPixel(x0, (row.top + 4).roundToInt())
            var most = 0
            for (y in row.top.roundToInt() + 4 until row.bottom.roundToInt() - 4) for (x in x0 until x1) {
                val c = b.getPixel(x, y)
                most = max(most, max(abs(Color.red(c) - Color.red(bg)), max(abs(Color.green(c) - Color.green(bg)), abs(Color.blue(c) - Color.blue(bg)))))
            }
            assertTrue("something drew over the row's middle at $ms ms, by $most of 255", most < 40)
        }
    }
}
