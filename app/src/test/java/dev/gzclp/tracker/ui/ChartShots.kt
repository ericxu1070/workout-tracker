package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.unit.Density
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.WaterLog
import dev.gzclp.tracker.log.exerciseLogs
import dev.gzclp.tracker.log.mondayOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import dev.gzclp.tracker.log.standing
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * The charts, History, the week view, cardio and water in a flat dark theme and in Liquid Glass, for reviewing them on their own:
 * `./gradlew recordRoborazziDebug --tests '*ChartShots' -PgzclpShots=dir`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ChartShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots")
    private val looks = listOf(Palettes.dark, Palettes.glass)

    private fun shot(p: Palette, name: String, tall: Boolean = false, content: @Composable () -> Unit) {
        out.mkdirs()
        if (tall) RuntimeEnvironment.setQualifiers("w411dp-h3000dp-420dpi")
        captureRoboImage(File(out, "${p.id}-$name.png").path) {
            val motion = Motion(if (p.glass) LoadedEffects else emptySet())
            CompositionLocalProvider(LocalInspectionMode provides true, LocalMotion provides motion) { GzTheme(p) { Box(Modifier.fillMaxSize().background(p.bg)) { content() } } }
        }
        if (tall) RuntimeEnvironment.setQualifiers("w411dp-h891dp-420dpi")
    }

    private val idle = Demo.state.copy(active = null)
    private val now = Demo.now
    private val today = now.toLocalDate()

    /** A line with a 10-day gap between its third and fourth points, and a line of one point. */
    @Test fun charts() {
        val t0 = now.minusDays(30)
        val uneven = listOf(0L to 150f, 2L to 152f, 4L to 155f, 14L to 158f, 16L to 160f, 18L to 161f).map { (d, v) -> Pt(t0.plusDays(d), v) }
        val single = listOf(Pt(t0, 152f))
        for (p in looks) {
            shot(p, "chart-uneven") { Column(Modifier.padding(Space.lg)) { LineChart(listOf(uneven to p.accent), listOf("Top"), title = "Top set") } }
            shot(p, "chart-single") { Column(Modifier.padding(Space.lg)) { LineChart(listOf(single to p.accent), listOf("Top"), title = "Top set") } }
        }
    }

    /** The cup at every slider stop from the espresso cup to the tumbler, and from the bottle to the jug. */
    @Test fun cups() {
        val sizes = (100..325 step 25) + (800..1000 step 50)
        for (p in looks) shot(p, "cups") {
            Column(Modifier.padding(Space.lg)) {
                sizes.chunked(4).forEach { row ->
                    androidx.compose.foundation.layout.Row {
                        row.forEach { ml ->
                            Column(Modifier.weight(1f)) {
                                MorphingCup(ml, 1f, Modifier.fillMaxWidth().aspectRatio(1f))
                                Txt("$ml ml", Type.caption, color = p.fg2)
                            }
                        }
                        repeat(4 - row.size) { Box(Modifier.weight(1f)) }
                    }
                }
            }
        }
    }

    /** The line chart's finish: a ratio axis, large text, a long end label, two lines ending at the floor; then the month view and Food's water row. */
    @Test fun finish() {
        val t0 = now.minusDays(30)
        fun line(vararg v: Pair<Long, Float>) = v.map { (d, x) -> Pt(t0.plusDays(d), x) }
        val ratio = line(0L to 0.82f, 4L to 0.9f, 9L to 0.97f, 14L to 1.05f, 20L to 1.12f, 24L to 1.18f)
        val high = line(0L to 160f, 5L to 175f, 10L to 170f, 15L to 165f, 20L to 152f)
        val low = line(0L to 150f, 5L to 160f, 10L to 158f, 15L to 155f, 20L to 150f)
        for (p in looks) {
            shot(p, "chart-ratio") { Column(Modifier.padding(Space.lg)) { LineChart(listOf(ratio to p.accent), listOf(""), unit = "×", minSpan = 0.3f, value = { Fmt.ratio(it.toDouble()) }, title = "Estimated 1RM per body weight") } }
            shot(p, "chart-large-font") {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 1.6f)) {
                    Column(Modifier.padding(Space.lg)) { LineChart(listOf(high to p.accent, low to p.fg2), listOf("Est.", "Top"), title = "Estimated 1RM") }
                }
            }
            shot(p, "chart-long-name") { Column(Modifier.padding(Space.lg)) { LineChart(listOf(high to p.accent, low to p.fg2), listOf("You", "Bartholomew the Great"), title = "Squat") } }
            shot(p, "chart-floor") { Column(Modifier.padding(Space.lg)) { LineChart(listOf(low to p.accent, low.map { it.copy(v = it.v + 1f) } to p.fg2), listOf("Est.", "Top"), title = "Estimated 1RM") } }
            shot(p, "10-history-month") { TabFrame(Tab.History, {}) { HistoryScreen(idle, HistoryView.Month, {}, {}, {}, today) {} } }
            shot(p, "22-food") { TabFrame(Tab.Food, {}) { FoodScreen(emptyList(), today, today, null, {}, {}, {}, {}) } }
        }
    }

    /** Food's water row on a 320 dp phone at twice the text size. */
    @Test fun foodLargeText() {
        RuntimeEnvironment.setQualifiers("w320dp-h891dp-420dpi")
        for (p in looks) shot(p, "22-food-large-text") {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                TabFrame(Tab.Food, {}) { FoodScreen(emptyList(), today, today, null, {}, {}, {}, {}) }
            }
        }
        RuntimeEnvironment.setQualifiers("w411dp-h891dp-420dpi")
    }

    @Test fun screens() {
        val lastWeek = mondayOf(today).minusDays(7)
        val bench = idle.exerciseLogs().first { it.id == "bench" }
        for (p in looks) {
            shot(p, "09-exercise-detail") { ExerciseScreen(idle, bench.id, {}, {}) }
            shot(p, "09-exercise-percentile") { ExerciseScreen(idle, bench.id, {}, {}, birthYear = 1992, today = today, initialView = 2) }
            shot(p, "10-strength") { StrengthScreen(idle, false, 1992, today, {}, {}, {}, {}) }
            shot(p, "15-body-weight") { BodyWeightScreen(idle, today, {}, {}, {}) }
            shot(p, "15-body-weight-empty") { BodyWeightScreen(idle.copy(bodyWeights = emptyMap()), today, {}, {}, {}) }
            shot(p, "10-history") { TabFrame(Tab.History, {}) { HistoryScreen(idle, HistoryView.All, {}, {}, {}, today) {} } }
            shot(p, "10-history-full", tall = true) { TabFrame(Tab.History, {}) { HistoryScreen(idle, HistoryView.All, {}, {}, {}, today) {} } }
            shot(p, "10-history-empty") { TabFrame(Tab.History, {}) { HistoryScreen(idle.copy(sessions = emptyList(), cardio = emptyMap()), HistoryView.All, {}, {}, {}, today) {} } }
            shot(p, "10-history-week") { TabFrame(Tab.History, {}) { HistoryScreen(idle, HistoryView.Week, {}, {}, {}, today) { WeekView(idle, emptyList(), lastWeek, today, {}, {}) } } }
            shot(p, "10-history-week-empty") {
                TabFrame(Tab.History, {}) { HistoryScreen(idle, HistoryView.Week, {}, {}, {}, today) { WeekView(idle, emptyList(), mondayOf(today).minusDays(70), today, {}, {}) } }
            }
            shot(p, "11-session") { SessionScreen(idle, idle.sessions.last(), {}, {}) }
            shot(p, "19-cardio") { CardioScreen(idle, today, 180, {}, {}, {}, {}) }
            shot(p, "19-cardio-mid-lift") { CardioScreen(idle, today, 180, {}, {}, {}, {}, lifting = true) }
            shot(p, "19-cardio-over-goal") { CardioScreen(idle, today, 120, {}, {}, {}, {}) }
            shot(p, "19-cardio-empty") { CardioScreen(idle.copy(cardio = emptyMap()), today, 150, {}, {}, {}, {}) }
            val start = now.minusMinutes(41)
            val run = Commands.startCardio(idle, Activities.of("running")!!, start).fold(idle) { s, e -> s.apply(Entry(s.lastSeq + 1, start, e)) }.cardioActive!!
            shot(p, "20-cardio-running") { CardioRunScreen(run, now, {}, {}, {}) }
            shot(p, "29-water") { WaterScreen(idle, today, today, { now.toLocalTime() }, WaterLog.goalMl(idle, today, null), onBack = {}, pace = false) }
        }
    }
}

/** The water page mid-pour at 800 and 1000 ml, the vessels that reach highest, to check the pour's amount clears them. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class PourShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots")

    @Test fun pours() {
        val idle = Demo.state.copy(active = null)
        var ml by mutableStateOf(800)
        rule.setContent { GzTheme(Palettes.dark) { androidx.compose.runtime.key(ml) { WaterScreen(idle, Demo.today, Demo.today, { Demo.now.toLocalTime() }, cupSizeMl = ml, onBack = {}, pace = false) } } }
        for (size in listOf(800, 1000)) {
            ml = size
            rule.waitForIdle()
            val cup = rule.onNode(androidx.compose.ui.test.hasContentDescription("Log one cup"))
            cup.performTouchInput { down(Offset(centerX, bottom - 4f)); moveTo(Offset(centerX, centerY)) }
            rule.onRoot().captureRoboImage(File(out, "dark-graphite-29-water-pour-$size.png").path)
            cup.performTouchInput { up() }
        }
    }
}

/** Each chart with a point picked, in the same looks as [ChartShots], to review where the readout sits. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ReadoutShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots")
    private var look by mutableStateOf(Palettes.dark)
    private val idle = Demo.state.copy(active = null)
    private val today = Demo.today

    private fun each(name: String, content: @Composable () -> Unit, tap: Float) {
        rule.setContent { GzTheme(look) { Box(Modifier.fillMaxSize().background(look.bg)) { Column(Modifier.padding(Space.lg)) { content() } } } }
        for (p in listOf(Palettes.dark, Palettes.glass)) {
            look = p
            rule.waitForIdle()
            val chart = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription)).onFirst()
            chart.performTouchInput { click(Offset(width * tap, height / 2f)) }
            rule.onRoot().captureRoboImage(File(out, "${p.id}-readout-$name.png").path)
            chart.performTouchInput { click(Offset(width * tap, height / 2f)) }
        }
    }

    @Test fun line() {
        val t0 = Demo.now.minusDays(30)
        val est = listOf(0L to 180f, 2L to 184f, 4L to 186f, 14L to 190f, 16L to 191f, 18L to 194f).map { (d, v) -> Pt(t0.plusDays(d), v) }
        val top = est.map { it.copy(v = it.v - 30f) }
        each("line", { LineChart(listOf(est to look.accent, top to look.fg2), listOf("Est.", "Top"), title = "Bench press", note = { t -> if (t == est[2].t) "That workout: Est. 181 lb, Top 150 lb" else null }) }, 0.283f)
    }

    @Test fun bars() = each("bars", { BarChart(idle.sessions.filter { it.sets.isNotEmpty() && !it.quick }.takeLast(16)) }, 0.5f)

    @Test fun cardio() = each("cardio", { CardioScreen(idle, today, 180, {}, {}, {}, {}) }, 0.67f)

    /** The oldest week over a two-hour goal, its bar picked: the readout and the bar both stay clear of "Goal". */
    @Test fun cardioOverGoal() = each("cardio-over-goal", { CardioScreen(idle, today, 120, {}, {}, {}, {}) }, 0.2f)

    /** A 320 dp phone at twice the text size, the last point picked: the readout wraps inside the chart. */
    @Test fun lineLargeText() {
        val t0 = Demo.now.minusDays(30)
        val est = listOf(0L to 180f, 2L to 184f, 4L to 186f, 14L to 190f, 16L to 191f, 18L to 194f).map { (d, v) -> Pt(t0.plusDays(d), v) }
        each("line-large-text", {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                Box(Modifier.width(288.dp)) { LineChart(listOf(est to look.accent, est.map { it.copy(v = it.v - 30f) } to look.fg2), listOf("Est.", "Top"), title = "Bench press", note = { "That workout: Est. 181 lb, Top 150 lb" }) }
            }
        }, 0.7f)
    }

    @Test fun standing() = each("standing", { StandingCurve(standing(dev.gzclp.tracker.engine.NormLift.SQUAT, 315, dev.gzclp.tracker.engine.Peer(false, 82.0, 34.0))) }, 0.4f)
}
