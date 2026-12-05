package dev.gzclp.tracker.ui

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasText
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** History's All view on the demo half-year: 158 rows. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class HistoryAllTest {
    @get:Rule val rule = createComposeRule()

    /** Only the rows in view compose; the oldest one does once it is scrolled to. */
    @Test fun rowsComposeAsTheyScrollIntoView() {
        val state = Demo.state
        rule.setContent { GzTheme(Palettes.dark) { TabFrame(Tab.History, {}) { HistoryScreen(state, HistoryView.All, {}, {}, {}, Demo.today) {} } } }
        val oldest = state.sessions.first { it.sets.isNotEmpty() }
        val title = "${oldest.title} · ${Fmt.date(oldest.startedAt)}"
        rule.onAllNodesWithText(title, useUnmergedTree = true).assertCountEquals(0)
        rule.onNode(hasScrollToNodeAction() and SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange)).performScrollToNode(hasText(title))
        rule.onAllNodesWithText(title, useUnmergedTree = true).assertCountEquals(1)
    }
}
