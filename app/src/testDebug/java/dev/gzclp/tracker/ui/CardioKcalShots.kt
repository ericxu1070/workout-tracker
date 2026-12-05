package dev.gzclp.tracker.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.DistanceUnit
import dev.gzclp.tracker.engine.Norms
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.BodyWeight
import dev.gzclp.tracker.log.Cardio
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
 * Issue #148's cardio kcal on screen, for the PR: the Cardio tab's week and sessions and History's list, at 80 kg, then
 * with no weigh-in (`./gradlew recordRoborazziDebug --tests '*CardioKcalShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class CardioKcalShots {
    @get:Rule val rule = createComposeRule()
    private val t0 = OffsetDateTime.parse("2026-11-23T07:00:00-08:00")

    private val state = AppState(
        cardio = listOf(
            Cardio("c1", "running", "Running", t0, 1800, Math.round(3 * DistanceUnit.MI.meters).toInt()),
            Cardio("c2", "yoga", "Yoga", t0.plusDays(1), 3600),
            Cardio("c3", "cycling", "Cycling", t0.plusDays(2), 3600, Math.round(15 * DistanceUnit.MI.meters).toInt()),
            Cardio("c4", "parkour", "Parkour", t0.plusDays(3), 1200),
        ).associateBy { it.id },
        bodyWeights = mapOf("bw" to BodyWeight("bw", t0.minusDays(3), 80 / Norms.KG_PER_LB)),
    )

    @Test fun theCardioTabAndHistoryShowTheEstimate() {
        var shown by mutableStateOf(state)
        var history by mutableStateOf(false)
        val today = t0.plusDays(3).toLocalDate()
        rule.setContent {
            GzTheme(Palettes.dark) {
                if (history) HistoryScreen(shown, HistoryView.All, {}, {}, {}, today) {} else CardioScreen(shown, today, 150, {}, {}, {}, {})
            }
        }
        rule.onNodeWithText("about 1,360 kcal").assertExists()
        rule.onNodeWithText("about 180 kcal").assertExists()
        history = true
        rule.waitForIdle()
        rule.onNodeWithText("about 370 kcal", substring = true).assertExists()
        rule.onAllNodesWithText("kcal", substring = true).assertCountEquals(3)
        shown = state.copy(bodyWeights = emptyMap())
        rule.waitForIdle()
        rule.onAllNodesWithText("kcal needs a weigh-in", substring = true).assertCountEquals(3)
    }

    @Test fun shots() {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        val today = t0.plusDays(3).toLocalDate()
        var shown by mutableStateOf(state)
        var page by mutableStateOf(0)
        rule.setContent {
            GzTheme(Palettes.dark) {
                if (page == 0) TabFrame(Tab.Workout, {}) { CardioScreen(shown, today, 150, {}, {}, {}, {}) }
                else TabFrame(Tab.History, {}) { HistoryScreen(shown, HistoryView.All, {}, {}, {}, today) {} }
            }
        }
        for ((name, s) in listOf("" to state, "-no-weigh-in" to state.copy(bodyWeights = emptyMap()))) {
            shown = s
            for (p in 0..1) {
                page = p
                rule.waitForIdle()
                rule.onRoot().captureRoboImage(File(out, "${if (p == 0) "cardio" else "history"}$name.png").path)
            }
        }
    }
}
