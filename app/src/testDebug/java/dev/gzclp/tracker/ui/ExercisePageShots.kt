package dev.gzclp.tracker.ui

import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import com.github.takahirom.roborazzi.captureRoboImage
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeNotNull
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * An exercise's page from demo data, for the PR: its top in each look, the whole page in order, and the figure turning on the
 * page for 10 s and then shrinking back into its row (`./gradlew recordRoborazziDebug --tests '*ExercisePageShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ExercisePageShots {
    @get:Rule val rule = createComposeRule()
    private val idle = Demo.state.copy(active = null)

    private fun shots(p: Palette, look: String, turn: Boolean) {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        var route by mutableStateOf<String?>(null)
        val list = LazyListState()
        rule.setContent {
            val motion = remember { Motion(if (p.glass) LoadedEffects else emptySet()) }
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
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Bench press") and hasClickAction())
        rule.runOnIdle { runBlocking { list.scrollBy(250f) } }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst().performClick()
        rule.mainClock.advanceTimeBy(1000)
        rule.onRoot().captureRoboImage(File(out, "$look-page.png").path)
        if (!turn) return
        // Ten seconds on the page, a frame every two, then Back after the last.
        for (k in 1..5) {
            rule.mainClock.advanceTimeBy(2000)
            rule.onRoot().captureRoboImage(File(out, "$look-turn-$k.png").path)
        }
        rule.onNodeWithContentDescription("Back").performClick()
        repeat(25) { k ->
            rule.onRoot().captureRoboImage(File(out, "$look-close-%02d.png".format(k)).path)
            rule.mainClock.advanceTimeBy(20)
        }
    }

    /** The whole page, logged (Bench press) and not (Leg press), on a screen tall enough to hold it, to show its order. */
    private fun order(id: String) {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(idle, id, {}, {}, today = Demo.today) } }
        rule.mainClock.autoAdvance = false
        rule.mainClock.advanceTimeBy(1000)
        rule.onRoot().captureRoboImage(File(out, "order-$id.png").path)
    }

    @Test @Config(qualifiers = "w411dp-h2400dp-420dpi") fun orderLogged() = order("bench")
    @Test @Config(qualifiers = "w411dp-h2400dp-420dpi") fun orderNotLogged() = order("leg_press")

    /** Bench press opened from Strength's link, on Percentile: the page starts at his numbers, Back and its name in the small bar. */
    private fun fromStrength(p: Palette, look: String) {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        rule.setContent { GzTheme(p) { ExerciseScreen(idle, "bench", {}, {}, today = Demo.today, initialView = 2) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(File(out, "$look-from-strength.png").path)
    }

    @Test fun fromStrengthLight() = fromStrength(Palettes.light, "light")
    @Test fun fromStrengthGlassDark() = fromStrength(Palettes.dark.glassed, "glass-dark")

    @Test fun light() = shots(Palettes.light, "light", turn = true)
    @Test fun dark() = shots(Palettes.dark, "dark", turn = false)
    @Test fun glassLight() = shots(Palettes.light.glassed, "glass-light", turn = true)
    @Test fun glassDark() = shots(Palettes.dark.glassed, "glass-dark", turn = false)
}
