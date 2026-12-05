package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalInspectionMode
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
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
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
            val cup = rule.onNode(androidx.compose.ui.test.hasContentDescription("Water cup"))
            cup.performTouchInput { down(Offset(centerX, bottom - 4f)); moveTo(Offset(centerX, centerY)) }
            rule.onRoot().captureRoboImage(File(out, "dark-graphite-29-water-pour-$size.png").path)
            cup.performTouchInput { up() }
        }
    }
}
