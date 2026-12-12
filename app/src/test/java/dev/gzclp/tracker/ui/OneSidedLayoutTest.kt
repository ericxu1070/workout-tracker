package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.OffsetDateTime

/** Where a one-sided move's L and R fields sit, and where its labels break: R under L on the same edges, and the reps header over L, at 411 dp and at 320 dp with 200% text. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class OneSidedLayoutTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    private val now = OffsetDateTime.parse("2026-12-06T09:30:00-08:00")

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    /** A split whose next day is [exercise] alone, pistol squats unless named, with its weights set. */
    private fun pistolSplit(exercise: String = "Pistol squat"): AppState {
        var s = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
            .then { Commands.logBodyWeight(it, null, now.minusDays(1), 180.0) }
            .then { Commands.copySplit(it, "full_body", "Legs") }
        val split = s.customPrograms.keys.single()
        s = s.then { Commands.chooseProgram(it, split) }
        val day = s.nextDay
        for (slot in day.slots) s = s.then { Commands.removeSplitExercise(it, split, day.id, slot.ex) }
        s = s.then { Commands.addSplitExercise(it, split, day.id, exercise) }
        while (true) {
            val ex = Commands.missingWeight(s) ?: break
            s = s.then { Commands.startingWeight(it, ex, 0) }
        }
        return s
    }

    /** [content] at [scale] times the text size, as the system's font size setting gives it. */
    private fun show(scale: Float, content: @Composable () -> Unit) = rule.setContent {
        CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, scale)) { GzTheme(Palettes.dark) { content() } }
    }

    private fun bounds(label: String): Rect = rule.onNodeWithContentDescription(label).fetchSemanticsNode().boundsInRoot

    private fun topSetsRightUnderLeft(scale: Float) {
        val state = pistolSplit().then { Commands.startTop(it, now) }
        show(scale) { TopSetsScreen(state, { _, _, _, _, _ -> }, {}, {}) }
        val l = bounds("Pistol squat top set left reps")
        val r = bounds("Pistol squat top set right reps")
        assertEquals(l.left, r.left, 0.5f)
        assertEquals(l.right, r.right, 0.5f)
        assertTrue("$l above $r", l.bottom <= r.top)
        assertTrue("check inside the screen", bounds("Log Pistol squat top set").right <= screenRight())
    }

    @Test fun topSetsRightFieldSharesTheLeftsEdges() = topSetsRightUnderLeft(1f)

    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun topSetsRightFieldSharesTheLeftsEdgesAt320AndDoubleText() {
        topSetsRightUnderLeft(2f)
        assertEquals(840f, screenRight(), 1f)
    }

    private fun repsHeaderOverLeft(scale: Float) {
        val state = pistolSplit().then { Commands.start(it, now) }
        show(scale) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) }
        val l = bounds("Pistol squat set 1 left reps")
        val header = rule.onNodeWithText("Reps").fetchSemanticsNode().boundsInRoot
        assertTrue("$header over $l", header.right > l.left && header.right <= l.right)
    }

    @Test fun repsHeaderSitsOverTheLeftField() = repsHeaderOverLeft(1f)

    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun repsHeaderSitsOverTheLeftFieldAt320AndDoubleText() {
        repsHeaderOverLeft(2f)
        assertEquals(840f, screenRight(), 1f)
    }

    private fun sidePlankRow(scale: Float): Map<String, Rect> {
        val state = pistolSplit("Side plank").then { Commands.start(it, now) }
        show(scale) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) }
        val b = mapOf(
            "l" to bounds("Side plank set 1 left seconds"), "r" to bounds("Side plank set 1 right seconds"), "check" to bounds("Log Side plank set 1"),
            "lt" to bounds("Start timer, Side plank set 1 left"), "rt" to bounds("Start timer, Side plank set 1 right"),
        )
        assertEquals(b["l"]!!.left, b["r"]!!.left, 1f)
        for ((k, v) in b) assertTrue("$k $v inside the screen", v.right <= screenRight())
        for (k in listOf("lt", "rt")) assertEquals("$k ${b[k]}", 44f * 2.625f, b[k]!!.width, 1f)
        return b
    }

    private fun Rect.beside(o: Rect) = left >= o.right && top < o.bottom && bottom > o.top
    private fun Rect.under(o: Rect) = top >= o.bottom

    /** At 411 dp each side's timer sits on its field's line, 44 dp, and the check keeps its 44 dp. */
    @Test fun aSidePlanksTimersSitBesideTheirSides() {
        val b = sidePlankRow(1f)
        assertTrue("$b", b["lt"]!!.beside(b["l"]!!) && b["rt"]!!.beside(b["r"]!!) && b["r"]!!.under(b["l"]!!))
        assertEquals(44f * 2.625f, b["check"]!!.width, 1f)
    }

    /** At 320 dp with 200% text neither line holds another 44 dp button, so each timer takes a line under its field. */
    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun aSidePlanksTimersTakeLinesUnderTheirSidesAt320AndDoubleText() {
        val b = sidePlankRow(2f)
        assertTrue("$b", b["lt"]!!.under(b["l"]!!) && b["r"]!!.under(b["lt"]!!) && b["rt"]!!.under(b["r"]!!))
        assertEquals(840f, screenRight(), 1f)
    }

    /** A two-sided hold keeps its timer beside its one seconds field, on a 360 dp phone too. */
    private fun plankTimerInLine() {
        val state = pistolSplit("Plank").then { Commands.start(it, now) }
        show(1f) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) }
        val field = bounds("Plank set 1 seconds")
        val timer = bounds("Start timer, Plank set 1")
        assertTrue("$timer beside $field", timer.left >= field.right && timer.top < field.bottom && timer.bottom > field.top)
    }

    @Test fun aPlanksTimerStaysBesideItsSeconds() = plankTimerInLine()

    @Config(qualifiers = "w360dp-h891dp-420dpi")
    @Test fun aPlanksTimerStaysBesideItsSecondsAt360() = plankTimerInLine()

    /** A one-sided hold's quick-log label, "Log 3 × 30 s L, 30 s R", wraps at 320 dp with 200% text, and only after the comma. */
    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun aOneSidedHoldsQuickLogLabelBreaksOnlyAfterTheComma() {
        show(2f) { Column { Sheet(true, {}) { QuickLogSheet(pistolSplit(), { now }, exercise = "side_plank") { _, _, _, _, _ -> } } } }
        val node = rule.onNodeWithText("Log 3 × ", substring = true, useUnmergedTree = true).fetchSemanticsNode()
        val label = node.config[SemanticsProperties.Text].joinToString("") { it.text }
        val layouts = mutableListOf<TextLayoutResult>()
        node.config[SemanticsActions.GetTextLayoutResult].action!!(layouts)
        val t = layouts.single()
        val lines = (0 until t.lineCount).map { label.substring(t.getLineStart(it), t.getLineEnd(it)).trim() }
        assertTrue("$lines", label.contains("\u00A0s\u00A0L, ") && lines.size == 2 && lines[0].endsWith(","))
    }

    /** History's collapsed line for a quick-logged side plank wraps whole at 320 dp with 200% text instead of cutting "40 s R" off. */
    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun aSidePlanksHistoryLineWrapsWholeAt320AndDoubleText() {
        val state = pistolSplit().then { Commands.quickLog(it, "Side plank", 3, 45, 25, now, right = 40) }
        show(2f) { SessionScreen(state, state.oneOffs.values.last(), {}, {}) }
        val node = rule.onNodeWithText("3 × 45", substring = true, useUnmergedTree = true).fetchSemanticsNode()
        val layouts = mutableListOf<TextLayoutResult>()
        node.config[SemanticsActions.GetTextLayoutResult].action!!(layouts)
        val t = layouts.single()
        assertTrue("${t.lineCount} lines", t.lineCount == 2 && !t.isLineEllipsized(1) && !t.hasVisualOverflow)
    }

    private fun screenRight() = rule.onNode(isRoot()).fetchSemanticsNode().boundsInRoot.right
}
