package dev.gzclp.tracker.ui

import android.app.Application
import android.content.Context
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.semantics.SemanticsActions
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.sync.Mirror
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * In Loaded, Back while an exercise's page is still growing out of its row, then a tap on another row before it has shrunk
 * back: the app settles with the clock held. The page left over from the interrupted close used to lay its figure out
 * again on every pass, against the row's figure of the same key, until the new page had landed.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ZoomBackIdleTest {
    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            val app = ApplicationProvider.getApplicationContext<Application>()
            app.getSharedPreferences("gzclp", Context.MODE_PRIVATE).edit().putBoolean("loaded", true).commit()
            Demo.build(File(app.filesDir, Mirror.NAME))
        }
    }
    private companion object {
        const val OPENED = "Assisted push-up"
        val ABOVE = listOf("Assisted chin-up", "Assisted dip", "Assisted inverted row", "Assisted muscle-up", "Assisted pistol squat", "Assisted pull-up")
    }

    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun row(name: String) = rule.onAllNodes(hasText(name) and hasClickAction()).onFirst()

    private fun center(name: String) = row(name).getBoundsInRoot().let { (it.top + it.bottom) / 2 }

    /** Opens [OPENED] from the middle of the screen, as a thumb would, and goes Back 48 ms into its growth; returns the highest row clear of the header, which the shrinking page does not cover yet. */
    private fun openThenBack(): String {
        rule.onAllNodesWithText("Exercises").onFirst().performClick()
        rule.waitForIdle()
        val list = rule.onAllNodes(hasScrollToNodeAction()).onFirst()
        list.performScrollToNode(hasText(OPENED) and hasClickAction())
        val height = rule.onRoot().getBoundsInRoot().bottom
        val by = with(rule.density) { (center(OPENED) - height / 2).toPx() }
        list.performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, by) }
        rule.waitForIdle()
        val next = ABOVE.filter { name -> rule.onAllNodes(hasText(name) and hasClickAction()).fetchSemanticsNodes().isNotEmpty() && center(name) > height * 0.22f }
            .minBy { center(it) }
        rule.mainClock.advanceTimeBy(1000)
        rule.mainClock.autoAdvance = false
        row(OPENED).performClick()
        rule.mainClock.advanceTimeBy(48)
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        rule.mainClock.advanceTimeBy(48)
        return next
    }

    @Test fun backWhileAPageGrowsSettles() {
        openThenBack()
        rule.mainClock.advanceTimeBy(720)
        rule.waitForIdle()
    }

    @Test fun anotherRowTappedWhileAPageShrinksSettles() {
        row(openThenBack()).performClick()
        rule.mainClock.advanceTimeBy(600)
        rule.waitForIdle()
    }
}
