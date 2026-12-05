package dev.gzclp.tracker.ui

import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.log.WaterLog
import org.junit.Assert.assertEquals
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class FoodWaterTest {
    @get:Rule val rule = createComposeRule()

    @Before fun fresh() = AppModel.reset()
    @After fun done() = AppModel.reset()

    /** The Food tab's water row logs a cup in one tap and stays on Food, without opening the water page. */
    @Test fun thePillLogsACup() {
        val day = LocalDate.now()
        rule.setContent { GzTheme(Palettes.dark) { FoodScreen(emptyList(), day, day, null, {}, {}, {}, {}) } }
        val ml = AppModel.get(ApplicationProvider.getApplicationContext()).waterCupMl
        rule.onNodeWithText("+$ml ml").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithText("$ml / ", substring = true).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText("Water intake").assertExists()
    }

    /** On yesterday's page the cup lands on yesterday, not today. */
    @Test fun thePillLogsOnTheDayShown() {
        val today = LocalDate.now()
        val yesterday = today.minusDays(1)
        rule.setContent { GzTheme(Palettes.dark) { FoodScreen(emptyList(), yesterday, today, null, {}, {}, {}, {}) } }
        val model = AppModel.get(ApplicationProvider.getApplicationContext())
        val ml = model.waterCupMl
        rule.onNodeWithText("+$ml ml").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithText("$ml / ", substring = true).fetchSemanticsNodes().isNotEmpty() }
        assertEquals(ml, WaterLog.totalMlForDay(model.store.state.value, yesterday))
        assertEquals(0, WaterLog.totalMlForDay(model.store.state.value, today))
    }

    /** A screen reader hears what the pill does, with the cup's amount. */
    @Test fun thePillSaysWhatItDoes() {
        val day = LocalDate.now()
        rule.setContent { GzTheme(Palettes.dark) { FoodScreen(emptyList(), day, day, null, {}, {}, {}, {}) } }
        val ml = AppModel.get(ApplicationProvider.getApplicationContext()).waterCupMl
        rule.onNodeWithContentDescription("Log $ml ml of water").assertHasClickAction()
    }

    /** The pill offers to take the cup back, and taking it back leaves the day's intake as it was. */
    @Test fun thePillsCupCanBeUndone() {
        val day = LocalDate.now()
        var undo: Pair<String, () -> Unit>? = null
        rule.setContent { GzTheme(Palettes.dark) { FoodScreen(emptyList(), day, day, null, {}, {}, {}, {}, onUndo = { label, run -> undo = label to run }) } }
        val model = AppModel.get(ApplicationProvider.getApplicationContext())
        val ml = model.waterCupMl
        val before = WaterLog.totalMlForDay(model.store.state.value, day)
        rule.onNodeWithText("+$ml ml").performClick()
        rule.waitForIdle()
        assertEquals("Logged $ml ml", undo?.first)
        assertEquals(before + ml, WaterLog.totalMlForDay(model.store.state.value, day))
        undo!!.second()
        assertEquals(before, WaterLog.totalMlForDay(model.store.state.value, day))
        rule.onNodeWithText("$before / ", substring = true).assertExists()
    }
}
