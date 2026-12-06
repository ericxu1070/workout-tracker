package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.dp
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** A [ScreenFrame] scrolled past its title, back from under a pushed page, has its small bar from its first frame back, not one frame later and fading in over the rows (#187). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class BarBackTest {
    @get:Rule val rule = createComposeRule()

    @Test fun barIsThereOnTheFirstFrameBack() {
        var route by mutableStateOf<String?>(null)
        rule.setContent {
            GzTheme(Palettes.light) {
                BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
                    if (r == null) ScreenFrame {
                        Txt("Long page", Type.largeTitle)
                        Spacer(Modifier.height(1500.dp))
                        Txt("End", Type.body)
                    } else Box(Modifier.fillMaxSize())
                }
            }
        }
        rule.onNode(hasText("End")).performScrollTo()
        rule.waitForIdle()
        rule.onAllNodesWithText("Long page", useUnmergedTree = true).assertCountEquals(2)
        route = "page"
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        route = null
        val shown = { rule.onAllNodesWithText("Long page", useUnmergedTree = true).fetchSemanticsNodes().size }
        repeat(10) { if (shown() == 0) rule.mainClock.advanceTimeByFrame() }
        rule.onAllNodesWithText("Long page", useUnmergedTree = true).assertCountEquals(2)
    }
}
