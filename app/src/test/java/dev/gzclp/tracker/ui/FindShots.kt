package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * The Exercises tab's search and filters, in Tokyo Night with Performance motion and in Liquid Glass with Loaded:
 * `./gradlew recordRoborazziDebug --tests '*FindShots' -PgzclpShots=dir`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class FindShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots").apply { mkdirs() }
    private val idle = Demo.state.copy(active = null)
    private var look by mutableStateOf(Palettes.darkBlue)

    private fun each(name: String, before: () -> Unit = {}) {
        for (p in listOf(Palettes.darkBlue, Palettes.glass)) {
            look = p
            before()
            rule.waitForIdle()
            rule.onRoot().captureRoboImage(File(out, "${p.id}-$name.png").path)
        }
    }

    @Test fun tab() {
        var query by mutableStateOf("")
        var filter by mutableStateOf(LibraryFilter())
        val list = LazyListState()
        rule.setContent {
            val motion = androidx.compose.runtime.remember(look) { Motion(if (look.glass) LoadedEffects else emptySet()) }
            CompositionLocalProvider(LocalMotion provides motion) { GzTheme(look) { Box(Modifier.fillMaxSize()) {
                TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today, list = list, query = query, onQuery = { query = it }, filter = filter, onFilter = { filter = it }) }
            } } }
        }
        each("find-top")
        each("find-scrolled") { rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("More exercises")) }
        rule.runOnIdle { list.requestScrollToItem(0) }
        each("find-sheet") { rule.onNodeWithContentDescription("Equipment: All equipment").performClick() }
        rule.onNodeWithText("Cable").performClick()
        each("find-cable")
        filter = LibraryFilter(equipment = dev.gzclp.tracker.engine.Equipment.Machine)
        each("find-machine")
        filter = LibraryFilter(dev.gzclp.tracker.log.Muscle.CALVES, dev.gzclp.tracker.engine.Equipment.Cable)
        each("find-none")
    }

    @Test fun ladder() {
        var filter by mutableStateOf(LibraryFilter(equipment = dev.gzclp.tracker.engine.Equipment.Bodyweight))
        var page by mutableStateOf(false)
        var id by mutableStateOf("knee_push_up")
        rule.setContent {
            val motion = androidx.compose.runtime.remember(look) { Motion(if (look.glass) LoadedEffects else emptySet()) }
            CompositionLocalProvider(LocalMotion provides motion) { GzTheme(look) { Box(Modifier.fillMaxSize()) {
                if (page) ExerciseScreen(idle, id, {}, {}, today = Demo.today)
                else TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today, list = LazyListState(), query = "", onQuery = {}, filter = filter, onFilter = { filter = it }) }
            } } }
        }
        each("find-bodyweight")
        each("find-bodyweight-scrolled") { rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Toes to bar")) }
        page = true
        each("ladder") { rule.onNodeWithText("Learn in this order").performScrollTo() }
        id = "weighted_dip"
        each("ladder-variant") { rule.onNodeWithText("Learn in this order").performScrollTo() }
    }
}
