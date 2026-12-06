package dev.gzclp.tracker.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.text.TextLayoutResult
import dev.gzclp.tracker.log.Deletion
import dev.gzclp.tracker.log.weighInScale
import dev.gzclp.tracker.log.weighIns
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.util.TimeZone

/** Two buttons side by side, and a name beside two, on a 320 dp phone at 200% text: every word shows whole (issues 181 and 184). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w320dp-h891dp-420dpi")
class LargeTextRowsTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun textLayout(n: SemanticsNode): TextLayoutResult =
        mutableListOf<TextLayoutResult>().also { n.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(it) }.first()

    /** Every text on screen, as laid out. */
    private fun texts() = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text), useUnmergedTree = true).fetchSemanticsNodes()
        .map { it.config[SemanticsProperties.Text].joinToString("") to textLayout(it) }

    /** The texts cut short with an ellipsis. */
    private fun ellipsized() = texts().filter { (_, l) -> (0 until l.lineCount).any(l::isLineEllipsized) }.map { it.first }

    @Test fun twoButtonSheetsShowEveryLabelWhole() {
        RuntimeEnvironment.setFontScale(2f)
        val idle = Demo.state.copy(active = null)
        val last = idle.weighIns().last()
        val sheets = listOf<@Composable ColumnScope.() -> Unit>(
            { SheetContent(SheetState.EndConfirm(3), Demo.state, {}, {}, {}) },
            { SheetContent(SheetState.BodyWeight(last.id, weighInScale(last, last.at.toLocalDate()), last.at, Demo.today), idle, {}, {}, {}) },
            { SheetContent(SheetState.Delete(Deletion.Workout("x")), idle, {}, {}, {}) },
            { OpenSessionCountSheet({}, {}) },
        )
        var shown by mutableStateOf(0)
        rule.setContent { GzTheme(Palettes.dark) { Sheet(true, {}) { sheets[shown]() } } }
        for (i in sheets.indices) {
            rule.runOnIdle { shown = i }
            rule.waitForIdle()
            assertEquals("sheet $i", emptyList<String>(), ellipsized())
        }
    }

    /** Each line of the laid-out [text] that is not its last ends at a space or at a zero-width break, never inside a word. */
    private fun assertWrapsAtWords(text: String, l: TextLayoutResult) {
        for (i in 0 until l.lineCount - 1) {
            val end = l.getLineEnd(i)
            assertTrue("line $i of \"$text\" ends mid-word at $end", text[end - 1] in " \u200B" || text.getOrNull(end) == ' ')
        }
    }

    @Test fun exercisePageButtonsShowBothLabelsWhole() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(Palettes.dark) { ExerciseScreen(Demo.state.copy(active = null), "bench", {}, {}) } }
        for (label in listOf("Add to split", "Quick log")) {
            val l = texts().single { it.first == label }.second
            assertTrue("\"$label\" cut short", (0 until l.lineCount).none(l::isLineEllipsized))
            assertWrapsAtWords(label, l)
        }
    }

    @Test fun socialWrapsTheFriendCodeNamesAndLiftsAtWords() {
        RuntimeEnvironment.setFontScale(2f)
        TimeZone.setDefault(TimeZone.getTimeZone(SocialDemo.zone))
        rule.setContent { GzTheme(Palettes.dark) { SocialScreen(SocialDemo.account, SocialDemo.ui, SocialDemo.today, {}, {}, {}, {}, {}, {}, {}) } }
        val shown = texts()
        fun named(text: String) = shown.filter { it.first.replace("\u200B", "") == text }.also { assertTrue("\"$text\" not shown", it.isNotEmpty()) }
        assertEquals("the friend code on one line", listOf(1), named("7K3M-9QAZ").map { it.second.lineCount })
        for (text in listOf("Aleksandra Wiśniewska-Kowalczyk", "Overhead press")) for ((t, l) in named(text)) assertWrapsAtWords(t, l)
        assertEquals(emptyList<String>(), ellipsized())
    }

    @Test fun requestRowsWrapANameAtSpacesAndShowBothButtons() {
        RuntimeEnvironment.setFontScale(2f)
        TimeZone.setDefault(TimeZone.getTimeZone(SocialDemo.zone))
        rule.setContent { GzTheme(Palettes.dark) { SocialScreen(SocialDemo.account, SocialDemo.ui, SocialDemo.today, {}, {}, {}, {}, {}, {}, {}) } }
        for (name in listOf("Christopher Alexander Montgomery III", "R4TW-8XQ2", "Sent from another phone")) {
            val l = texts().single { it.first == name }.second
            for (i in 0 until l.lineCount - 1) {
                val end = l.getLineEnd(i)
                assertTrue("line $i of \"$name\" ends mid-word at $end", name[end - 1] == ' ' || name.getOrNull(end) == ' ')
            }
        }
        val cut = ellipsized()
        val shown = texts().map { it.first }
        assertEquals("two requests' buttons and two sent requests' Cancel", listOf(2, 2, 2), listOf("Decline", "Accept", "Cancel").map { b -> shown.count { it == b } })
        assertEquals(emptyList<String>(), cut.filter { it in listOf("Decline", "Accept", "Cancel") })
    }
}
