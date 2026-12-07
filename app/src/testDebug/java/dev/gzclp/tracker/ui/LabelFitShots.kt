package dev.gzclp.tracker.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.log.mondayOf
import org.junit.Assume.assumeNotNull
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.YearMonth

/**
 * Issue #201's labels at 320 dp with 200% text and at 411 dp, in Performance and Liquid Glass, for the PR
 * (`./gradlew recordRoborazziDebug --tests '*LabelFitShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class LabelFitShots {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun shots(size: String) {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone(ChallengesDemo.zone))
        val idle = Demo.state.copy(active = null)
        val hold = LabelFit.holds()
        val pages = listOf<Pair<String, @Composable () -> Unit>>(
            "quick-log" to { Sheet(true, {}) { QuickLogSheet(hold, { LabelFit.now }, "side_plank") { _, _, _, _, _ -> } } },
            "hold-chart" to { ExerciseScreen(hold, "side_plank", {}, {}, today = LabelFit.now.toLocalDate()) },
            "bench-chart" to { ExerciseScreen(idle, "bench", {}, {}, today = Demo.today) },
            "body-weight" to { BodyWeightScreen(idle, Demo.today, {}, {}, {}) },
            "three-ends" to {
                val p = LocalPalette.current
                fun line(vararg v: Int) = v.mapIndexed { i, x -> Pt(LabelFit.now.minusDays(7L * (v.size - i)), x.toFloat()) }
                Page { LineChart(listOf(line(180, 195, 205) to p.accent, line(170, 185, 200) to p.fg2, line(190, 200, 210) to p.fg), listOf("Est.", "Top", "Tested"), title = "Estimated 1RM") }
            },
            "workout" to { WorkoutScreen(Demo.state, Demo.now, null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}) },
            "month" to { Page { MonthGrid(idle, Demo.today, YearMonth.from(Demo.today), {}) } },
            "week" to { Page { WeekView(idle, emptyList(), mondayOf(Demo.today), Demo.today, {}, {}) } },
            "challenge-days" to { with(ChallengesDemo) { ChallengeScreen(SocialDemo.account, page(DAYS), DAYS, mine, now, zone, {}, {}, {}, {}) } },
            "exercises" to { TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today) } },
            "exercises-lifts" to { TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today) } },
        )
        fun to(m: SemanticsMatcher) = rule.onAllNodes(m)[0].performScrollTo()
        val then = mapOf<String, () -> Unit>(
            "hold-chart" to { to(hasContentDescription("Longest hold", substring = true)) },
            "bench-chart" to { to(hasContentDescription("Estimated 1RM", substring = true)) },
            "body-weight" to { to(hasContentDescription("Body weight", substring = true)) },
            "workout" to {
                to(hasText("Bench press"))
                rule.onAllNodes(hasScrollAction())[0].performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, 1200f) }
            },
            "challenge-days" to { to(hasText("Your days")); rule.onAllNodes(hasScrollAction())[0].performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, 600f) } },
            "exercises-lifts" to { rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Lifts")) },
        )
        val looks = listOf("perf" to Palettes.dark, "glass" to Palettes.glass)
        var look by mutableStateOf(0)
        var shown by mutableStateOf(0)
        rule.setContent { GzTheme(looks[look].second) { key(look, shown) { pages[shown].second() } } }
        for (l in looks.indices) {
            for (i in pages.indices) {
                rule.runOnIdle { look = l; shown = i }
                rule.waitForIdle()
                then[pages[i].first]?.invoke()
                rule.waitForIdle()
                rule.onRoot().captureRoboImage(File(out, "${looks[l].first}-${pages[i].first}-$size.png").path)
            }
        }
    }

    @Composable private fun Page(content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) =
        Column(Modifier.fillMaxSize().background(LocalPalette.current.bg).verticalScroll(rememberScrollState()).padding(Space.lg), content = content)

    @Test fun wide() = shots("w411")

    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun narrowDoubleText() {
        RuntimeEnvironment.setFontScale(2f)
        shots("w320-x2")
    }
}

/** States for issue #201's label checks. */
internal object LabelFit {
    val now: java.time.OffsetDateTime = java.time.OffsetDateTime.parse("2026-12-06T09:30:00-08:00")

    /** Side planks quick-logged on four days, 30 to 45 s at 25 lb added, the last yesterday. */
    fun holds(): dev.gzclp.tracker.log.AppState {
        var s = dev.gzclp.tracker.log.AppState()
        fun then(at: java.time.OffsetDateTime, events: List<dev.gzclp.tracker.log.Event>) { s = events.fold(s) { a, e -> a.apply(dev.gzclp.tracker.log.Entry(a.lastSeq + 1, at, e)) } }
        then(now.minusDays(30), dev.gzclp.tracker.log.Commands.setup(dev.gzclp.tracker.engine.Lift.entries.associateWith { 100 }, dev.gzclp.tracker.engine.Programs.GZCLP))
        then(now.minusDays(30), dev.gzclp.tracker.log.Commands.logBodyWeight(s, null, now.minusDays(30), 180.0))
        for (i in 0 until 4) {
            val at = now.minusDays(4L * (3 - i) + 1)
            then(at, dev.gzclp.tracker.log.Commands.quickLog(s, "Side plank", 2, 30 + 5 * i, 25, at))
        }
        return s
    }
}
