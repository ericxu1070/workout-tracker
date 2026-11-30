package dev.gzclp.tracker.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import com.github.takahirom.roborazzi.captureRoboImage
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
 * Every 16 ms frame of a tap on each pill selector, from demo data: the tab bar, the Workout switch and History's segmented control, in
 * Liquid Glass (Loaded) and Performance, light and dark, for the PR's GIFs (`./gradlew recordRoborazziDebug --tests '*TapSlideShots' -PgzclpShots=dir`).
 * The finger stays down for 96 ms, as a real tap does, so whatever a press draws is in the frames. The pill only slides.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class TapSlideShots {
    @get:Rule val rule = createComposeRule()

    private fun frames(p: Palette, name: String, label: String, content: @Composable () -> Unit) {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        // Full-screen frames: rendered only by recordRoborazziDebug, not on every test run.
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        rule.setContent {
            CompositionLocalProvider(LocalMotion provides remember { Motion(if (p.glass) LoadedEffects else emptySet()) }) { GzTheme(p) { content() } }
        }
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(1000)
        val b = rule.onNodeWithText(label).fetchSemanticsNode().boundsInRoot
        rule.mainClock.autoAdvance = false
        fun shot(k: Int) = rule.onRoot().captureRoboImage(File(out, "${p.id}-tap-$name-%02d.png".format(k)).path)
        shot(0)
        rule.onRoot().performTouchInput { down(b.center) }
        for (k in 1..36) {
            rule.mainClock.advanceTimeByFrame()
            if (k == 6) rule.onRoot().performTouchInput { up() }
            shot(k)
        }
    }

    private fun tabs(p: Palette) = frames(p, "tabs", "History") {
        var tab by remember { mutableStateOf(Tab.Workout) }
        TabFrame(tab, { tab = it }) { HomeScreen(Demo.state, {}, {}) }
    }

    // A tap on the tab already chosen: the finger lands on the pill itself.
    private fun current(p: Palette) = frames(p, "current", "Workout") {
        var tab by remember { mutableStateOf(Tab.Workout) }
        TabFrame(tab, { tab = it }) { HomeScreen(Demo.state, {}, {}) }
    }

    private fun switch(p: Palette) = frames(p, "switch", "Stretching") {
        var mode by remember { mutableStateOf(0) }
        TabFrame(Tab.Workout, {}) { WorkoutPages(mode, { mode = it }, {}) { if (it == 0) HomeScreen(Demo.state, {}, {}) } }
    }

    private fun segmented(p: Palette) = frames(p, "segmented", "All") {
        var view by remember { mutableStateOf(HistoryView.Week) }
        TabFrame(Tab.History, {}) { HistoryScreen(Demo.state, view, { view = it }, {}, {}, Demo.today) {} }
    }

    @Test fun tabsGlass() = tabs(Palettes.glass)
    @Test fun tabsLightGlass() = tabs(Palettes.light.glassed)
    @Test fun tabsDark() = tabs(Palettes.dark)
    @Test fun tabsLight() = tabs(Palettes.light)
    @Test fun currentGlass() = current(Palettes.glass)
    @Test fun currentLightGlass() = current(Palettes.light.glassed)
    @Test fun currentDark() = current(Palettes.dark)
    @Test fun switchGlass() = switch(Palettes.glass)
    @Test fun switchLightGlass() = switch(Palettes.light.glassed)
    @Test fun switchDark() = switch(Palettes.dark)
    @Test fun segmentedGlass() = segmented(Palettes.glass)
    @Test fun segmentedLightGlass() = segmented(Palettes.light.glassed)
    @Test fun segmentedDark() = segmented(Palettes.dark)
    @Test fun segmentedLight() = segmented(Palettes.light)
}
