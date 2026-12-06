package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.RoborazziTaskType
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.Descriptions
import org.junit.Assert.assertEquals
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
 * Another step of an exercise's ladder, tapped under "Learn in this order", cuts to its page, in both motion modes: on the
 * first frame it shows, the tapped row is where it was on the page before, at the same scroll, and the new name, figure and
 * How to do it are where they rest and drawn in full. The screen is short, so the page is scrolled to reach the ladder.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h700dp-420dpi")
class LadderCutTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    @get:Rule val dir = TemporaryFolder()

    @Test fun performanceCutsToTheNextStep() = cuts(emptySet())

    @Test fun loadedCutsToTheNextStep() = cuts(LoadedEffects)

    private fun cuts(fx: Set<Effect>) {
        var route by mutableStateOf<String?>(FROM)
        val idle = Demo.state.copy(active = null)
        rule.setContent {
            CompositionLocalProvider(LocalMotion provides remember { Motion(fx) }) {
                GzTheme(Palettes.light) {
                    BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
                        if (r != null) ExerciseScreen(idle, r, { route = null }, {}, today = Demo.today, onOpen = { route = it })
                    }
                }
            }
        }
        val name = idle.name(TO)
        val title = node(rule.onNode(isHeading() and hasText(idle.name(FROM)))).top
        val row = rule.onNode(hasText(name) and hasClickAction())
        row.performScrollTo()
        rule.waitForIdle()
        val tapped = rowTop(name)
        rowLeft = rule.onAllNodes(hasText(name), useUnmergedTree = true).fetchSemanticsNodes().single().boundsInRoot.left
        assertTrue("the page did not scroll to reach the ladder", node(rule.onNode(isHeading() and hasText(idle.name(FROM)))).top < title - 100f)
        rule.mainClock.autoAdvance = false
        row.performClick()
        var frames = 0
        while (rule.onAllNodes(isHeading() and hasText(name)).fetchSemanticsNodes().isEmpty()) {
            rule.mainClock.advanceTimeByFrame()
            assertTrue("$name's page never showed", ++frames < 5)
        }
        assertEquals("the tapped row moved", tapped, rowTop(name), 0.5f)
        val first = parts(name)
        val firstShot = shot("first")
        rule.mainClock.advanceTimeBy(2000)
        val rest = parts(name)
        val restShot = shot("rest")
        for ((what, at) in first) {
            val want = rest.getValue(what)
            assertEquals("$what moved after its first frame", want.top, at.top, 1f)
            assertEquals("$what moved after its first frame", want.left, at.left, 1f)
            assertEquals("$what moved after its first frame", want.width, at.width, 1f)
        }
        for (what in listOf("name", "how to do it")) {
            val most = diff(firstShot, restShot, rest.getValue(what))
            assertTrue("$what was not drawn in full on its first frame: off by $most of 255", most <= 8)
        }
        assertEquals("the tapped row moved as the page settled", tapped, rowTop(name), 0.5f)
        rule.onNode(hasText(Descriptions.of(TO)!!)).assertIsDisplayed()
        rule.onAllNodes(isHeading() and hasText(idle.name(FROM))).fetchSemanticsNodes().let { assertTrue("${idle.name(FROM)} is still up", it.isEmpty()) }
    }

    /**
     * Where the ladder's row for [name] starts on screen: its name, apart from the page's title and the bar's, which start
     * elsewhere ([rowLeft]). On the frame the new page first shows, the page it replaces is still composed under it, with that row in the same place.
     */
    private fun rowTop(name: String) = rule.onAllNodes(hasText(name) and !isHeading(), useUnmergedTree = true).fetchSemanticsNodes()
        .map { it.boundsInRoot }.filter { rowLeft.isNaN() || abs(it.left - rowLeft) < 0.5f }.map { it.top }.also { assertTrue("$it are not one place", it.isNotEmpty() && it.max() - it.min() < 0.5f) }.first()

    /** Where the tapped row's name starts across the screen, once known. */
    private var rowLeft = Float.NaN

    private fun node(n: SemanticsNodeInteraction) = n.fetchSemanticsNode().boundsInRoot

    private fun parts(name: String): Map<String, Rect> = mapOf(
        "name" to node(rule.onNode(isHeading() and hasText(name))),
        "figure" to node(rule.onNode(hasContentDescription("Show $name in 3D"))),
        "how to do it" to node(rule.onAllNodesWithText(Descriptions.of(TO)!!)[0]),
    )

    private fun shot(name: String): Bitmap {
        val f = File(dir.root, "$name.png")
        rule.onRoot().captureRoboImage(f.path, RoborazziOptions(taskType = RoborazziTaskType.Record))
        return BitmapFactory.decodeFile(f.path)
    }

    /** The most any channel of any pixel inside [r] differs between [a] and [b], 0 to 255. */
    private fun diff(a: Bitmap, b: Bitmap, r: Rect): Int {
        var most = 0
        for (y in r.top.roundToInt().coerceAtLeast(0) until r.bottom.roundToInt().coerceAtMost(a.height)) for (x in r.left.roundToInt().coerceAtLeast(0) until r.right.roundToInt().coerceAtMost(a.width)) {
            val p = a.getPixel(x, y)
            val q = b.getPixel(x, y)
            most = max(most, max(abs(android.graphics.Color.red(p) - android.graphics.Color.red(q)), max(abs(android.graphics.Color.green(p) - android.graphics.Color.green(q)), abs(android.graphics.Color.blue(p) - android.graphics.Color.blue(q)))))
        }
        return most
    }

    private companion object {
        const val FROM = "push_up"
        const val TO = "archer_push_up"
    }
}
