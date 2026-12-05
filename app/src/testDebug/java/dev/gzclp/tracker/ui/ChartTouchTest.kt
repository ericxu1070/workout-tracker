package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.unit.Density
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.Program
import dev.gzclp.tracker.engine.ProgramDay
import dev.gzclp.tracker.log.SessionRecord
import androidx.compose.ui.graphics.Color
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.OffsetDateTime
import kotlin.math.abs

/** Tap and scrub on the charts, read back through the value screen readers hear; renders each picked state to build/shots. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ChartTouchTest {
    @get:Rule val rule = createComposeRule()
    private var view: android.view.View? = null
    /** The screen drawn to a bitmap, as [SheetAndWaterUiTest] reads the cup: captureToImage never settles under Robolectric here. */
    private fun screen(): android.graphics.Bitmap = rule.runOnIdle {
        val v = view!!
        android.graphics.Bitmap.createBitmap(v.width, v.height, android.graphics.Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) }
    }
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots")
    private val t0 = OffsetDateTime.parse("2026-10-01T18:00:00-07:00")
    private val day = ProgramDay("a", "A", emptyList())
    private val sessions = listOf(52, 61, 47, 70, 58, 66).mapIndexed { i, m ->
        SessionRecord("s$i", Program("gzclp", "GZCLP", listOf(day)), day, t0.plusDays(i * 2L), m * 60L, emptyList())
    }
    private val top = listOf(135f, 140f, 145f, 145f, 150f).mapIndexed { i, v -> Pt(t0.plusDays(i * 3L), v) }
    private val e1rm = listOf(160f, 166f, 171f, 172f, 178f).mapIndexed { i, v -> Pt(t0.plusDays(i * 3L), v) }
    /** Six workouts with ten days off between the third and the fourth. */
    private val uneven = listOf(0L to 150f, 2L to 152f, 4L to 155f, 14L to 158f, 16L to 160f, 18L to 161f).map { (d, v) -> Pt(t0.plusDays(d), v) }
    private val single = listOf(Pt(t0, 152f))

    private fun state(text: String?) = SemanticsMatcher("stateDescription is $text") {
        it.config.getOrElseNullable(SemanticsProperties.StateDescription) { null } == text
    }

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) = rule.setContent {
        view = androidx.compose.ui.platform.LocalView.current
        val p = Palettes.darkGreen
        GzTheme(p) { Box(Modifier.background(p.bg).padding(Space.lg)) { content() } }
    }

    @Test fun tappingABarShowsItsValueUntilTappedAgain() {
        show { BarChart(sessions) }
        val chart = rule.onNodeWithContentDescription("6 workouts, Oct\u00A01 to Oct\u00A011, 47 min to 1 hr 10 min, latest 1 hr 6 min")
        chart.assert(state(null))
        // The six bars share the 331 dp after a 48 dp axis, in a 379 dp wide chart: bar 3 centers at 48 + 55.2 × 3.5.
        chart.performTouchInput { click(Offset((48 + 331f / 6 * 3.5f).dp.toPx(), height / 2f)) }
        chart.assert(state("Oct\u00A07, 1 hr 10 min"))
        rule.onRoot().captureRoboImage(File(out, "charts/bar-tap.png").path)
        chart.performTouchInput { click(Offset((48 + 331f / 6 * 3.5f).dp.toPx(), height / 2f)) }
        chart.assert(state(null))
        // The bars reach the plot's right edge, so a tap near it picks the last one.
        chart.performTouchInput { click(Offset(width - 8.dp.toPx(), height / 2f)) }
        chart.assert(state("Oct\u00A011, 1 hr 6 min"))
    }

    @Test fun draggingALineScrubsAndReleasingHidesIt() {
        show { LineChart(listOf(e1rm to Palettes.darkGreen.fg2, top to Palettes.darkGreen.accent), listOf("1RM", "Top"), title = "Bench press") }
        val chart = rule.onNodeWithContentDescription("5 points", substring = true)
        chart.performTouchInput {
            down(Offset(60.dp.toPx(), height / 2f))
            moveBy(Offset(40.dp.toPx(), 0f))
            moveTo(Offset(width - 64.dp.toPx(), height / 2f))
        }
        chart.assert(state("Oct\u00A013, 1RM 178 lb, Top 150 lb"))
        chart.performTouchInput { moveTo(Offset(48.dp.toPx() + (width - 112.dp.toPx()) / 2, height / 2f)) }
        chart.assert(state("Oct\u00A07, 1RM 171 lb, Top 145 lb"))
        rule.onRoot().captureRoboImage(File(out, "charts/line-scrub.png").path)
        chart.performTouchInput { up() }
        chart.assert(state(null))
    }

    @Test fun aVerticalDragIsNotAScrub() {
        show { LineChart(listOf(top to Palettes.darkGreen.accent), listOf("Top"), title = "Bench press") }
        val chart = rule.onNodeWithContentDescription("5 points", substring = true)
        chart.performTouchInput {
            down(center)
            moveBy(Offset(0f, 60.dp.toPx()))
        }
        chart.assert(state(null))
        chart.performTouchInput { up() }
    }

    /** The plot of a 379 dp chart with one short end label: from 48 dp to 64 dp short of the right edge. */
    private fun plotX(fraction: Float) = (48 + (379 - 48 - 64) * fraction).dp

    /** Day 14 of 18 sits 14/18 of the way along, not 3/5 as the fourth of six evenly spaced points. */
    @Test fun pointsSitAtTheirDatesSoAGapLooksLikeOne() {
        show { LineChart(listOf(uneven to Palettes.darkGreen.accent), listOf("Top"), title = "Bench press") }
        val chart = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription))
        chart.performTouchInput { click(Offset(plotX(14f / 18).toPx(), height / 2f)) }
        chart.assert(state("Oct\u00A015, Top 158 lb"))
        chart.performTouchInput { click(Offset(plotX(14f / 18).toPx(), height / 2f)) }
        chart.performTouchInput { click(Offset(plotX(4f / 18).toPx(), height / 2f)) }
        chart.assert(state("Oct\u00A05, Top 155 lb"))
    }

    @Test fun aSinglePointSitsInTheMiddle() {
        show { LineChart(listOf(single to Palettes.darkGreen.accent), listOf("Top"), title = "Bench press") }
        val chart = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription))
        chart.performTouchInput { click(Offset(plotX(0.5f).toPx(), height / 2f)) }
        chart.assert(state("Oct\u00A01, Top 152 lb"))
        rule.onNodeWithContentDescription("Bench press, 1 point, Oct\u00A01. Top 152 lb").assertExists()
    }

    @Test fun aScreenReaderHearsOneSummaryAndStepsThroughThePoints() {
        show { LineChart(listOf(e1rm to Palettes.darkGreen.fg2, top to Palettes.darkGreen.accent), listOf("1RM", "Top"), title = "Bench press") }
        val chart = rule.onNodeWithContentDescription(
            "Bench press, 5 points, Oct\u00A01 to Oct\u00A013. 1RM 160 lb to 178 lb, latest 178 lb; Top 135 lb to 150 lb, latest 150 lb",
        )
        fun act(label: String) = rule.runOnIdle { chart.fetchSemanticsNode().config[SemanticsActions.CustomActions].first { it.label == label }.action() }
        act("Next point")
        chart.assert(state("Oct\u00A01, 1RM 160 lb, Top 135 lb"))
        act("Next point")
        chart.assert(state("Oct\u00A04, 1RM 166 lb, Top 140 lb"))
        act("Previous point")
        act("Previous point")
        chart.assert(state("Oct\u00A01, 1RM 160 lb, Top 135 lb"))
    }

    /** Each chart's summary starts with the name the screen shows for it. */
    @Test fun aSummaryStartsWithItsChartsName() {
        rule.setContent { GzTheme(Palettes.darkGreen) { BodyWeightScreen(Demo.state, Demo.today, {}, {}, {}) } }
        val said = rule.onNodeWithContentDescription("points,", substring = true).fetchSemanticsNode().config[SemanticsProperties.ContentDescription].single()
        assertTrue(said, said.startsWith("Body weight, "))
    }

    /**
     * At 1.0, 1.3 and 2.0 times the text size, a picked point's readout sits in its own band above the plot: outside the picked point's
     * own column (the first to change just above the dates), everything a pick draws sits at least 4 px above the top of what was drawn before.
     */
    @Test fun theReadoutCoversNoData() {
        val p = Palettes.darkGreen
        val flat = listOf(150f, 160f, 160f, 160f, 160f).mapIndexed { i, v -> Pt(t0.plusDays(i * 3L), v) }
        var scale by mutableStateOf(1f)
        rule.setContent {
            view = androidx.compose.ui.platform.LocalView.current
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, scale)) {
                GzTheme(p) { Box(Modifier.background(p.bg).padding(Space.lg)) { key(scale) { LineChart(listOf(flat to p.accent), listOf("Top"), title = "Bench press", note = { LONG_NOTE }) } } }
            }
        }
        for (s in listOf(1f, 1.3f, 2f)) {
            scale = s
            val before = screen()
            repeat(3) { act("Next point") }
            val after = screen()
            val chart = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription)).getUnclippedBoundsInRoot()
            val (left, right) = with(rule.density) { chart.left.roundToPx() to chart.right.roundToPx() }
            val (top, bottom) = with(rule.density) { chart.top.roundToPx() to chart.bottom.roundToPx() }
            val probe = with(rule.density) { (chart.bottom - 40.dp).roundToPx() }
            val picked = (left until right).first { before.getPixel(it, probe) != after.getPixel(it, probe) }
            val clear = with(rule.density) { 10.dp.roundToPx() }
            val ink = (top until bottom).first { y -> (left until right).any { x -> !near(before.getPixel(x, y), p.bg) } }
            for (y in ink - 4 until bottom) for (x in left until right) {
                if (abs(x - picked) >= clear) assertTrue("at ${s}x the readout reaches ($x, $y), below the top of the chart at $ink", near(after.getPixel(x, y), Color(before.getPixel(x, y))))
            }
        }
    }

    /** On a 320 dp phone at twice the text size, the readout of the last point wraps inside the chart instead of running off its edge. */
    @Test fun aLongReadoutStaysInsideANarrowChart() {
        val p = Palettes.darkGreen
        rule.setContent {
            view = androidx.compose.ui.platform.LocalView.current
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                GzTheme(p) { Box(Modifier.width(320.dp).background(p.bg).padding(Space.lg)) { LineChart(listOf(e1rm to p.accent, top to p.fg2), listOf("Est.", "Top"), title = "Bench press", note = { LONG_NOTE }) } }
            }
        }
        repeat(5) { act("Next point") }
        val img = screen()
        val chart = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription)).getUnclippedBoundsInRoot()
        val (from, to) = with(rule.density) { chart.right.roundToPx() to 320.dp.roundToPx() }
        val (y0, y1) = with(rule.density) { chart.top.roundToPx() to chart.bottom.roundToPx() }
        for (x in from until to) for (y in y0 until y1) assertTrue("ink at ($x, $y), right of the chart", near(img.getPixel(x, y), p.bg))
    }

    private fun chartBounds() = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription)).getUnclippedBoundsInRoot()
    private fun px(d: androidx.compose.ui.unit.Dp) = with(rule.density) { d.roundToPx() }
    private fun ink(img: android.graphics.Bitmap, x: Int, y: Int) = !near(img.getPixel(x, y), Palettes.darkGreen.bg)

    /** One point prints its date once, under the point, and not at both ends of an axis with no span. */
    @Test fun aSinglePointPrintsItsDateOnce() {
        show { LineChart(listOf(single to Palettes.darkGreen.accent), listOf("Top"), title = "Bench press") }
        val img = screen()
        val c = chartBounds()
        val rows = px(c.bottom - 18.dp) until px(c.bottom)
        val left = px(c.left + 48.dp)
        assertTrue("a date under the left end", (left until left + px(40.dp)).none { x -> rows.any { ink(img, x, it) } })
        val mid = px((c.left + c.right) / 2)
        assertTrue("a date under the point", (mid - px(20.dp)..mid + px(20.dp)).any { x -> rows.any { ink(img, x, it) } })
    }

    /** An axis keeps one count of decimals: 0.8, 1.0, 1.2 and never 0.8, 1, 1.2. */
    @Test fun anAxisKeepsOneCountOfDecimals() {
        assertEquals(0, decimals(5f))
        assertEquals(1, decimals(0.2f))
        assertEquals(1, decimals(2.5f))
        assertEquals(2, decimals(0.25f))
    }

    /** Up to 20 points, each measured point shows as a dot wider than the line, so a straight run reads as its days. */
    @Test fun aFewPointsShowAsDots() {
        val p = Palettes.darkGreen
        val flat = List(5) { Pt(t0.plusDays(it * 3L), 150f) }
        show { LineChart(listOf(flat to p.accent), listOf("Top"), title = "Bench press") }
        val img = screen()
        val x = px(16.dp + plotX(0.5f))
        val tall = (0 until img.height).count { near(img.getPixel(x, it), p.accent) }
        assertTrue("the middle point is $tall px tall", tall >= px(4.5.dp))
    }

    /** At twice the text size the axis widens with its labels: no label ink reaches the line. */
    @Test fun theAxisWidensWithTheText() {
        val p = Palettes.darkGreen
        rule.setContent {
            view = androidx.compose.ui.platform.LocalView.current
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                GzTheme(p) { Box(Modifier.background(p.bg).padding(Space.lg)) { LineChart(listOf(top to p.accent), listOf("Top"), title = "Bench press") } }
            }
        }
        val img = screen()
        val c = chartBounds()
        val rows = px(c.top) until px(c.bottom - 24.dp)
        val start = (px(c.left) until px(c.right)).first { x -> rows.any { near(img.getPixel(x, it), p.accent) } }
        val labels = (px(c.left) until px(c.right)).last { x -> rows.any { near(img.getPixel(x, it), p.fg2) } }
        assertTrue("labels end at $labels, the line starts at $start", labels < start)
    }

    /** A long end label takes at most a third of the chart: the plot keeps two thirds, and the label is cut inside the chart. */
    @Test fun aLongNameLeavesThePlotTwoThirds() {
        val p = Palettes.darkGreen
        val flat = List(5) { Pt(t0.plusDays(it * 3L), 165f) }
        show { LineChart(listOf(flat to p.accent, top to p.fg2), listOf("You", "Bartholomew the Great"), title = "Squat") }
        val img = screen()
        val c = chartBounds()
        val y = (px(c.top) until px(c.bottom)).first { near(img.getPixel(px(c.left + 60.dp), it), p.accent) } + px(1.dp)
        val end = (px(c.left + 60.dp) until px(c.right)).first { !near(img.getPixel(it, y), p.accent) }
        assertTrue("the plot ends at ${end - px(4.dp)}", end - px(4.dp) >= px(c.left) + (px(c.right) - px(c.left)) * 2 / 3 - px(2.dp))
        for (x in px(c.right) until px(c.right + 16.dp)) for (yy in px(c.top) until px(c.bottom)) assertTrue("ink at ($x, $yy), right of the chart", !ink(img, x, yy))
    }

    /** Two lines ending at the floor push their labels apart upward, never down into the dates. */
    @Test fun endLabelsStayOffTheFloor() {
        val p = Palettes.darkGreen
        val low = listOf(160f, 155f, 150f).mapIndexed { i, v -> Pt(t0.plusDays(i * 3L), v) }
        show { LineChart(listOf(low to p.accent, low to p.fg2), listOf("Est.", "Top"), title = "Bench press") }
        val img = screen()
        val c = chartBounds()
        val floor = px(c.bottom - 24.dp)
        val lowest = (px(c.top) until px(c.bottom)).last { y -> (px(c.right - 56.dp) until px(c.right)).any { ink(img, it, y) } }
        assertTrue("an end label reaches $lowest, the floor is $floor", lowest <= floor + px(10.dp))
    }

    /** At twice the text size two lines ending together still keep their labels apart: no row holds ink of both. */
    @Test fun endLabelsKeepApartAtLargeText() {
        val p = Palettes.darkGreen
        val high = listOf(160f, 175f, 170f, 165f, 152f).mapIndexed { i, v -> Pt(t0.plusDays(i * 5L), v) }
        val low = listOf(150f, 160f, 158f, 155f, 150f).mapIndexed { i, v -> Pt(t0.plusDays(i * 5L), v) }
        rule.setContent {
            view = androidx.compose.ui.platform.LocalView.current
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                GzTheme(p) { Box(Modifier.background(p.bg).padding(Space.lg)) { LineChart(listOf(high to p.accent, low to p.fg2), listOf("Est.", "Top"), title = "Bench press") } }
            }
        }
        val img = screen()
        val c = chartBounds()
        val xs = px(c.right - 40.dp) until px(c.right)
        val rows = px(c.top) until px(c.bottom - 24.dp)
        val est = rows.filter { y -> xs.any { near(img.getPixel(it, y), p.accent) } }.toSet()
        val top = rows.filter { y -> xs.any { near(img.getPixel(it, y), p.fg2) } }.toSet()
        assertTrue("rows with both labels: ${est intersect top}", (est intersect top).isEmpty())
    }

    /** Each series can take its own line width: a thin line under a thick one. */
    @Test fun aSeriesTakesItsOwnWidth() {
        val p = Palettes.darkGreen
        val lo = List(5) { Pt(t0.plusDays(it * 3L), 150f) }
        val hi = List(5) { Pt(t0.plusDays(it * 3L), 160f) }
        show { LineChart(listOf(lo to p.accent, hi to p.fg), listOf("Day", "Avg"), title = "Body weight", widths = listOf(1.5.dp, 2.5.dp)) }
        val img = screen()
        val x = px(16.dp + plotX(0.3f))
        val thin = (0 until img.height).count { near(img.getPixel(x, it), p.accent) }
        val thick = (0 until img.height).count { near(img.getPixel(x, it), p.fg) }
        assertTrue("thin $thin px, thick $thick px", thin < thick)
    }

    private fun near(px: Int, c: Color) = Color(px).let { (it.red - c.red).let { d -> d * d } + (it.green - c.green).let { d -> d * d } + (it.blue - c.blue).let { d -> d * d } } < 0.02f
    private fun act(label: String) = rule.runOnIdle {
        rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription)).fetchSemanticsNode().config[SemanticsActions.CustomActions].first { it.label == label }.action()
    }
    private val LONG_NOTE = "That workout: Est. 181 lb, Top 150 lb"
}
