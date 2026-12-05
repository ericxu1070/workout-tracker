package dev.gzclp.tracker.ui

import androidx.compose.ui.test.onRoot
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.foundation.background
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.hasAnyChild
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasScrollToNodeAction
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.epley
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.OffsetDateTime

/** The exercise pages of design audit 4: a lift's row names the set its number comes from, empty views, the 3D viewer. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ExerciseAuditTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val t0 = OffsetDateTime.parse("2026-11-12T18:00:00-08:00")
    private fun AppState.at(t: OffsetDateTime, build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, t, e)) }

    private var view: android.view.View? = null

    /** The screen drawn to a bitmap, as CardioPageTest reads it: captureToImage never settles under Robolectric here. */
    private fun pixels(): PixelMap = rule.runOnIdle {
        val v = view!!
        val b = android.graphics.Bitmap.createBitmap(v.width, v.height, android.graphics.Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) }
        PixelMap(IntArray(b.width * b.height).also { b.getPixels(it, 0, b.width, 0, 0, b.width, b.height) }, b.width, b.height, 0, b.width)
    }

    /** Squats on Nov 12 (245 × 6) and a light day on Nov 25 (180 × 10), as quick logs, with no weigh-in. */
    private fun squats(): AppState {
        var s = AppState().at(t0) { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        s = s.at(t0) { Commands.quickLog(it, "Squat", 3, 6, 245, t0) }
        val light = t0.plusDays(13)
        return s.at(light) { Commands.quickLog(it, "Squat", 3, 10, 180, light) }
    }

    /** After a light day, the row's number is still the best of the window, and its label names that set and its day, not the light one. */
    @Test fun aLiftRowNamesTheSetItsNumberComesFrom() {
        val s = squats()
        rule.setContent { GzTheme(Palettes.light) { TabFrame(Tab.Exercises, {}) { ExercisesScreen(s, {}, {}, {}, today = t0.plusDays(13).toLocalDate()) } } }
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Squat"))
        rule.onNodeWithText("Best ${Fmt.lb(245)} × 6, ${Fmt.shortDate(t0)}", useUnmergedTree = true).assertExists()
        rule.onNodeWithText(Fmt.lb(epley(245, 6)), useUnmergedTree = true).assertExists()
        assertEquals(0, rule.onAllNodes(hasText("${Fmt.lb(180)} × 10", substring = true), useUnmergedTree = true).fetchSemanticsNodes().size)
    }

    /** Two sessions that share a start time, the lighter found first: the row still names the set its number comes from. */
    @Test fun sessionsThatShareAStartTimeStillNameTheBestSet() {
        var s = AppState().at(t0) { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        s = s.at(t0) { Commands.quickLog(it, "Squat", 3, 10, 180, t0) }
        s = s.at(t0) { Commands.quickLog(it, "Squat", 3, 6, 245, t0) }
        rule.setContent { GzTheme(Palettes.light) { TabFrame(Tab.Exercises, {}) { ExercisesScreen(s, {}, {}, {}, today = t0.toLocalDate()) } } }
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Squat"))
        rule.onNodeWithText("Best ${Fmt.lb(245)} × 6, ${Fmt.shortDate(t0)}", useUnmergedTree = true).assertExists()
    }

    /**
     * With no weigh-in, [view] says [why] it is empty, and its Log weight is drawn plain, not as a second filled button under
     * Quick log: the pill's fill, sampled beside its icon, is not the accent.
     */
    private fun emptyView(view: Int, why: String) {
        val s = squats()
        val p = Palettes.light
        rule.mainClock.autoAdvance = false
        rule.setContent { this.view = androidx.compose.ui.platform.LocalView.current; GzTheme(p) { ExerciseScreen(s, "squat", {}, {}, today = t0.plusDays(13).toLocalDate(), initialView = view) } }
        rule.mainClock.advanceTimeBy(1000)
        rule.onNodeWithText(why).assertExists()
        val pill = rule.onNode(hasClickAction() and hasAnyChild(hasText("Log weight")), useUnmergedTree = true).performScrollTo().fetchSemanticsNode().boundsInRoot
        val fill = pixels()[(pill.left + pill.width / 12).toInt(), pill.center.y.toInt()]
        assertTrue("Log weight is filled with the accent", fill.toArgb() != p.accent.toArgb())
    }

    @Test fun anEmptyPerBodyWeightViewSaysWhy() = emptyView(1, "Log your body weight to see this lift per body weight.")
    @Test fun anEmptyPercentileViewSaysWhy() = emptyView(2, "Log your body weight to see percentiles.")

    /** The view switch names its middle view in words. */
    @Test fun theMiddleViewIsPerBodyWeight() {
        val s = squats()
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(s, "squat", {}, {}, today = t0.plusDays(13).toLocalDate()) } }
        rule.onNodeWithText("Per body weight").assertExists()
    }

    /** The 3D viewer closes with Close. */
    @Test fun theViewerClosesWithClose() {
        val s = squats()
        rule.mainClock.autoAdvance = false
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(s, "squat", {}, {}, today = t0.plusDays(13).toLocalDate()) } }
        rule.mainClock.advanceTimeBy(500)
        rule.onNodeWithContentDescription("Show Squat in 3D").performClick()
        rule.mainClock.advanceTimeBy(1000)
        rule.onNodeWithText("Close").assertExists()
        assertEquals(0, rule.onAllNodes(hasText("Done")).fetchSemanticsNodes().size)
    }

    /** The key draws Helps as an unshaded swatch in an accent ring, not a second shade of the accent beside Trains. */
    @Test fun helpsIsAnOutlinedSwatch() {
        val p = Palettes.light
        rule.setContent { view = androidx.compose.ui.platform.LocalView.current; GzTheme(p) { androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.background(p.bg)) { TargetKey() } } }
        val helps = rule.onNodeWithText("Helps").fetchSemanticsNode().boundsInRoot
        val img = pixels()
        val d = rule.density.density
        val right = helps.left - Space.xs.value * d
        val y = helps.center.y.toInt()
        assertEquals("the swatch's middle is unshaded", p.muscle.toArgb(), img[(right - 5 * d).toInt(), y].toArgb())
        val ring = img[(right - 10 * d + 0.75f * d).toInt(), y]
        fun far(a: androidx.compose.ui.graphics.Color, b: androidx.compose.ui.graphics.Color) = listOf(a.red - b.red, a.green - b.green, a.blue - b.blue).sumOf { (it * it).toDouble() }
        assertTrue("the swatch's edge is the accent: $ring", far(ring, p.accent) < far(ring, p.muscle))
    }

    /** The page's name is whole on one line above the figure, not broken into "Bench / press" beside it. */
    @Test fun theNameSitsWholeAboveTheFigure() {
        rule.mainClock.autoAdvance = false
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(Demo.state.copy(active = null), "bench", {}, {}, today = Demo.today) } }
        rule.mainClock.advanceTimeBy(500)
        val title = rule.onNode(androidx.compose.ui.test.isHeading() and hasText("Bench press"), useUnmergedTree = true)
        val layout = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
        title.performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.GetTextLayoutResult) { it(layout) }
        assertEquals("lines", 1, layout.single().lineCount)
        val figure = rule.onNodeWithContentDescription("Show Bench press in 3D").fetchSemanticsNode().boundsInRoot
        assertTrue("the name is above the figure", title.fetchSemanticsNode().boundsInRoot.bottom <= figure.top)
    }

    /** In Liquid Glass the floating tab bar covers the filter sheet's foot, so its last choice scrolls to rest above the bar. */
    @Test fun theFilterSheetsLastChoiceClearsTheTabBar() {
        rule.setContent { GzTheme(Palettes.glass) { TabFrame(Tab.Exercises, {}) { ExercisesScreen(Demo.state.copy(active = null), {}, {}, {}, today = Demo.today) } } }
        rule.onNodeWithContentDescription("Muscle: All muscles").performClick()
        val tab = androidx.compose.ui.test.SemanticsMatcher.expectValue(androidx.compose.ui.semantics.SemanticsProperties.Role, androidx.compose.ui.semantics.Role.Tab)
        val row = androidx.compose.ui.test.SemanticsMatcher.keyIsDefined(androidx.compose.ui.semantics.SemanticsProperties.Selected) and !tab
        val rows = rule.onAllNodes(row)
        val last = rows[rows.fetchSemanticsNodes().size - 1].performScrollTo().fetchSemanticsNode().boundsInRoot
        val bar = rule.onAllNodes(tab).fetchSemanticsNodes().minOf { it.boundsInRoot.top }
        assertTrue("the last choice ($last) ends under the tab bar's top ($bar)", last.bottom <= bar)
    }
}
