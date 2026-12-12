package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.geometry.Offset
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
import java.io.File

/** A screen scrolled down, with a page pushed over it, is where it was after Back: the same row at the same height (#187). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class KeepsPlaceTest {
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
    private fun systemBack() = rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }.also { rule.waitForIdle() }
    private fun lazyList() = rule.onNode(hasScrollToNodeAction() and SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
    private fun SemanticsNodeInteraction.top() = getUnclippedBoundsInRoot().top

    /** Scrolls the page with [scroll] so [row] moves up (from below the fold, where a lazy list has not composed it yet), opens it, goes Back, and checks it is where it was. */
    private fun keepsPlace(row: () -> SemanticsNodeInteraction, scroll: (SemanticsNodeInteraction) -> Unit) {
        val atTop = runCatching { row().top() }.getOrNull()
        scroll(row())
        rule.waitForIdle()
        val scrolled = row().top()
        assertTrue("the row moved up as the page scrolled ($atTop to $scrolled)", atTop == null || scrolled < atTop)
        row().performClick()
        rule.waitForIdle()
        rule.onAllNodesWithContentDescription("Back").onFirst().assertExists()
        systemBack()
        assertEquals("the row is where it was after Back", scrolled.value, row().top().value, 0.5f)
    }

    /**
     * On an earlier week, so Back must also return to that week. The page opens on today's week and the demo ends on a fixed day,
     * so this steps back to the newest week that has the row: one week further for each week that passes.
     */
    @Test fun historyWeekKeepsItsPlace() {
        tap("History")
        tap("Week")
        val rows = { rule.onAllNodesWithText("Barbell curl · ", substring = true) }
        var weeks = 0
        do {
            check(++weeks <= 1000) { "No week with a Barbell curl row in $weeks weeks back" }
            rule.onNodeWithContentDescription("Week before").performClick()
            rule.waitForIdle()
        } while (rows().fetchSemanticsNodes().isEmpty())
        keepsPlace({ rows().onFirst() }, { it.performScrollTo(); rule.onRoot().performTouchInput { swipe(Offset(centerX, height * 0.6f), Offset(centerX, height * 0.6f - 160.dp.toPx()), 1000) } })
    }

    @Test fun historyAllKeepsItsPlace() {
        tap("History")
        tap("All")
        val s = Demo.state.sessions.filter { it.sets.isNotEmpty() }.let { it[it.size - 12] }
        val title = "${Fmt.date(s.startedAt)} · "
        keepsPlace({ rule.onAllNodesWithText(title, substring = true).onFirst() }, { lazyList().performScrollToNode(hasText(title, substring = true)) })
    }

    /** A pushed page under a pushed page: Strength, scrolled to its end, under a lift. On a short screen, where Strength scrolls. */
    @Config(qualifiers = "w411dp-h560dp-420dpi")
    @Test fun strengthKeepsItsPlaceUnderALift() {
        tap("Exercises")
        lazyList().performScrollToNode(hasText("Strength"))
        tap("Strength")
        keepsPlace({ rule.onAllNodes(hasText("Deadlift") and hasClickAction()).onFirst() }, { rule.onNode(hasText("Compared with the first raw", substring = true)).performScrollTo() })
    }

    /**
     * A cancelled "New split" on one exercise's page does not open its Add to split sheet on Back, after a split was made
     * from another exercise's page pushed over it: that page's saved state comes back, but not a wait on a sheet long closed.
     */
    @Test fun aCancelledNewSplitDoesNotReopenOnBack() {
        tap("Exercises")
        tap("Strength")
        tap("Squat")
        showsSheetFor("Squat", false)
        rule.onNode(hasText("Add to split") and hasClickAction()).performScrollTo().performClick()
        rule.waitForIdle()
        tap("New split")
        tap("Cancel")
        rule.onNode(hasText("Strength") and hasClickAction()).performScrollTo().performClick()
        rule.waitForIdle()
        tap("Bench press")
        rule.onNode(hasText("Add to split") and hasClickAction()).performScrollTo().performClick()
        rule.waitForIdle()
        tap("New split")
        tap(dev.gzclp.tracker.engine.Programs.all.first { !it.gzclp }.name)
        showsSheetFor("Bench press", true)
        systemBack()
        systemBack()
        systemBack()
        rule.onAllNodesWithText("Squat").onFirst().assertExists()
        showsSheetFor("Squat", false)
    }

    private fun showsSheetFor(name: String, shown: Boolean) =
        assertEquals("Add to split sheet for $name", shown, rule.onAllNodesWithText("Pick the day $name goes on.").fetchSemanticsNodes().isNotEmpty())
}
