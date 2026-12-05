package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.isSelected
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.OffsetDateTime

/** The workout screens and sheets fixed after the design audit (issue 142), checked as a user sees them. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class WorkoutAuditTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private val now = OffsetDateTime.parse("2026-11-27T18:48:00-08:00")
    private val p = Palettes.dark

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    /** GZCLP set up, every exercise of the first day given a starting weight. */
    private fun started(): AppState {
        var s = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        while (true) {
            val missing = Commands.missingWeight(s) ?: return s
            s = s.then { Commands.startingWeight(it, missing, 50) }
        }
    }

    private fun clickLabel(label: String) = SemanticsMatcher("click label $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }
    private fun widthDp(label: String) = rule.onNode(clickLabel(label)).fetchSemanticsNode().boundsInRoot.width / rule.density.density
    /** Drawn straight from the view, as [StepPillTest] reads it. */
    private fun frame(): Bitmap {
        rule.waitForIdle()
        val v = rule.activity.window.decorView
        return Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { rule.runOnUiThread { v.draw(android.graphics.Canvas(it)) } }
    }
    private fun px(dp: Float) = (dp * rule.density.density).toInt()

    @After fun reset() {
        OpenSessionManager.reset()
        RuntimeEnvironment.setFontScale(1f)
    }

    @Test fun anOpenSessionShowsTheRestTimerAndSkipsIt() {
        val state = started().then { Commands.startOpen(it, now) }
        OpenSessionManager.start(fromToday = true, state) {}
        var rest by mutableStateOf<RestUi?>(RestUi(60, 90, "Rest after squat set 1"))
        rule.setContent { GzTheme(p) { OpenSessionScreen(state, now, { _, _, _, _, _ -> }, { _, _ -> }, {}, rest, onSkipRest = { rest = null }) } }
        rule.onNodeWithText("Rest after squat set 1").assertExists()
        rule.onAllNodesWithText("Finish session").assertCountEquals(0)
        rule.onNodeWithText("Skip rest").performClick()
        rule.onNodeWithText("Finish session").assertExists()
    }

    private fun workout() {
        val state = started().then { Commands.start(it, now) }
        rule.setContent { GzTheme(p) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) } }
    }

    @Test fun aWidePhoneShowsTheRpeFieldInTheRow() {
        workout()
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(1)
        rule.onAllNodesWithContentDescription("Add RPE for Squat").assertCountEquals(0)
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
    }

    /** At 320dp the row was 40dp short and squeezed the check; RPE now waits behind Add RPE and the check keeps its size. */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun aSmallPhoneKeepsTheCheckWholeAndTucksRpe() {
        workout()
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(0)
        rule.onNodeWithContentDescription("Add RPE for Squat").performClick()
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(1)
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
        rule.onNodeWithContentDescription("Hide RPE for Squat").performClick()
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(0)
    }

    @Test fun largeTextKeepsTheCheckWholeAndTucksRpe() {
        RuntimeEnvironment.setFontScale(2f)
        workout()
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(0)
        rule.onAllNodesWithContentDescription("Add RPE for Squat").assertCountEquals(1)
    }

    /** The current set's highlight stops 8dp short of the screen's edge, not 4dp. */
    @Test fun theCurrentSetsHighlightStopsShortOfTheEdge() {
        workout()
        rule.waitForIdle()
        val y = rule.onNode(isSelected()).fetchSemanticsNode().boundsInRoot.center.y.toInt()
        val img = frame()
        assertEquals("pill under 8dp from the edge", p.bg.toArgb(), img.getPixel(px(6f), y))
        assertNotEquals("no pill at 10dp", p.bg.toArgb(), img.getPixel(px(10f), y))
    }

    /** The brightest red channel inside [r] of [img]: a name drawn in fg reads near 245 in Dark, one in fg2 near 161. */
    private fun brightest(img: Bitmap, r: Rect): Int {
        var max = 0
        for (x in r.left.toInt() until r.right.toInt()) for (y in r.top.toInt() until r.bottom.toInt()) max = maxOf(max, android.graphics.Color.red(img.getPixel(x, y)))
        return max
    }

    @Test fun topSetsStillToDoReadAsPrimary() {
        var state = started().then { Commands.startTop(it, now) }
        val first = state.sessionExercises().first()
        state = state.then { Commands.logSet(it, first, 1, first.scheme.reps, first.weight!!, now, emptyMap(), sets = first.scheme.sets) }
        val todo = state.sessionExercises()[2]
        rule.setContent { GzTheme(p) { TopSetsScreen(state, { _, _, _, _ -> }, {}, {}) } }
        val img = frame()
        val done = brightest(img, rule.onNodeWithText(first.name).fetchSemanticsNode().boundsInRoot)
        val waiting = brightest(img, rule.onNodeWithText(todo.name).fetchSemanticsNode().boundsInRoot)
        assertTrue("${todo.name}, still to do, reads dim: $waiting", waiting > 220)
        assertTrue("${first.name}, done, reads as primary: $done", done < 190)
    }

    /** On a flat sheet a group's rows sit on a fill of their own, not on the sheet's color with hairlines ending at nothing. */
    @Test fun aGroupOnAFlatSheetHasAFill() {
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.NewSplit(), started(), {}, {}, {}) } } } }
        val row = rule.onNodeWithText("Bro split").fetchSemanticsNode().boundsInRoot
        val img = frame()
        val y = row.center.y.toInt()
        assertNotEquals(img.getPixel(px(8f), y), img.getPixel(row.left.toInt() + px(8f), y))
    }

    /** A disabled pill on a flat sheet keeps a visible fill, so Add day reads as a button waiting for a name. */
    @Test fun aDisabledPillOnAFlatSheetHasAFill() {
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.SplitName("x", null, "", add = true), started(), {}, {}, {}) } } } }
        val pill = rule.onAllNodesWithText("Add day").fetchSemanticsNodes().maxBy { it.boundsInRoot.top }.boundsInRoot
        val img = frame()
        val y = pill.center.y.toInt()
        assertNotEquals(img.getPixel(px(8f), y), img.getPixel(pill.left.toInt() + px(12f), y))
    }
}
