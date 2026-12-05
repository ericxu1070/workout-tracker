package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.BodyWeight
import dev.gzclp.tracker.log.SessionRecord
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.mondayOf
import org.junit.Assume.assumeNotNull
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.OffsetDateTime

/**
 * Issue #148's numbers on screen, for the PR: the Exercises list's estimated 1RMs and the Week view's lift changes for
 * bodyweight sets and a 100-rep quick log, at 180 lb (`./gradlew recordRoborazziDebug --tests '*SetLoadShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SetLoadShots {
    @get:Rule val rule = createComposeRule()
    private val ppl = Programs.of("ppl")
    private val t0 = OffsetDateTime.parse("2026-11-23T18:00:00-08:00")

    private fun set(ex: String, w: Int, reps: Int, i: Int = 1, stage: String = "3x10") =
        SetLogged("s", ex, "cycle", stage, i, 10, reps, w, w, false,
            addedLb = when { ex.startsWith("assisted_") -> -w.toDouble(); ex.contains("_up") -> w.toDouble(); else -> null },
            bodyweightLb = if (ex.contains("_up")) 180.0 else null)

    private fun session(day: Long, vararg sets: SetLogged) =
        SessionRecord("s$day", ppl, ppl.days[1], t0.plusDays(day), 3000, sets.map { it.copy(sessionId = "s$day") })

    private val state = AppState(
        sessions = listOf(
            session(0, set("pull_up", 0, 10), set("assisted_pull_up", 40, 8), set("squat", 205, 5)),
            session(7, set("pull_up", 0, 12), set("assisted_pull_up", 60, 8), set("squat", 95, 100)),
            session(8, *(1..3).map { set("push_up", 0, 20, it, "3x20") }.toTypedArray()),
        ),
        bodyWeights = mapOf("bw" to BodyWeight("bw", t0.minusDays(10), 180.0)),
    )

    @Test fun shots() {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        val today = t0.plusDays(9).toLocalDate()
        var page by mutableStateOf(0)
        rule.setContent {
            GzTheme(Palettes.dark) {
                if (page == 0) TabFrame(Tab.Exercises, {}) { ExercisesScreen(state, {}, {}, {}, today = today) }
                else Column(Modifier.background(Palettes.dark.bg).verticalScroll(rememberScrollState())) { WeekView(state, emptyList(), mondayOf(today), today, {}, {}) }
            }
        }
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Estimated 1RM"))
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(File(out, "exercises.png").path)
        page = 1
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(File(out, "week.png").path)
    }
}
