package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assume.assumeNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * The exercise pages of design audit 4 in Performance and Liquid Glass: the whole page, its empty Per body weight and Percentile
 * views, the 3D viewer, the tab's lift rows, the filter sheet, and the tab bar at 320 dp at 100% and 200% text
 * (`./gradlew recordRoborazziDebug --tests '*ExerciseAuditShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ExerciseAuditShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val idle = Demo.state.copy(active = null)
    private val looks = listOf("performance" to Palettes.darkBlue, "glass" to Palettes.darkBlue.glassed)
    private fun out(): File = File(System.getProperty("gzclp.shots").also { assumeNotNull(it) }, "exercises")

    @Test @Config(qualifiers = "w411dp-h2400dp-420dpi")
    fun wholePage() {
        for ((look, p) in looks) captureRoboImage(File(out(), "page-$look.png").path) { GzTheme(p) { ExerciseScreen(idle, "bench", {}, {}, today = Demo.today) } }
    }

    private fun empty(look: String, p: Palette, name: String, view: Int) {
        rule.mainClock.autoAdvance = false
        rule.setContent { GzTheme(p) { ExerciseScreen(idle.copy(bodyWeights = emptyMap()), "bench", {}, {}, today = Demo.today, initialView = view) } }
        rule.mainClock.advanceTimeBy(1000)
        rule.onRoot().captureRoboImage(File(out(), "empty-$name-$look.png").path)
    }

    @Test fun emptyRelativePerformance() = empty("performance", Palettes.darkBlue, "relative", 1)
    @Test fun emptyRelativeGlass() = empty("glass", Palettes.darkBlue.glassed, "relative", 1)
    @Test fun emptyPercentilePerformance() = empty("performance", Palettes.darkBlue, "percentile", 2)
    @Test fun emptyPercentileGlass() = empty("glass", Palettes.darkBlue.glassed, "percentile", 2)

    private fun viewer(look: String, p: Palette) {
        rule.mainClock.autoAdvance = false
        rule.setContent { GzTheme(p) { ExerciseScreen(idle, "bench", {}, {}, today = Demo.today) } }
        rule.mainClock.advanceTimeBy(500)
        rule.onNodeWithContentDescription("Show Bench press in 3D").performClick()
        rule.mainClock.advanceTimeBy(1000)
        rule.onRoot().captureRoboImage(File(out(), "viewer-$look.png").path)
    }

    @Test fun viewerPerformance() = viewer("performance", Palettes.darkBlue)
    @Test fun viewerGlass() = viewer("glass", Palettes.darkBlue.glassed)

    private fun tab(look: String, p: Palette, filter: Boolean) {
        val list = androidx.compose.foundation.lazy.LazyListState()
        rule.setContent { GzTheme(p) { TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today, list = list) } } }
        if (filter) rule.onNodeWithContentDescription("Muscle: All muscles").performClick()
        else rule.runOnIdle { kotlinx.coroutines.runBlocking { list.scrollToItem(3) } }
        rule.mainClock.advanceTimeBy(1000)
        rule.onRoot().captureRoboImage(File(out(), "${if (filter) "filter" else "lifts"}-$look.png").path)
    }

    @Test fun liftsPerformance() = tab("performance", Palettes.darkBlue, false)
    @Test fun liftsGlass() = tab("glass", Palettes.darkBlue.glassed, false)
    @Test fun filterPerformance() = tab("performance", Palettes.darkBlue, true)
    @Test fun filterGlass() = tab("glass", Palettes.darkBlue.glassed, true)

    @Test @Config(qualifiers = "w320dp-h160dp-320dpi")
    fun tabBarAt320() {
        for (scale in listOf(1f, 2f)) {
            RuntimeEnvironment.setFontScale(scale)
            for ((look, p) in looks) captureRoboImage(File(out(), "tabbar-320-${(scale * 100).toInt()}-$look.png").path) {
                GzTheme(p) { Box(Modifier.fillMaxSize().background(p.bg)) { TabBar(Tab.Exercises, Modifier.align(Alignment.BottomCenter)) {} } }
            }
        }
    }
}
