package dev.gzclp.tracker.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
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
}
