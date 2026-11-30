@file:OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)

package dev.gzclp.tracker.ui

import android.provider.Settings
import androidx.activity.BackEventCompat
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.DpRect
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** A library row's page grows out of the row through the real [BackStack], and shrinks back into it; every other push still slides. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ZoomTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val stage = ZoomStage()

    @Test fun thePageStartsOnTheTappedRowAndEndsFillingTheScreen() {
        stage.show(rule)
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("row").performClick()
        stage.firstFrame(rule, "page")
        near(ROW_AT, stage.frame(rule), 2f)
        rule.mainClock.advanceTimeBy(100)
        stage.between(rule)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        near(WHOLE, stage.frame(rule), 0.5f)
        rule.onNodeWithTag("tabs").assertDoesNotExist()
    }

    @Test fun backShrinksThePageIntoItsRow() {
        stage.open(rule)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = null }
        stage.firstFrame(rule, "tabs")
        near(WHOLE, stage.frame(rule), 2f)
        rule.mainClock.advanceTimeBy(100)
        stage.between(rule)
        // Nearly home it is still there, on the row, before it goes.
        rule.mainClock.advanceTimeBy(150)
        val late = stage.frame(rule)
        assertTrue("$late is not nearly on the row", late.top.value < ROW_AT.top.value + 8 && late.top.value > ROW_AT.top.value - 60)
        stage.shrinksUntilGone(rule)
    }

    @Test fun aBackSwipeShrinksItWithTheFingerAndACancelPutsItBack() {
        stage.open(rule)
        val back = rule.activity.onBackPressedDispatcher
        rule.runOnIdle { back.dispatchOnBackStarted(BackEventCompat(0f, 400f, 0f, BackEventCompat.EDGE_LEFT)) }
        for (f in listOf(0.25f, 0.5f)) {
            rule.runOnIdle { back.dispatchOnBackProgressed(BackEventCompat(0f, 400f, f, BackEventCompat.EDGE_LEFT)) }
            rule.waitForIdle()
            // Linear in the finger: a quarter of the way is a quarter of the way to the row.
            near(lerp(WHOLE, ROW_AT, f), stage.frame(rule), 3f)
        }
        rule.runOnIdle { back.dispatchOnBackCancelled() }
        rule.waitForIdle()
        near(WHOLE, stage.frame(rule), 0.5f)
        rule.onNodeWithTag("tabs").assertDoesNotExist()
        assertEquals("page", stage.route)
    }

    @Test fun lettingGoOfASwipeShrinksItEveryFrameUntilItIsGone() {
        stage.open(rule)
        val back = rule.activity.onBackPressedDispatcher
        rule.runOnIdle { back.dispatchOnBackStarted(BackEventCompat(0f, 400f, 0f, BackEventCompat.EDGE_LEFT)) }
        rule.runOnIdle { back.dispatchOnBackProgressed(BackEventCompat(0f, 400f, 0.6f, BackEventCompat.EDGE_LEFT)) }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { back.onBackPressed() }
        stage.shrinksUntilGone(rule)
    }

    @Test fun aRowThatIsGoneByThenHasThePageShrinkTowardTheMiddle() {
        stage.open(rule)
        stage.rowThere = false
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = null }
        stage.firstFrame(rule, "tabs")
        rule.mainClock.advanceTimeBy(150)
        val f = stage.frame(rule)
        // Smaller, and about the middle of the screen.
        assertTrue("$f did not shrink", f.width.value < WHOLE.width.value - 8 && f.width.value > WHOLE.width.value * 0.8f)
        assertEquals(WHOLE.left.value + WHOLE.width.value / 2, (f.left.value + f.right.value) / 2, 1f)
        assertEquals(WHOLE.height.value / 2, (f.top.value + f.bottom.value) / 2, 1f)
    }

    @Test fun aPushNoRowArmedStillSlides() {
        stage.show(rule)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = "page" }
        stage.firstFrame(rule, "page")
        rule.mainClock.advanceTimeBy(100)
        val f = stage.frame(rule)
        // Cut at the screen's edge as it slides in, but full height and unscaled.
        assertEquals(WHOLE.right.value, f.right.value, 0.5f)
        assertEquals(0f, f.top.value, 0.5f)
        assertEquals(WHOLE.bottom.value, f.bottom.value, 0.5f)
        assertTrue("$f is not sliding in from the side", f.left.value > 20f)
    }

    @Test fun aPageAboveTheZoomedOneSlidesAndSoDoesItsWayBack() {
        stage.open(rule)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = "deeper" }
        stage.firstFrame(rule, "deeper")
        rule.mainClock.advanceTimeBy(100)
        assertTrue(stage.frame(rule, "deeper").left.value > 20f)
        // The zoomed page under it holds its full frame.
        near(WHOLE, stage.frame(rule), 0.5f)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = "page" }
        stage.firstFrame(rule, "page")
        rule.mainClock.advanceTimeBy(100)
        near(WHOLE, stage.frame(rule), 0.5f)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        // And from there, back to the tabs, it still shrinks into its row.
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = null }
        stage.firstFrame(rule, "tabs")
        rule.mainClock.advanceTimeBy(100)
        stage.between(rule)
    }

    @Test fun thePagePushedAgainWithoutItsRowSlides() {
        stage.open(rule)
        rule.runOnIdle { stage.route = null }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        // The same page from somewhere else, History say: no row armed it.
        rule.runOnIdle { stage.route = "page" }
        stage.firstFrame(rule, "page")
        rule.mainClock.advanceTimeBy(100)
        assertTrue(stage.frame(rule).left.value > 20f)
    }
}

/** With Remove animations on, the page simply appears, and simply goes, a swipe included. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ZoomStillTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>(effectContext = object : MotionDurationScale { override val scaleFactor = 0f })
    private val stage = ZoomStage()

    @Test fun itSimplyAppearsAndSimplyGoes() {
        Settings.Global.putFloat(rule.activity.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 0f)
        stage.show(rule)
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("row").performClick()
        stage.firstFrame(rule, "page")
        near(WHOLE, stage.frame(rule), 0.5f)
        assertTrue(rule.framesUntilGone("tabs") <= FRAMES)
        rule.runOnIdle { stage.route = null }
        assertTrue(rule.framesUntilGone("page") <= FRAMES)
    }

    @Test fun aSwipeHoldsItStillUntilItGoes() {
        Settings.Global.putFloat(rule.activity.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 0f)
        stage.open(rule)
        val back = rule.activity.onBackPressedDispatcher
        rule.runOnIdle { back.dispatchOnBackStarted(BackEventCompat(0f, 400f, 0f, BackEventCompat.EDGE_LEFT)) }
        rule.runOnIdle { back.dispatchOnBackProgressed(BackEventCompat(0f, 400f, 0.5f, BackEventCompat.EDGE_LEFT)) }
        rule.waitForIdle()
        near(WHOLE, stage.frame(rule), 0.5f)
        rule.runOnIdle { back.onBackPressed() }
        rule.waitForIdle()
        rule.onNodeWithTag("page").assertDoesNotExist()
        rule.onNodeWithTag("tabs").assertExists()
    }
}

/** A transition with no time to run still takes a frame to recompose, one to start and one to end, as a slide's does. */
private const val FRAMES = 3

/** How many frames [tag] stays on screen for. */
private fun AndroidComposeTestRule<*, *>.framesUntilGone(tag: String): Int {
    var n = 0
    while (onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() && n < 30) { mainClock.advanceTimeByFrame(); n++ }
    return n
}

private val WHOLE = DpRect(0.dp, 0.dp, 411.dp, 891.dp)
/** The row's place: a full-width library row, a third of the way down. */
private val ROW_AT = DpRect(16.dp, 300.dp, 395.dp, 372.dp)

private fun lerp(a: DpRect, b: DpRect, f: Float) = DpRect(
    androidx.compose.ui.unit.lerp(a.left, b.left, f), androidx.compose.ui.unit.lerp(a.top, b.top, f),
    androidx.compose.ui.unit.lerp(a.right, b.right, f), androidx.compose.ui.unit.lerp(a.bottom, b.bottom, f),
)

/** Left, top and width only: the frame's height is a clip, which bounds do not show; [zoomFrame]'s own test holds it. */
private fun near(want: DpRect, got: DpRect, tol: Float) {
    for ((w, g) in listOf(want.left to got.left, want.top to got.top, want.width to got.width))
        assertEquals("$got is not $want", w.value, g.value, tol)
}

/** The tabs with one zoomable row, the page it opens, and a page above that, through the app's [BackStack]. */
private class ZoomStage {
    var route by mutableStateOf<String?>(null)
    var rowThere by mutableStateOf(true)

    fun show(rule: AndroidComposeTestRule<*, *>) = rule.setContent {
        BackStack(route, { when (it) { null -> 0; "page" -> 1; else -> 2 } }, { route != null }, { if (route == "deeper") "page" else null }, {
            route = if (route == "deeper") "page" else null
        }) { r ->
            when (r) {
                null -> Box(Modifier.fillMaxSize().background(Color.White).testTag("tabs")) {
                    val zoom = LocalZoom.current
                    if (rowThere) Box(
                        Modifier.offset(ROW_AT.left, ROW_AT.top).zoomSource("x").size(ROW_AT.width, ROW_AT.height).testTag("row")
                            .clickable { zoom?.arm("x"); route = "page" },
                    )
                }
                else -> Box(Modifier.fillMaxSize().background(Color.Gray).testTag(r))
            }
        }
    }

    fun open(rule: AndroidComposeTestRule<*, *>) {
        show(rule)
        rule.onNodeWithTag("row").performClick()
        rule.waitForIdle()
        near(WHOLE, frame(rule), 0.5f)
    }

    fun firstFrame(rule: AndroidComposeTestRule<*, *>, tag: String) {
        repeat(10) {
            if (rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()) return
            rule.mainClock.advanceTimeByFrame()
        }
        error("$tag never appeared")
    }

    /** Steps the paused clock until the page is gone, failing if any frame on the way is larger than the one before. */
    fun shrinksUntilGone(rule: AndroidComposeTestRule<*, *>) {
        var last = frame(rule).width.value
        repeat(60) {
            rule.mainClock.advanceTimeByFrame()
            if (rule.onAllNodesWithTag("page").fetchSemanticsNodes().isEmpty()) return
            // Its last frame on screen once drew the whole page again.
            val w = frame(rule).width.value
            assertTrue("grew from $last to $w", w <= last + 0.5f)
            last = w
        }
        error("the page never went")
    }

    fun frame(rule: AndroidComposeTestRule<*, *>, tag: String = "page") = rule.onNodeWithTag(tag).getBoundsInRoot().let { DpRect(it.left, it.top, it.right, it.bottom) }

    /** Mid-flight: past the row on every side, short of the whole screen. */
    fun between(rule: AndroidComposeTestRule<*, *>) {
        val f = frame(rule)
        assertTrue("$f is not past the row", f.left.value < ROW_AT.left.value - 2 && f.top.value < ROW_AT.top.value - 20)
        assertTrue("$f is not short of the screen", f.left.value > 1f && f.top.value > 10f)
    }
}

