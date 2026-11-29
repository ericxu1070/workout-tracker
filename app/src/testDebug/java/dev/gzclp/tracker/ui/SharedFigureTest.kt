@file:OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)

package dev.gzclp.tracker.ui

import androidx.activity.BackEventCompat
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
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
import androidx.compose.ui.unit.DpRect
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** A row's figure grows into the pushed page's figure across the real [BackStack], and shrinks back on the way out. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SharedFigureTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val stage = Stage()

    @Test fun theFigureStartsOnItsRowAndEndsInThePageCorner() {
        stage.show(rule)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = "page" }
        stage.firstFrame(rule, "page")
        near(ROW, stage.bounds(rule, "page"), 8f)
        rule.mainClock.advanceTimeBy(150)
        between(stage.bounds(rule, "page"))
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        near(PAGE, stage.bounds(rule, "page"), 0.5f)
    }

    @Test fun goingBackShrinksItToTheRow() {
        stage.route = "page"
        stage.show(rule)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = null }
        stage.firstFrame(rule, "row")
        near(PAGE, stage.bounds(rule, "row"), 8f)
        rule.mainClock.advanceTimeBy(150)
        between(stage.bounds(rule, "row"))
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        near(ROW, stage.bounds(rule, "row"), 0.5f)
    }

    @Test fun aBackSwipeCarriesTheFigurePartWayAndACancelPutsItBack() {
        stage.route = "page"
        stage.show(rule)
        val back = rule.activity.onBackPressedDispatcher
        rule.runOnIdle { back.dispatchOnBackStarted(BackEventCompat(0f, 400f, 0f, BackEventCompat.EDGE_LEFT)) }
        rule.runOnIdle { back.dispatchOnBackProgressed(BackEventCompat(0f, 400f, 0.5f, BackEventCompat.EDGE_LEFT)) }
        rule.waitForIdle()
        between(stage.bounds(rule, "row"))
        rule.runOnIdle { back.dispatchOnBackCancelled() }
        rule.waitForIdle()
        near(PAGE, stage.bounds(rule, "page"), 0.5f)
        rule.onNodeWithTag("row").assertDoesNotExist()
        assertEquals("page", stage.route)
    }

    @Test fun aKeptTabOutOfSightDoesNotFly() {
        stage.shown = false
        stage.show(rule)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = "page" }
        stage.firstFrame(rule, "page")
        rule.mainClock.advanceTimeBy(150)
        // No match on the tab's side: midway the page's figure is already its own size in its own corner (the page itself slides in).
        val b = stage.bounds(rule, "page")
        assertEquals(PAGE.top.value, b.top.value, 2f)
        assertEquals(PAGE.width.value, b.width.value, 2f)
    }

    private fun between(b: DpRect) {
        assertTrue("$b is not past the row", b.width.value > ROW.width.value + 4)
        assertTrue("$b is not short of the page", b.width.value < PAGE.width.value - 4)
        assertTrue("$b is not between them", b.top.value < ROW.top.value - 20 && b.top.value > PAGE.top.value + 20)
    }
}

/** With Remove animations on, the page opens with its figure already in the corner. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SharedFigureStillTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>(effectContext = object : MotionDurationScale { override val scaleFactor = 0f })
    private val stage = Stage()

    @Test fun itSimplyOpens() {
        stage.show(rule)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { stage.route = "page" }
        stage.firstFrame(rule, "page")
        near(PAGE, stage.bounds(rule, "page"), 0.5f)
        rule.mainClock.advanceTimeByFrame()
        rule.mainClock.advanceTimeByFrame()
        rule.onNodeWithTag("row").assertDoesNotExist()
    }
}

private val ROW = DpRect(16.dp, 500.dp, 64.dp, 548.dp)
private val PAGE = DpRect(300.dp, 60.dp, 396.dp, 156.dp)

private fun near(want: DpRect, got: DpRect, tol: Float) {
    for ((w, g) in listOf(want.left to got.left, want.top to got.top, want.right to got.right, want.bottom to got.bottom))
        assertEquals("$got is not $want", w.value, g.value, tol)
}

/** A tab with one row's figure and a pushed page with the same figure in its corner, through the app's [BackStack]. */
private class Stage {
    var route by mutableStateOf<String?>(null)
    var shown by mutableStateOf(true)

    fun show(rule: AndroidComposeTestRule<*, *>) = rule.setContent {
        BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
            Box(Modifier.fillMaxSize().background(Color.White)) {
                if (r == null) androidx.compose.runtime.CompositionLocalProvider(LocalTabShown provides androidx.compose.runtime.rememberUpdatedState(shown)) {
                    Box(Modifier.offset(ROW.left, ROW.top).sharedFigure("x").size(ROW.width).testTag("row"))
                }
                else Box(Modifier.offset(PAGE.left, PAGE.top).sharedFigure("x").size(PAGE.width).testTag("page"))
            }
        }
    }

    /** Steps the paused clock until [tag] is on screen: the frame a transition starts drawing. */
    fun firstFrame(rule: AndroidComposeTestRule<*, *>, tag: String) {
        repeat(10) {
            if (rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()) return
            rule.mainClock.advanceTimeByFrame()
        }
        error("$tag never appeared")
    }

    fun bounds(rule: AndroidComposeTestRule<*, *>, tag: String) = rule.onNodeWithTag(tag).getBoundsInRoot().let { DpRect(it.left, it.top, it.right, it.bottom) }
}
