package dev.gzclp.tracker.ui

import androidx.activity.BackEventCompat
import androidx.activity.OnBackPressedDispatcher
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assume.assumeNotNull
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlinx.coroutines.runBlocking
import java.io.File

/**
 * Frames 20 ms apart of a library row opening its exercise's page and the Back button returning, then a Back swipe, from demo data:
 * in the Performance look (light, dark) and in Liquid Glass with Loaded motion, for the PR's GIFs
 * (`./gradlew recordRoborazziDebug --tests '*ZoomShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ZoomShots {
    @get:Rule val rule = createComposeRule()
    private val idle = Demo.state.copy(active = null)

    private fun shots(p: Palette, look: String) {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        // A few hundred full-screen frames: rendered only by recordRoborazziDebug, not on every test run.
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        var route by mutableStateOf<String?>(null)
        val list = LazyListState()
        lateinit var back: OnBackPressedDispatcher
        rule.setContent {
            val motion = remember { Motion(if (p.glass) LoadedEffects else emptySet()) }
            back = LocalOnBackPressedDispatcherOwner.current!!.onBackPressedDispatcher
            RippleClock(motion.water)
            CompositionLocalProvider(LocalMotion provides motion) {
                GzTheme(p) {
                    Box(Modifier.fillMaxSize().watchTaps(motion).ripples(motion.water)) {
                        BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
                            if (r == null) TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, { route = it }, {}, {}, today = Demo.today, list = list) }
                            else ExerciseScreen(idle, r, { route = null }, {}, today = Demo.today)
                        }
                    }
                }
            }
        }
        // Bench press, a row in the middle of the screen.
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Bench press") and hasClickAction())
        rule.runOnIdle { runBlocking { list.scrollBy(250f) } }
        rule.waitForIdle()
        fun frames(name: String, n: Int) = repeat(n) { k ->
            rule.onRoot().captureRoboImage(File(out, "$look-$name-%02d.png".format(k)).path)
            rule.mainClock.advanceTimeBy(20)
        }
        fun settle() { rule.mainClock.advanceTimeBy(1500); rule.waitForIdle() }
        rule.mainClock.autoAdvance = false
        rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst().performClick()
        frames("open", 30)
        settle()
        rule.onNodeWithContentDescription("Back").performClick()
        frames("back", 30)
        settle()
        // A Back swipe from the left edge drawn out over half a second, then let go.
        rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst().performClick()
        settle()
        rule.runOnIdle { back.dispatchOnBackStarted(BackEventCompat(0f, 900f, 0f, BackEventCompat.EDGE_LEFT)) }
        for (k in 1..25) {
            rule.runOnIdle { back.dispatchOnBackProgressed(BackEventCompat(k * 12f, 900f, k / 25f * 0.8f, BackEventCompat.EDGE_LEFT)) }
            rule.mainClock.advanceTimeBy(20)
            rule.onRoot().captureRoboImage(File(out, "$look-swipe-%02d.png".format(k - 1)).path)
        }
        rule.runOnIdle { back.onBackPressed() }
        repeat(20) { k ->
            rule.mainClock.advanceTimeBy(20)
            rule.onRoot().captureRoboImage(File(out, "$look-swipe-%02d.png".format(25 + k)).path)
        }
    }

    @Test fun light() = shots(Palettes.light, "light")
    @Test fun dark() = shots(Palettes.dark, "dark")
    @Test fun glassLight() = shots(Palettes.light.glassed, "glass-light")
    @Test fun glassDark() = shots(Palettes.dark.glassed, "glass-dark")
}
