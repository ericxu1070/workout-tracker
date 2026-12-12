package dev.gzclp.tracker.ui

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasText
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.onNodeWithContentDescription
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.OneOff
import dev.gzclp.tracker.log.mondayOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.unit.dp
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
        val title = "${Fmt.date(oldest.startedAt)} · " + oldest.sets.map { it.exercise }.distinct().joinToString(", ") { state.name(it) }
        rule.onAllNodesWithText(title, substring = true, useUnmergedTree = true).assertCountEquals(0)
        rule.onNode(hasScrollToNodeAction() and SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange)).performScrollToNode(hasText(title, substring = true))
        rule.onAllNodesWithText(title, substring = true, useUnmergedTree = true).assertCountEquals(1)
    }

    /** Search narrows the list to workouts with that exercise in them, cardio out, and says so when nothing matches. */
    @Test fun searchFindsWorkoutsByExercise() {
        val state = Demo.state
        rule.setContent { GzTheme(Palettes.dark) { TabFrame(Tab.History, {}) { HistoryScreen(state, HistoryView.All, {}, {}, {}, Demo.today) {} } } }
        rule.onNodeWithContentDescription("Search workouts").performTextInput("deadlift")
        rule.onAllNodesWithText("Running", useUnmergedTree = true).assertCountEquals(0)
        rule.onAllNodesWithText("Deadlift", substring = true, useUnmergedTree = true)[0].assertExists()
        rule.onNodeWithContentDescription("Search workouts").performTextReplacement("zzz")
        rule.onNodeWithText("No workouts match \u201czzz\u201d").assertExists()
    }

    /** A search that matches only one kind counts only that kind, in the header's words, with no zero for the other. */
    @Test fun aOneKindSearchCountsOnlyThatKind() {
        val state = Demo.state
        rule.setContent { GzTheme(Palettes.dark) { TabFrame(Tab.History, {}) { HistoryScreen(state, HistoryView.All, {}, {}, {}, Demo.today) {} } } }
        fun header(r: Regex) = rule.onAllNodes(SemanticsMatcher("text matches $r") { n -> n.config.getOrElseNullable(SemanticsProperties.Text) { null }.orEmpty().any { r.matches(it.text) } })
        rule.onNodeWithContentDescription("Search workouts").performTextInput("deadlift")
        header(Regex("\\d+ workouts?")).assertCountEquals(1)
        header(Regex(".*\\b0 (cardio|lifting).*")).assertCountEquals(0)
        rule.onNodeWithContentDescription("Search workouts").performTextReplacement("running")
        header(Regex("\\d+ cardio sessions?")).assertCountEquals(1)
        header(Regex(".*\\b0 (cardio|lifting).*")).assertCountEquals(0)
    }

    /** The headline averages the 16 workouts the bars show, and says so. */
    @Test fun theAverageIsOfTheBarsShown() {
        val state = Demo.state
        rule.setContent { GzTheme(Palettes.dark) { TabFrame(Tab.History, {}) { HistoryScreen(state, HistoryView.All, {}, {}, {}, Demo.today) {} } } }
        val recent = state.sessions.filter { it.sets.isNotEmpty() && !it.quick }.takeLast(16)
        rule.onNodeWithText("average of the last 16 workouts").assertExists()
        rule.onNodeWithText(Fmt.minutes(recent.sumOf { it.durationSec } / 16)).assertExists()
    }

    /** A row's name stands alone, wrapping to two lines; its date leads the line under it. */
    @Test fun aRowsDateLeadsItsSecondLine() {
        val state = Demo.state
        rule.setContent { GzTheme(Palettes.dark) { TabFrame(Tab.History, {}) { HistoryScreen(state, HistoryView.All, {}, {}, {}, Demo.today) {} } } }
        val c = state.cardio.values.maxBy { it.startedAt }
        rule.onAllNodesWithText(c.name, useUnmergedTree = true)[0].assertExists()
        rule.onNodeWithText("${Fmt.date(c.startedAt)} · ${Fmt.time(c.startedAt)}", substring = true, useUnmergedTree = true).assertExists()
    }

    /** A one-off is a row of its own: its sets and no length, and a tap opens it by its own id. */
    @Test fun aOneOffIsARowWithItsSetsAndNoLength() {
        val at = (Demo.state.records.map { it.startedAt } + Demo.state.cardio.values.map { it.startedAt }).max().plusMinutes(1)
        val state = Demo.state.apply(Entry(Demo.state.lastSeq + 1, at, OneOff("o1", "push_up", 1, 20, 0)))
        val opened = mutableListOf<String>()
        rule.setContent { GzTheme(Palettes.dark) { TabFrame(Tab.History, {}) { HistoryScreen(state, HistoryView.All, {}, { opened += it }, {}, Demo.today) {} } } }
        rule.onNodeWithText("${Fmt.date(at)} · Push-up · 1 × 20", useUnmergedTree = true).assertExists().performClick()
        assertEquals(listOf("o1"), opened)
        rule.onAllNodesWithText(Fmt.minutes(0), useUnmergedTree = true).assertCountEquals(0)
    }

    @Test fun anEmptyHistorySaysWhatWillShowUp() {
        val empty = Demo.state.copy(sessions = emptyList(), oneOffs = emptyMap(), cardio = emptyMap())
        rule.setContent { GzTheme(Palettes.dark) { HistoryScreen(empty, HistoryView.All, {}, {}, {}, Demo.today) {} } }
        rule.onNodeWithText("Workouts and cardio show up here once you finish them.").assertExists()
    }

    /** A past week with nothing in it says what would be there and offers the way back to this week. */
    @Test fun anEmptyPastWeekOffersThisWeek() {
        val thisWeek = mondayOf(Demo.today)
        val weeks = mutableListOf<java.time.LocalDate>()
        rule.setContent { GzTheme(Palettes.dark) { Column { WeekView(Demo.state, emptyList(), thisWeek.minusWeeks(10), Demo.today, { weeks += it }, {}) } } }
        rule.onNodeWithText("Nothing logged this week").assertExists()
        rule.onNodeWithText("Go to this week").performClick()
        assertEquals(listOf(thisWeek), weeks)
    }

    @Test fun weekDeltasSayWhatTheyCompareWith() {
        rule.setContent { GzTheme(Palettes.dark) { Column(Modifier.verticalScroll(rememberScrollState())) { WeekView(Demo.state, emptyList(), mondayOf(Demo.today).minusWeeks(1), Demo.today, {}, {}) } } }
        val note = rule.onNodeWithText("Change from the week before").getUnclippedBoundsInRoot()
        val strip = rule.onAllNodesWithText("Mon")[0].getUnclippedBoundsInRoot()
        assertTrue("the note ends at ${note.bottom}, the day strip's card starts ${strip.top - Space.md}", strip.top - Space.md - note.bottom >= Space.xxl - 1.dp)
    }
}
