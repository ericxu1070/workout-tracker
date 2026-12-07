package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.sync.Mirror
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** In the app, an exercise's page grows out of the library row he tapped. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ZoomAppTest {
    /** The log this class reads, under a fresh model: a model an earlier class left in this process would show that class's state. */
    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            AppModel.reset()
            Demo.build(File(ApplicationProvider.getApplicationContext<Application>().filesDir, Mirror.NAME))
        }
        override fun after() = AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun backs() = rule.onAllNodesWithContentDescription("Back").fetchSemanticsNodes()

    @Test fun anExercisesPageStartsOnItsRowAndEndsOnTheScreen() {
        rule.onAllNodesWithText("Exercises").onFirst().performClick()
        rule.waitForIdle()
        rule.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(hasText("Bench press") and hasClickAction())
        rule.waitForIdle()
        val row = rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst()
        val at = row.getBoundsInRoot()
        rule.mainClock.autoAdvance = false
        row.performClick()
        repeat(10) { if (backs().isEmpty()) rule.mainClock.advanceTimeByFrame() }
        val first = rule.onNodeWithContentDescription("Back").getBoundsInRoot()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        val last = rule.onNodeWithContentDescription("Back").getBoundsInRoot()
        assertTrue("$last is not at the top", last.top.value < 80f)
        // On the first frame the page is the row: its Back sits where the page, scaled to the row's width, puts it on the row.
        val scale = (at.right - at.left).value / 411f
        assertEquals(at.left.value + scale * last.left.value, first.left.value, 1.5f)
        assertEquals(at.top.value + scale * last.top.value, first.top.value, 1.5f)
    }
}
