package dev.gzclp.tracker.ui

import android.app.Application
import android.content.Context
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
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
 * In Loaded, Back while an exercise's page is still growing out of its row, then another row opened before it has shrunk
 * back: the app settles with the clock held, on the second exercise's page. The page left over from the interrupted close
 * used to lay its figure out again on every pass, against the row's figure of the same key, until the new page had landed.
 * The rows are opened by their click actions, not touches, so where the list puts them does not matter.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ZoomBackIdleTest {
    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            AppModel.reset()
            val app = ApplicationProvider.getApplicationContext<Application>()
            app.getSharedPreferences("gzclp", Context.MODE_PRIVATE).edit().putBoolean("loaded", true).commit()
            Demo.build(File(app.filesDir, Mirror.NAME))
        }
        override fun after() = AppModel.reset()
    }
    private companion object {
        const val FIRST = "Assisted push-up"
        const val SECOND = "Assisted pull-up"
    }

    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun open(name: String) = rule.onAllNodes(hasText(name) and hasClickAction()).onFirst().performSemanticsAction(SemanticsActions.OnClick)

    /** Opens [FIRST] and goes Back 48 ms into its growth, with the clock held from there. */
    private fun openThenBack() {
        rule.onAllNodesWithText("Exercises").onFirst().performClick()
        rule.waitForIdle()
        rule.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(hasText(FIRST) and hasClickAction())
        rule.mainClock.advanceTimeBy(1000)
        rule.mainClock.autoAdvance = false
        open(FIRST)
        rule.mainClock.advanceTimeBy(48)
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        rule.mainClock.advanceTimeBy(48)
    }

    @Test fun backWhileAPageGrowsSettles() {
        openThenBack()
        rule.mainClock.advanceTimeBy(720)
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(1000)
        rule.onNode(isHeading() and hasText(FIRST)).assertDoesNotExist()
    }

    @Test fun anotherRowTappedWhileAPageShrinksSettles() {
        openThenBack()
        open(SECOND)
        rule.mainClock.advanceTimeBy(600)
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(1000)
        rule.onNode(isHeading() and hasText(SECOND)).assertExists()
        rule.onNode(isHeading() and hasText(FIRST)).assertDoesNotExist()
    }
}
