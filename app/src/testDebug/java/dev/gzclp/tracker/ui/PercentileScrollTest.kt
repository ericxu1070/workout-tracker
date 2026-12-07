package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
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
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** A lift opened from Strength starts on its Percentile view with the view's headline on screen, under the small bar (issue 184). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class PercentileScrollTest {
    /** The log this class reads, under a fresh model: a model an earlier class left in this process would show that class's state. */
    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            AppModel.reset()
            Demo.build(File(ApplicationProvider.getApplicationContext<Application>().filesDir, Mirror.NAME))
        }
        override fun after() = AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun tap(text: String) = rule.onAllNodesWithText(text).onFirst().performClick().also { rule.waitForIdle() }

    @Test fun benchFromStrengthOpensWithItsPercentileHeadlineOnScreen() {
        tap("Exercises")
        tap("Strength")
        tap("Bench press")
        val headline = SemanticsMatcher("an ordinal percentile") { n ->
            n.config.getOrElseNullable(SemanticsProperties.Text) { null }?.joinToString("")?.matches(Regex("\\d+(st|nd|rd|th) percentile")) == true
        }
        val nodes = rule.onAllNodes(headline).fetchSemanticsNodes()
        assertEquals("one Percentile headline", 1, nodes.size)
        val top = nodes.single().boundsInRoot
        val screen = rule.onRoot().fetchSemanticsNode().boundsInRoot
        val bar = with(rule.density) { 44.dp.toPx() }
        assertTrue("headline top ${top.top} is under the ${bar}px bar", top.top >= bar)
        assertTrue("headline bottom ${top.bottom} is on the ${screen.bottom}px screen", top.bottom <= screen.bottom)
    }
}
