package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * The exercise library and an exercise's page, in the Performance look and Liquid Glass, light and dark, for review:
 * `./gradlew recordRoborazziDebug --tests '*LibraryShots' -PgzclpShots=build/review/library`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class LibraryShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots").apply { mkdirs() }
    private val looks = listOf(Palettes.light, Palettes.dark, Palettes.light.glassed, Palettes.dark.glassed)
    private val now = Demo.now
    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }
    private val idle = Demo.state.copy(active = null)
    private val split by lazy { idle.then { Commands.copySplit(it, "ppl", "My push pull legs") } }

    private var look by mutableStateOf(Palettes.light)

    private fun show(content: @Composable () -> Unit) {
        rule.setContent { GzTheme(look) { Box(Modifier.fillMaxSize()) { content() } } }
    }

    private fun each(name: String, before: () -> Unit = {}) {
        for (p in looks) {
            look = p
            before()
            rule.waitForIdle()
            rule.onRoot().captureRoboImage(File(out, "${p.id}-$name.png").path)
        }
    }

    @Test fun list() {
        var query by mutableStateOf("")
        val list = LazyListState()
        show { TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today, list = list, query = query, onQuery = { query = it }) } }
        each("library-top")
        query = ""
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("More exercises"))
        each("library-more")
        query = "pull up"
        each("library-search")
        query = "zercher"
        each("library-search-none")
    }

    /** A row opening, frame by frame on a paused clock: its figure leaves the row and lands in the page's corner. */
    @Test fun opening() {
        var route by mutableStateOf<String?>(null)
        show {
            BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
                if (r == null) TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, { route = it }, {}, {}, today = Demo.today, query = "row") }
                else ExerciseScreen(idle, r, { route = null }, {}, today = Demo.today)
            }
        }
        for (p in looks) {
            look = p
            route = null
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            rule.mainClock.autoAdvance = false
            route = "dumbbell_row"
            for (ms in 0..300 step 60) {
                rule.mainClock.advanceTimeBy(if (ms == 0) 16 else 60)
                rule.onRoot().captureRoboImage(File(out, "${p.id}-opening-${"%03d".format(ms)}.png").path)
            }
        }
        rule.mainClock.autoAdvance = true
    }

    @Test fun pages() {
        show { ExerciseScreen(idle, "bench", {}, {}, today = Demo.today) }
        each("page-logged")
        rule.onNodeWithText("Quick log").performScrollTo()
        each("page-logged-lower")
    }

    @Test fun unloggedPage() {
        show { ExerciseScreen(idle, "leg_press", {}, {}, today = Demo.today) }
        each("page-new")
    }

    @Test fun sheets() {
        var state by mutableStateOf(split)
        show { ExerciseScreen(state, "leg_press", {}, {}, today = Demo.today, now = { now }, onAddToSplit = { s, d, n -> state = state.then { Commands.addSplitExercise(it, s, d, n) } }) }
        rule.onNodeWithText("Add to split").performScrollTo().performClick()
        each("sheet-split")
        rule.onNodeWithText("Push A").performClick()
        rule.onNodeWithText("Added to Push A", substring = true).performScrollTo()
        each("split-added")
    }

    @Test fun quickLog() {
        var state by mutableStateOf(idle)
        show { ExerciseScreen(state, "leg_press", {}, {}, today = Demo.today, now = { now }, onQuickLog = { n, s, r, w, _ -> state = state.then { Commands.quickLog(it, n, s, r, w, now) } }) }
        rule.onNodeWithText("Quick log").performScrollTo().performClick()
        rule.onAllNodes(hasSetTextAction()).onLast().performTextReplacement("200")
        each("sheet-quick-log")
        rule.onNodeWithText("Log 3 × 10").performClick()
        rule.waitForIdle()
        each("quick-logged")
    }
}
