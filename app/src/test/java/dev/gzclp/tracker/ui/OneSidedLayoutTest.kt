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

    /** A side plank's row: R and the timer take a line under L, the R field on L's edges, and nothing leaves the screen. */
    private fun sidePlankRowTucks(scale: Float) {
        val state = pistolSplit("Side plank").then { Commands.start(it, now) }
        show(scale) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) }
        val l = bounds("Side plank set 1 left seconds")
        val r = bounds("Side plank set 1 right seconds")
        val timer = bounds("Start timer, Side plank set 1")
        assertEquals(l.left, r.left, 1f)
        assertTrue("$l above $r and $timer", l.bottom <= r.top && l.bottom <= timer.top)
        for (b in listOf(bounds("Log Side plank set 1"), r, timer)) assertTrue("$b inside the screen", b.right <= screenRight())
    }

    /** At 411 dp the side plank's check keeps its full 44 dp beside L, as every two-sided row's does. */
    @Test fun aSidePlankRowTucksItsRightAndTimer() {
        sidePlankRowTucks(1f)
        assertEquals(44f * 2.625f, bounds("Log Side plank set 1").width, 1f)
    }

    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun aSidePlankRowTucksItsRightAndTimerAt320AndDoubleText() = sidePlankRowTucks(2f)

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

    private fun screenRight() = rule.onNode(isRoot()).fetchSemanticsNode().boundsInRoot.right
}
