package dev.gzclp.tracker.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.SetLogged
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.OffsetDateTime

/** A one-sided move asks for one weight and the reps on each side, logs one line, and History prints both sides. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class OneSidedUiTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    private val now = OffsetDateTime.parse("2026-12-06T09:30:00-08:00")
    private val rest = Tier.entries.associateWith { it.defaultRestSec }

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    private fun setUp(): AppState =
        AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
            .then { Commands.logBodyWeight(it, null, now.minusDays(1), 180.0) }

    /** A split whose next day is pistol squats alone, started. */
    private fun pistolDay(): AppState {
        var s = setUp().then { Commands.copySplit(it, "full_body", "Legs") }
        val split = s.customPrograms.keys.single()
        s = s.then { Commands.chooseProgram(it, split) }
        val day = s.nextDay
        for (slot in day.slots) s = s.then { Commands.removeSplitExercise(it, split, day.id, slot.ex) }
        s = s.then { Commands.addSplitExercise(it, split, day.id, "Pistol squat") }
        while (true) {
            val ex = Commands.missingWeight(s) ?: break
            s = s.then { Commands.startingWeight(it, ex, 0) }
        }
        return s.then { Commands.start(it, now) }
    }

    @Test fun aWorkoutSetLogsBothSidesOnOneLineAndHistoryPrintsThem() {
        var state by mutableStateOf(pistolDay())
        var history by mutableStateOf(false)
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                if (history) SessionScreen(state, state.sessions.last(), {}, {})
                else WorkoutScreen(
                    state, now.plusMinutes(5), null,
                    onLog = { e, i, w, r, rpe, right -> state = state.then { Commands.logSet(it, e, i, r, w, now, rest, rpe, right = right) } },
                    onClear = { _, _ -> }, onEditWeight = {}, onSwap = {}, onSkipRest = {}, onEnd = {}, warmups = false,
                )
            }
        }
        rule.onNodeWithContentDescription("Pistol squat set 1 left reps").assertExists()
        rule.onNodeWithContentDescription("Pistol squat set 1 right reps").performTextReplacement("8")
        rule.onNodeWithContentDescription("Log Pistol squat set 1").performClick()
        rule.waitForIdle()
        val set = state.active!!.sets.values.single().event
        assertEquals(listOf(12, 8, 8), listOf(set.left, set.right, set.actualReps))
        assertEquals(1, LogCodec.encode(Entry(1, now, set)).lines().size)

        state = state.then { Commands.end(it, now.plusMinutes(10), null) }
        history = true
        rule.onNodeWithText("12\u00A0L, 8\u00A0R").assertExists()
    }

    @Test fun quickLogAsksForEachSideAndTheRightStartsFromTheLeft() {
        val logged = mutableListOf<List<Any?>>()
        rule.setContent { GzTheme(Palettes.darkBlue) { HomeScreen(setUp(), {}, {}, onQuickLog = { n, s, r, w, right -> logged += listOf(n, s, r, w, right) }, now = { now }) } }
        rule.onNodeWithText(START_OR_LOG).performClick()
        rule.onNodeWithText("Quick log").performClick()
        rule.onNodeWithText("Choose").performClick()
        rule.onNode(hasSetTextAction()).performTextInput("bulgarian")
        rule.onNodeWithText("Bulgarian split squat").performClick()
        rule.onNodeWithText("Log 3 × 10\u00A0L, 10\u00A0R").assertExists()
        rule.onNodeWithContentDescription("Right reps").performTextInput("8")
        rule.onNodeWithText("Log 3 × 10\u00A0L, 8\u00A0R").performClick()
        assertEquals(listOf(listOf<Any?>("Bulgarian split squat", 3, 10, null, 8)), logged)
    }

    @Test fun historyPrintsBothSides() {
        val state = setUp().then { Commands.quickLog(it, "Bulgarian split squat", 2, 10, 25, now, right = 8) }
        rule.setContent { GzTheme(Palettes.darkBlue) { SessionScreen(state, state.sessions.single(), {}, {}) } }
        rule.onNodeWithText("2 × 10\u00A0L, 8\u00A0R at 25 lb").assertExists()
    }

    /** A set logged before the move was one-sided has no sides, and History shows it as 3.5 did. */
    @Test fun anOldLineLooksAsItDid() {
        val state = setUp().then { s -> Commands.quickLog(s, "Bulgarian split squat", 2, 10, 25, now).map { if (it is SetLogged) it.copy(left = null, right = null) else it } }
        rule.setContent { GzTheme(Palettes.darkBlue) { SessionScreen(state, state.sessions.single(), {}, {}) } }
        rule.onNodeWithText("2 × 10 at 25 lb").assertExists()
    }

    /** A bodyweight record names its reps, both sides of a one-sided set; it is scored on the lower. */
    @Test fun theRecordToastNamesBothSides() {
        val cs = Celebrations()
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                CompositionLocalProvider(LocalCelebrations provides cs) {
                    SetRow(1, false, 12, 0, null, true, "Pistol squat", null, null, { _, _, _, _ -> }, {}, best = 160, loadOf = { 144.0 }, oneSided = true)
                }
            }
        }
        rule.onNodeWithContentDescription("Pistol squat set 1 right reps").performTextReplacement("8")
        rule.onNodeWithContentDescription("Log Pistol squat set 1").performClick()
        assertEquals(listOf("New record: Pistol squat × 12 L, 8 R"), cs.queue.map { it.words })
    }
}
