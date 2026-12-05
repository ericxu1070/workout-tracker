package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.geometry.Offset
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.WaterLogged
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate
import androidx.compose.foundation.background
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.test.onNodeWithContentDescription
import org.robolectric.annotation.GraphicsMode

/** Debug-only: the Compose test activity comes from ui-test-manifest, a debug dependency. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SheetAndWaterUiTest {
    @get:Rule val rule = createComposeRule()

    private fun sheet(onDismiss: () -> Unit) = rule.setContent {
        Box(Modifier.fillMaxSize()) { Sheet(true, onDismiss) { Txt("Log weight", Type.title3); Txt("Body", Type.body) } }
    }

    @Test fun swipingASheetDownClosesIt() {
        var closed = 0
        sheet { closed++ }
        rule.onNodeWithText("Log weight").performTouchInput { swipeDown(startY = top, endY = top + 600f) }
        rule.waitForIdle()
        assertEquals(1, closed)
    }

    @Test fun aShortSlowDragLeavesTheSheetOpen() {
        var closed = 0
        sheet { closed++ }
        // Past the touch slop, short of a quarter of the sheet, and slow.
        rule.onNodeWithText("Log weight").performTouchInput { swipeDown(startY = top, endY = top + 60f, durationMillis = 800) }
        rule.waitForIdle()
        assertEquals(0, closed)
    }

    /** A tall sheet, so a third of it is a long pull. */
    private fun tallSheet(onDismiss: () -> Unit) = rule.setContent {
        Box(Modifier.fillMaxSize()) { Sheet(true, onDismiss) { Txt("Log weight", Type.title3); Spacer(Modifier.height(400.dp)) } }
    }

    /** A slow pull a third of the way down, let go without a flick, springs back: only where the release would carry it counts. */
    @Test fun aSlowThirdPullLeavesTheSheetOpen() {
        var closed = 0
        tallSheet { closed++ }
        val title = rule.onNodeWithText("Log weight")
        val third = (rule.onRoot().getBoundsInRoot().bottom - title.getBoundsInRoot().top).value * rule.density.density / 3
        title.performTouchInput { swipeDown(startY = top, endY = top + third, durationMillis = 1500) }
        rule.waitForIdle()
        assertEquals(0, closed)
    }

    /** Pulled up, the sheet moves against resistance instead of standing still, and comes back down when let go. */
    @Test fun aSheetPulledUpMovesAThirdAsFar() {
        tallSheet {}
        val title = rule.onNodeWithText("Log weight")
        val before = title.getBoundsInRoot().top
        title.performTouchInput { down(center); moveBy(Offset(0f, -60f), 100); moveBy(Offset(0f, -300f), 100) }
        val moved = (before - title.getBoundsInRoot().top).value * rule.density.density
        // 360 px of finger, less the touch slop, at a third.
        assertTrue("moved $moved", moved in 90f..125f)
        title.performTouchInput { up() }
        rule.waitForIdle()
        assertEquals(before.value, title.getBoundsInRoot().top.value, 0.5f)
    }

    @Test fun theNewestDrinkHasAVisibleUndo() {
        val state = AppState(
            water = mapOf(
                "wt1" to WaterLogged("wt1", "2026-11-23T08:30:00-08:00", 250),
                "wt2" to WaterLogged("wt2", "2026-11-23T11:15:00-08:00", 500),
            ),
        )
        val cleared = mutableListOf<String>()
        rule.setContent { WaterScreen(state, LocalDate.parse("2026-11-23"), LocalDate.parse("2026-11-23"), { java.time.LocalTime.NOON }, onClearWater = { cleared += it }) }
        rule.onAllNodesWithText("Undo", substring = true).assertCountEquals(1)
        rule.onNodeWithText("Undo 500 ml").performClick()
        assertEquals(listOf("wt2"), cleared)
    }

    @Test fun paceShowsOnlyWhenThereIsOne() {
        var deficit by mutableStateOf<Int?>(null)
        rule.setContent { WaterDailyRing(500, 2500, deficitMl = deficit) }
        rule.onNodeWithContentDescription("Water today, 500 of 2,500 ml, 20 percent").assertExists()
        deficit = 0
        rule.onNodeWithContentDescription("Water today, 500 of 2,500 ml, 20 percent, on pace").assertExists()
        deficit = 1300
        rule.onNodeWithContentDescription("Water today, 500 of 2,500 ml, 20 percent, 1,300 ml behind pace").assertExists()
    }

    /** The screen names the day it is given against the today it is given, never the real clock's: a shot of Nov 30 says Today. */
    @Test fun waterNamesTheDayItIsGiven() {
        val today = LocalDate.parse("2025-03-10")
        var day by mutableStateOf(today)
        rule.setContent { WaterScreen(AppState(), day, today, { java.time.LocalTime.NOON }, pace = false) }
        rule.onNodeWithContentDescription("Water today", substring = true).assertExists()
        day = today.minusDays(1)
        rule.onNodeWithContentDescription("Water yesterday", substring = true).assertExists()
    }

    /** The ring reads as one progress line with thousands separated, not three loose texts. */
    @Test fun theRingReadsAsOneLine() {
        rule.setContent { WaterDailyRing(3050, 3000, deficitMl = null) }
        rule.onNodeWithContentDescription("Water today, 3,050 of 3,000 ml, 101 percent").assertExists()
        assertEquals("3,050 / 3,000 ml", ringAmount(3050, 3000))
    }

    /** The water page opens as every pushed page does: Back above its title. */
    @Test fun theWaterPageHasBackAboveItsTitle() {
        var back = 0
        rule.setContent { WaterScreen(AppState(), LocalDate.parse("2026-11-23"), LocalDate.parse("2026-11-23"), { java.time.LocalTime.NOON }, onBack = { back++ }, pace = false) }
        rule.onAllNodesWithText("Done").assertCountEquals(0)
        rule.onNodeWithContentDescription("Back").performClick()
        assertEquals(1, back)
    }

    /** The cup's box is as tall as the cup, so every vessel sits one group gap under the slider. */
    @Test fun theCupSitsOneGroupGapUnderTheSlider() {
        var ml by mutableStateOf(250)
        rule.setContent { key(ml) { WaterScreen(AppState(), LocalDate.parse("2026-11-23"), LocalDate.parse("2026-11-23"), { java.time.LocalTime.NOON }, cupSizeMl = ml, pace = false) } }
        for (size in listOf(250, 1000)) {
            ml = size
            rule.waitForIdle()
            val gap = rule.onNodeWithContentDescription("Log one cup").getBoundsInRoot().top - rule.onNodeWithContentDescription("Cup size slider").getBoundsInRoot().bottom
            assertEquals("$size ml", Space.xxl.value, gap.value, 1f)
        }
    }

    /** A dragged pour's amount shows in the row above the cup, never over the vessel. */
    @Test fun aDraggedPoursAmountSitsAboveTheCup() {
        rule.setContent { WaterScreen(AppState(), LocalDate.parse("2026-11-23"), LocalDate.parse("2026-11-23"), { java.time.LocalTime.NOON }, cupSizeMl = 1000, pace = false) }
        val cup = rule.onNodeWithContentDescription("Log one cup")
        cup.performTouchInput {
            down(Offset(centerX, bottom - 4f))
            moveTo(Offset(centerX, centerY))
        }
        val readout = rule.onNodeWithText("+ ", substring = true)
        assertTrue(readout.getBoundsInRoot().bottom <= cup.getBoundsInRoot().top)
        rule.onAllNodesWithText("Jug").assertCountEquals(0)
        cup.performTouchInput { up() }
        rule.onAllNodesWithText("+ ", substring = true).assertCountEquals(0)
    }

    /** Whether the cup shows water three quarters of the way down, read off [view]'s pixels in [p]. */
    private fun waterLow(view: android.view.View, p: Palette): Boolean {
        val empty = p.fill.compositeOver(p.bg)
        fun dist(a: Color, b: Color) = (a.red - b.red) * (a.red - b.red) + (a.green - b.green) * (a.green - b.green) + (a.blue - b.blue) * (a.blue - b.blue)
        val cup = rule.onNodeWithContentDescription("Log one cup").fetchSemanticsNode().boundsInRoot
        val px = rule.runOnIdle {
            val img = android.graphics.Bitmap.createBitmap(view.width, view.height, android.graphics.Bitmap.Config.ARGB_8888).also { view.draw(android.graphics.Canvas(it)) }
            Color(img.getPixel(cup.center.x.toInt(), (cup.top + cup.height * 0.75f).toInt()))
        }
        return dist(px, p.accent) < dist(px, empty)
    }

    /** Performance: a tap logs the cup and it stays full; nothing drains. */
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    @Test fun inPerformanceATapLeavesTheCupFull() {
        val p = Palettes.dark
        var view: android.view.View? = null
        rule.mainClock.autoAdvance = false
        rule.setContent {
            view = androidx.compose.ui.platform.LocalView.current
            GzTheme(p) { Box(Modifier.background(p.bg)) { InteractiveCup(250, {}) } }
        }
        rule.onNodeWithContentDescription("Log one cup").performClick()
        rule.mainClock.advanceTimeBy(200)
        assertTrue(waterLow(view!!, p))
    }

    /** Loaded: a second tap while the cup drains carries on from where it is, never jumping back to full first. */
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    @Test fun aSecondTapMidPourDoesNotJumpTheCup() {
        val p = Palettes.dark
        var view: android.view.View? = null
        var logged = 0
        rule.mainClock.autoAdvance = false
        rule.setContent {
            view = androidx.compose.ui.platform.LocalView.current
            GzTheme(p) { Box(Modifier.background(p.bg)) { InteractiveCup(250, { logged += it }, pour = remember { Pour() }) } }
        }
        rule.onNodeWithContentDescription("Log one cup").performClick()
        rule.mainClock.advanceTimeBy(300)
        assertTrue(!waterLow(view!!, p))
        rule.onNodeWithContentDescription("Log one cup").performClick()
        rule.mainClock.advanceTimeBy(32)
        assertTrue(!waterLow(view!!, p))
        assertEquals(500, logged)
    }

    /** The water page's Log button sits in the bottom bar, under the thumb, and logs the cup. */
    @Test fun theLogButtonSitsAtTheBottom() {
        var logged = 0
        rule.setContent { WaterScreen(AppState(), LocalDate.parse("2026-11-23"), LocalDate.parse("2026-11-23"), { java.time.LocalTime.NOON }, onLogWater = { logged += it }, pace = false) }
        val button = rule.onNodeWithText("Log 250 ml")
        assertTrue(button.getBoundsInRoot().top > rule.onRoot().getBoundsInRoot().bottom * 0.8f)
        button.performClick()
        assertEquals(250, logged)
    }

    /** A still render, as the screenshots take it, shows the resting cup full; after a tap it drains, fills again and goes idle. */
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    @Test fun theCupRestsFull() {
        val p = Palettes.darkBlue
        var logged = 0
        var view: android.view.View? = null
        rule.setContent {
            view = androidx.compose.ui.platform.LocalView.current
            CompositionLocalProvider(LocalInspectionMode provides true) {
                GzTheme(p) { Box(Modifier.background(p.bg)) { InteractiveCup(250, { logged += it }) } }
            }
        }
        val empty = p.fill.compositeOver(p.bg)
        fun dist(a: Color, b: Color) = (a.red - b.red) * (a.red - b.red) + (a.green - b.green) * (a.green - b.green) + (a.blue - b.blue) * (a.blue - b.blue)
        fun assertFull() {
            val cup = rule.onNodeWithContentDescription("Log one cup").fetchSemanticsNode().boundsInRoot
            val px = rule.runOnIdle {
                val v = view!!
                val img = android.graphics.Bitmap.createBitmap(v.width, v.height, android.graphics.Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) }
                Color(img.getPixel(cup.center.x.toInt(), (cup.top + cup.height * 0.75f).toInt()))
            }
            assertTrue("cup at $px, empty is $empty, water ${p.accent}", dist(px, p.accent) < dist(px, empty))
        }
        assertFull()
        rule.onNodeWithContentDescription("Log one cup").performClick()
        rule.waitForIdle()
        assertEquals(250, logged)
        assertFull()
    }
}
