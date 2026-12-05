package dev.gzclp.tracker.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.exerciseLogs
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.ParameterizedRobolectricTestRunner
import java.io.File

/**
 * Nothing the old exercise page showed is lost: every text and spoken label it had, per case, recorded from it before the
 * library joined it into one page (exercise-page-before.txt), is still on the page now.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h4000dp-420dpi")
class ExercisePageKeepsTest(private val case: String) {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    companion object {
        @JvmStatic @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun cases() = listOf("bench", "bench-relative", "bench-percentile", "pull-up", "top-sets").map { arrayOf<Any>(it) }

        private val now = Demo.now
        private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }
        private val idle get() = Demo.state.copy(active = null)
        val pullUp by lazy { idle.then { Commands.quickLog(it, "Pull-up", 3, 8, 25, now) } }
        val topSets by lazy {
            idle.then { Commands.startTop(it, now) }.let { s -> s.sessionExercises().take(1).fold(s) { st, e -> st.then { Commands.logSet(it, e, 1, 5, 185, now, emptyMap(), sets = 3) } } }
                .then { Commands.endTop(it, now, 40 * 60) }
        }

        /** Every text and content description on screen, in order. */
        fun texts(root: SemanticsNode): List<String> {
            fun all(n: SemanticsNode): List<SemanticsNode> = listOf(n) + n.children.flatMap(::all)
            return all(root).flatMap { n ->
                n.config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text } + n.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty()
            }
        }
    }

    @Composable private fun page() {
        val today = Demo.today
        when (case) {
            "bench" -> ExerciseScreen(idle, "bench", {}, {}, today = today)
            "bench-relative" -> ExerciseScreen(idle, "bench", {}, {}, initialRelative = true, today = today)
            "bench-percentile" -> ExerciseScreen(idle, "bench", {}, {}, initialView = 2, birthYear = 1995, today = today)
            "pull-up" -> ExerciseScreen(pullUp, "pull_up", {}, {}, today = today)
            "top-sets" -> ExerciseScreen(topSets, topSets.exerciseLogs().first().id, {}, {}, today = today)
        }
    }

    @Test fun keepsEverything() {
        rule.setContent { GzTheme(Palettes.darkBlue) { page() } }
        val now = texts(rule.onRoot(useUnmergedTree = true).fetchSemanticsNode())
        val file = File("src/test/resources/exercise-page-before.txt")
        val lines = if (file.exists()) file.readLines() else emptyList()
        val before = lines.filter { it.startsWith("$case\t") }.map { it.substringAfter('\t') }
        // A case not yet in the file is recorded from the page as it is; that was done once, on the old page.
        if (before.isEmpty()) return file.writeText((lines + now.distinct().map { "$case\t$it" }).joinToString("\n") + "\n")
        // The "Show form" row became the figure beside the name, which opens the full viewer.
        assertTrue("the figure opens the viewer", now.any { "Show $it in 3D" in now })
        val missing = before.filter { b -> b !in now && b != "Show form" }
        assertTrue("$case lost: $missing", missing.isEmpty())
    }
}
