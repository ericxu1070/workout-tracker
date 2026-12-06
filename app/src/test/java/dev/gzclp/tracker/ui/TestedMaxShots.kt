package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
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
 * A lift's tested 1RM beside its estimate, recording a max, and the standing naming which one it ranks, in the Performance
 * look and Liquid Glass, light and dark: `./gradlew recordRoborazziDebug --tests '*TestedMaxShots' -PgzclpShots=build/review/max`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class TestedMaxShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots").apply { mkdirs() }
    private val looks = listOf(Palettes.light, Palettes.dark, Palettes.light.glassed, Palettes.dark.glassed)
    private val now = Demo.now
    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }
    private val idle = Demo.state.copy(active = null)
    private val maxed by lazy { idle.then { Commands.quickLog(it, "Squat", 1, 1, 300, now) } }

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

    @Test fun maxes() {
        show { ExerciseScreen(idle, "squat", {}, {}, today = Demo.today) }
        each("max-page") { rule.onNodeWithText("Record a max").performScrollTo() }
    }

    @Test fun recordAMax() {
        var state by mutableStateOf(idle)
        show { ExerciseScreen(state, "squat", {}, {}, today = Demo.today, now = { now }, onQuickLog = { n, s, r, w, _ -> state = state.then { Commands.quickLog(it, n, s, r, w, now) } }) }
        rule.onNodeWithText("Record a max").performScrollTo().performClick()
        rule.onAllNodes(hasSetTextAction()).onLast().performTextReplacement("300")
        each("max-sheet")
        rule.onNodeWithText("Log 1 × 1").performClick()
        rule.waitForIdle()
        each("max-recorded") { rule.onNodeWithText("Record a max").performScrollTo() }
    }

    @Test fun standing() {
        show { ExerciseScreen(maxed, "squat", {}, {}, birthYear = 1992, today = Demo.today, initialView = 2) }
        each("max-standing") { rule.onNodeWithText("Tested 1RM", substring = true).performScrollTo() }
    }

    @Test fun strength() {
        show { StrengthScreen(maxed, false, 1992, Demo.today, {}, {}, {}, {}) }
        each("max-strength") { rule.onNodeWithText("Lifts").performScrollTo() }
    }
}
