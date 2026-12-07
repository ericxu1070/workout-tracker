package dev.gzclp.tracker.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Constraints
import kotlin.math.roundToInt
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.log.mondayOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.DayOfWeek
import java.time.YearMonth
import java.time.format.TextStyle
import java.util.Locale
import java.util.TimeZone

/** Issue #201's labels on a 320 dp phone at 200% text: each shows whole, wraps only between words, and stays on screen. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w320dp-h891dp-420dpi")
class LabelFitTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun textLayout(n: SemanticsNode): TextLayoutResult =
        mutableListOf<TextLayoutResult>().also { n.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(it) }.first()

    private fun nodes() = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text), useUnmergedTree = true).fetchSemanticsNodes()
        .map { it.config[SemanticsProperties.Text].joinToString("") to it }

    private fun screenRight() = rule.onNode(isRoot()).fetchSemanticsNode().boundsInRoot.right

    /** [text]'s every line is whole, the ones before its last end between words, and it ends inside the screen. */
    private fun assertWhole(text: String, n: SemanticsNode) {
        val l = textLayout(n)
        assertTrue("\"$text\" cut short", (0 until l.lineCount).none(l::isLineEllipsized))
        for (i in 0 until l.lineCount - 1) {
            val end = l.getLineEnd(i)
            assertTrue("line $i of \"$text\" ends mid-word at $end", text[end - 1] in " ​" || text.getOrNull(end) == ' ')
        }
        assertTrue("\"$text\" ends at ${n.boundsInRoot.right}, past the screen", n.boundsInRoot.right <= screenRight() + 0.5f)
    }

    private fun assertWhole(text: String) = nodes().filter { it.first == text }.also { assertTrue("\"$text\" not shown", it.isNotEmpty()) }.forEach { assertWhole(text, it.second) }

    @Test fun quickLogShowsEachLabelWhole() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(Palettes.dark) { Sheet(true, {}) { QuickLogSheet(LabelFit.holds(), { LabelFit.now }, "side_plank") { _, _, _, _, _ -> } } } }
        for (label in listOf("Exercise", "Side plank", "Sets", "Seconds", "Added weight, lb")) assertWhole(label)
    }

    /** What each lift chart ends on, drawn in the room the hold page's chart leaves right of its plot. A friend's name wider than a third of the chart is still cut, so the plot keeps two thirds. */
    @Test fun chartEndLabelsShowWhole() {
        RuntimeEnvironment.setFontScale(2f)
        lateinit var tm: TextMeasurer
        lateinit var density: Density
        rule.setContent {
            tm = rememberTextMeasurer()
            density = LocalDensity.current
            GzTheme(Palettes.dark) { ExerciseScreen(LabelFit.holds(), "side_plank", {}, {}, today = LabelFit.now.toLocalDate()) }
        }
        val chart = rule.onNode(hasContentDescription("Longest hold", substring = true))
        chart.performScrollTo()
        val w = chart.fetchSemanticsNode().boundsInRoot.width
        val charts = listOf(
            listOf("Held" to "45 s"),
            listOf("Est." to "209", "Top" to "195", "Tested" to "225"),
            listOf("Day" to "181.0", "Avg" to "182.0"),
            listOf("" to "1.25"),
            listOf("You" to "225", "Sam" to "245"),
        )
        rule.runOnIdle {
            for (labels in charts) {
                val ends = EndLabels(tm, density, labels)
                val room = ends.gap(w) - with(density) { 8.dp.toPx() }
                labels.forEachIndexed { i, (name, value) ->
                    val rows = ends.rows(i, room, ends.stacked(w))
                    val pieces = rows.flatten()
                    assertTrue("$name $value cut short", pieces.none { p -> (0 until p.lineCount).any(p::isLineEllipsized) })
                    assertEquals("$name $value", "$name $value".replace(" ", ""), pieces.joinToString("") { it.layoutInput.text.text }.replace(" ", ""))
                    for (row in rows) assertTrue("$name $value: a row ${row.sumOf { it.size.width }} px wide in $room", row.sumOf { it.size.width } <= room + 0.5f)
                }
            }
        }
    }

    @Test fun workoutHeaderWrapsALiftsNameAtWords() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(Palettes.dark) { WorkoutScreen(Demo.state, Demo.now, null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}) } }
        for (name in listOf("Squat", "Bench press", "Lat pulldown")) {
            rule.onAllNodes(hasText(name))[0].performScrollTo()
            assertWhole(name)
        }
        for (text in listOf("Swap", "120 lb")) nodes().filter { it.first == text }.forEach { assertWhole(text, it.second) }
    }

    private val dayNames = DayOfWeek.entries.flatMap { listOf(it.getDisplayName(TextStyle.SHORT, Locale.US), it.getDisplayName(TextStyle.NARROW, Locale.US)) }.toSet()

    /** The weekday headers on screen: [count] of them, each on one line, whole. */
    private fun assertWeekdaysOnOneLine(count: Int) {
        val days = nodes().filter { it.first in dayNames }
        assertEquals("weekday headers", count, days.size)
        for ((text, n) in days) {
            assertWhole(text, n)
            assertEquals("\"$text\" on one line", 1, textLayout(n).lineCount)
        }
    }

    /**
     * Month's weekday headers in a row whose seven columns differ by 1 px: at a width where the widest short name fits the wider
     * columns only, all seven are letters; one px wider per column, all seven are short names.
     */
    @Test fun weekdaysTakeOneFormAcrossTheRow() {
        lateinit var tm: TextMeasurer
        var outer by mutableStateOf(0)
        rule.setContent {
            tm = rememberTextMeasurer()
            val fixed = Modifier.layout { m, _ -> m.measure(Constraints.fixedWidth(outer)).let { p -> layout(p.width, p.height) { p.place(0, 0) } } }
            GzTheme(Palettes.dark) { Column(if (outer == 0) Modifier else fixed) { MonthGrid(Demo.state, Demo.today, YearMonth.from(Demo.today), {}) } }
        }
        fun headers() = nodes().filter { it.first in dayNames }
        fun row() = headers().let { h -> (h.maxOf { it.second.boundsInRoot.right } - h.minOf { it.second.boundsInRoot.left }).roundToInt() }
        val padding = rule.onNode(isRoot()).fetchSemanticsNode().boundsInRoot.width.roundToInt() - row()
        val widest = rule.runOnIdle { DayOfWeek.entries.maxOf { tm.measure(it.getDisplayName(TextStyle.SHORT, Locale.US), Type.caption).size.width } }
        val short = DayOfWeek.entries.map { it.getDisplayName(TextStyle.SHORT, Locale.US) }
        val narrow = DayOfWeek.entries.map { it.getDisplayName(TextStyle.NARROW, Locale.US) }
        for ((perColumn, want) in listOf(widest - 1 to narrow, widest to short)) {
            rule.runOnIdle { outer = 7 * perColumn + 3 + padding }
            rule.waitForIdle()
            assertEquals("a row ${row()} px wide, the widest short name $widest px", 7 * perColumn + 3, row())
            assertEquals("headers in a row of ${row()} px", want, headers().sortedBy { it.second.boundsInRoot.left }.map { it.first })
        }
    }

    /** A stacked [BesideOrUnder] is as tall as its label with nothing in its trail, and label, [Space.xs] and trail with one. */
    @Test fun anEmptyTrailAddsNoHeight() {
        var trail by mutableStateOf(false)
        rule.setContent {
            GzTheme(Palettes.dark) {
                Box(Modifier.width(120.dp)) {
                    BesideOrUnder({ Txt("A label long enough to wrap", Type.body, Modifier.testTag("lead")) }, Modifier.testTag("row")) {
                        if (trail) Box(Modifier.size(20.dp).testTag("trail"))
                    }
                }
            }
        }
        fun h(tag: String) = rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.height
        val density = rule.activity.resources.displayMetrics.density
        assertTrue("the label wraps", h("lead") > 30 * density)
        assertEquals("empty trail", h("lead"), h("row"), 0.5f)
        rule.runOnIdle { trail = true }
        rule.waitForIdle()
        assertEquals("with a trail", h("lead") + (Space.xs.value + 20) * density, h("row"), 1f)
    }

    @Test fun monthWeekdaysFitOnOneLine() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(Palettes.dark) { Column { MonthGrid(Demo.state, Demo.today, YearMonth.from(Demo.today), {}) } } }
        assertWeekdaysOnOneLine(7)
    }

    @Test fun weekStripDaysFitOnOneLine() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(Palettes.dark) { Column { WeekView(Demo.state, emptyList(), mondayOf(Demo.today), Demo.today, {}, {}) } } }
        assertWeekdaysOnOneLine(7)
    }

    @Test fun challengeDaysFitOnOneLine() {
        RuntimeEnvironment.setFontScale(2f)
        TimeZone.setDefault(TimeZone.getTimeZone(ChallengesDemo.zone))
        rule.setContent { GzTheme(Palettes.dark) { with(ChallengesDemo) { ChallengeScreen(SocialDemo.account, page(DAYS), DAYS, mine, now, zone, {}, {}, {}, {}) } } }
        rule.onNode(hasText("Your days")).performScrollTo()
        assertWeekdaysOnOneLine(7)
    }

    /** The Exercises tab's rows: Body weight and Strength, then each lift with its best set and estimated 1RM. The filter pills are not rows. */
    @Test fun exercisesRowsShowWhole() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(Palettes.dark) { ExercisesScreen(Demo.state.copy(active = null), {}, {}, {}, today = Demo.today) } }
        val pills = setOf("All muscles", "All equipment")
        fun rows() = nodes().filter { it.first !in pills && it.second.boundsInRoot.height > 0f }
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Strength"))
        val top = rows()
        assertTrue("Body weight row shown", top.any { it.first == "Body weight" })
        for ((t, n) in top) assertWhole(t, n)
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Lifts"))
        val lifts = rows()
        assertTrue("lift rows shown", lifts.any { it.first.startsWith("Best ") })
        for ((t, n) in lifts) assertWhole(t, n)
    }
}
