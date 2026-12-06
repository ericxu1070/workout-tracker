package dev.gzclp.tracker.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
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

/** Where a one-sided move's L and R fields sit: R under L on the same edges, and the reps header over L, at 411 dp and at 320 dp with 200% text. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class OneSidedLayoutTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    private val now = OffsetDateTime.parse("2026-12-06T09:30:00-08:00")

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    /** A split whose next day is pistol squats alone, with its weights set. */
    private fun pistolSplit(): AppState {
        var s = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
            .then { Commands.logBodyWeight(it, null, now.minusDays(1), 180.0) }
            .then { Commands.copySplit(it, "full_body", "Legs") }
        val split = s.customPrograms.keys.single()
        s = s.then { Commands.chooseProgram(it, split) }
        val day = s.nextDay
        for (slot in day.slots) s = s.then { Commands.removeSplitExercise(it, split, day.id, slot.ex) }
        s = s.then { Commands.addSplitExercise(it, split, day.id, "Pistol squat") }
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

    private fun screenRight() = rule.onNode(isRoot()).fetchSemanticsNode().boundsInRoot.right
}
