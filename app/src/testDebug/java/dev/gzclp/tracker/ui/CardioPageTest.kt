package dev.gzclp.tracker.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.mondayOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The Cardio page and a running session, on the demo half-year. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class CardioPageTest {
    @get:Rule val rule = createComposeRule()
    private var view: android.view.View? = null
    /** The screen drawn to a bitmap, as [SheetAndWaterUiTest] reads the cup: captureToImage never settles under Robolectric here. */
    private fun screen(): android.graphics.Bitmap = rule.runOnIdle {
        val v = view!!
        android.graphics.Bitmap.createBitmap(v.width, v.height, android.graphics.Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) }
    }
    private val p = Palettes.dark
    private val idle = Demo.state.copy(active = null)
    private val today = Demo.today

    private fun dist(a: Color, b: Color) = (a.red - b.red) * (a.red - b.red) + (a.green - b.green) * (a.green - b.green) + (a.blue - b.blue) * (a.blue - b.blue)

    /** During a lift the bottom bar's button goes back to the workout instead of sitting dead. */
    @Test fun midLiftTheButtonGoesBackToTheWorkout() {
        var back = 0
        rule.setContent { GzTheme(p) { CardioScreen(idle, today, 180, {}, {}, {}, {}, lifting = true, onLifting = { back++ }) } }
        rule.onNodeWithText("Back to workout").assertIsEnabled().performClick()
        assertEquals(1, back)
    }

    @Test fun anEmptyPageSaysWhatToDo() {
        rule.setContent { GzTheme(p) { CardioScreen(idle.copy(cardio = emptyMap()), today, 150, {}, {}, {}, {}) } }
        rule.onNodeWithText("Log your first session to see your weeks add up.").assertExists()
    }

    /** The empty body weight page says how to start its trend; the bottom bar's Log weight stays the only button. */
    @Test fun anEmptyBodyWeightPageSaysWhatToDo() {
        rule.setContent { GzTheme(p) { BodyWeightScreen(idle.copy(bodyWeights = emptyMap()), today, {}, {}, {}) } }
        rule.onNodeWithText("Log your first weigh-in to see your trend.").assertExists()
    }

    /** The four weeks' bars carry the goal, and a week with no cardio still shows a sliver of a bar. */
    @Test fun theBarsShowTheGoalAndAnEmptyWeek() {
        val week = mondayOf(today)
        val quiet = idle.copy(cardio = idle.cardio.filterValues { mondayOf(it.startedAt.toLocalDate()) != week })
        rule.setContent { view = androidx.compose.ui.platform.LocalView.current; GzTheme(p) { CardioScreen(quiet, today, 180, {}, {}, {}, {}) } }
        val chart = rule.onNodeWithContentDescription("Cardio per week", substring = true)
        chart.assertExists()
        rule.onNodeWithContentDescription("goal 3 hr", substring = true).assertExists()
        val b = chart.fetchSemanticsNode().boundsInRoot
        val (axis, gutter) = with(rule.density) { 24.dp.toPx() to 48.dp.toPx() }
        val x = b.left + gutter + (b.width - gutter) / 4 * 3.5f
        val px = Color(screen().getPixel(x.toInt(), (b.bottom - axis - with(rule.density) { 1.5.dp.toPx() }).toInt()))
        assertTrue("this week's floor at $px", dist(px, p.accent) < dist(px, p.bg))
    }

    /** Discard reads as a delete: a red label, as the confirm sheet it opens. */
    @Test fun discardIsRed() {
        val start = Demo.now.minusMinutes(41)
        val run = Commands.startCardio(idle, Activities.of("running")!!, start).fold(idle) { s, e -> s.apply(Entry(s.lastSeq + 1, start, e)) }.cardioActive!!
        rule.setContent { view = androidx.compose.ui.platform.LocalView.current; GzTheme(p) { CardioRunScreen(run, Demo.now, {}, {}, {}) } }
        val b = rule.onNodeWithText("Discard cardio").fetchSemanticsNode().boundsInRoot
        val img = screen()
        val red = (b.left.toInt() until b.right.toInt()).any { x -> (b.top.toInt() until b.bottom.toInt()).any { y -> dist(Color(img.getPixel(x, y)), p.red) < 0.02f } }
        assertTrue(red)
    }
}
