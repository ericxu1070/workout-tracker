package dev.gzclp.tracker.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertTextEquals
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
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.holdRecord
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.OffsetDateTime

/** A hold asks for a weight and seconds, typed or timed on the row, and prints as "25 lb × 45 s". */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class HoldUiTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    private val now = OffsetDateTime.parse("2026-12-06T09:30:00-08:00")
    private val rest = Tier.entries.associateWith { it.defaultRestSec }

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    private fun setUp(): AppState =
        AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
            .then { Commands.logBodyWeight(it, null, now.minusDays(1), 180.0) }

    /** A split whose next day is [exercise] alone, started. */
    private fun plankDay(exercise: String = "Plank"): AppState {
        var s = setUp().then { Commands.copySplit(it, "full_body", "Core") }
        val split = s.customPrograms.keys.single()
        s = s.then { Commands.chooseProgram(it, split) }
        val day = s.nextDay
        for (slot in day.slots) s = s.then { Commands.removeSplitExercise(it, split, day.id, slot.ex) }
        s = s.then { Commands.addSplitExercise(it, split, day.id, exercise) }
        while (true) {
            val ex = Commands.missingWeight(s) ?: break
            s = s.then { Commands.startingWeight(it, ex, 0) }
        }
        return s.then { Commands.start(it, now) }
    }

    private fun workout(exercise: String = "Plank"): () -> AppState {
        var state by mutableStateOf(plankDay(exercise))
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                WorkoutScreen(
                    state, now.plusMinutes(5), null,
                    onLog = { e, i, w, r, rpe, right -> state = state.then { Commands.logSet(it, e, i, r, w, now, rest, rpe, right = right) } },
                    onClear = { _, _ -> }, onEditWeight = {}, onSwap = {}, onSkipRest = {}, onEnd = {}, warmups = false,
                )
            }
        }
        return { state }
    }

    @Test fun aHoldTimedOnTheRowWritesItsSeconds() {
        val state = workout()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithContentDescription("Start timer, Plank set 1").performClick()
        rule.mainClock.advanceTimeBy(45_500)
        rule.onNodeWithContentDescription("Plank set 1 seconds").assertTextEquals("45")
        rule.onNodeWithContentDescription("Stop timer, Plank set 1").performClick()
        rule.mainClock.advanceTimeBy(5_000)
        rule.onNodeWithContentDescription("Log Plank set 1").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        val set = state().active!!.sets.values.single().event
        assertEquals(listOf(45, 30, 0), listOf(set.seconds, set.targetSeconds, set.actualReps))
    }

    /** Times side plank set 1's [side] for [ms] and stops it. */
    private fun time(side: String, ms: Long) {
        rule.onNodeWithContentDescription("Start timer, Side plank set 1 $side").performClick()
        rule.mainClock.advanceTimeBy(ms)
    }

    private fun stopAndLog(side: String): SetLogged {
        rule.onNodeWithContentDescription("Stop timer, Side plank set 1 $side").performClick()
        rule.mainClock.advanceTimeBy(5_000)
        rule.onNodeWithContentDescription("Log Side plank set 1").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        return state().active!!.sets.values.single().event
    }

    private lateinit var state: () -> AppState

    /** A one-sided hold has a timer per side: L's fills L, and R, never typed or timed, starts from L as reps do. */
    @Test fun aSidePlanksLeftTimerFillsTheLeftAndTheRightFollows() {
        state = workout("Side plank")
        rule.mainClock.autoAdvance = false
        time("left", 45_500)
        rule.onNodeWithContentDescription("Side plank set 1 left seconds").assertTextEquals("45")
        val set = stopAndLog("left")
        assertEquals(listOf(45, 45, 45), listOf(set.left, set.right, set.seconds))
    }

    /** R's timer fills R only; the set's seconds are the lower side. */
    @Test fun aSidePlanksRightTimerFillsTheRightOnly() {
        state = workout("Side plank")
        rule.mainClock.autoAdvance = false
        time("right", 20_500)
        rule.onNodeWithContentDescription("Side plank set 1 right seconds").assertTextEquals("20")
        rule.onNodeWithContentDescription("Side plank set 1 left seconds").assertTextEquals("30")
        val set = stopAndLog("right")
        assertEquals(listOf(30, 20, 20), listOf(set.left, set.right, set.seconds))
    }

    /** One timer runs at a time: starting R while L runs stops L, which keeps the seconds it reached. */
    @Test fun startingTheRightTimerStopsTheLeftAndKeepsItsSeconds() {
        state = workout("Side plank")
        rule.mainClock.autoAdvance = false
        time("left", 12_500)
        time("right", 25_500)
        rule.onNodeWithContentDescription("Start timer, Side plank set 1 left").assertExists()
        rule.onNodeWithContentDescription("Side plank set 1 left seconds").assertTextEquals("12")
        rule.onNodeWithContentDescription("Side plank set 1 right seconds").assertTextEquals("25")
        val set = stopAndLog("right")
        assertEquals(listOf(12, 25, 12), listOf(set.left, set.right, set.seconds))
    }

    @Test fun typingTheSecondsAlsoWorks() {
        val state = workout()
        rule.onNodeWithContentDescription("Plank set 1 seconds").performTextReplacement("50")
        rule.onNodeWithContentDescription("Log Plank set 1").performClick()
        rule.waitForIdle()
        assertEquals(50, state().active!!.sets.values.single().event.seconds)
    }

    @Test fun quickLogAsksForSeconds() {
        val logged = mutableListOf<List<Any?>>()
        rule.setContent { GzTheme(Palettes.darkBlue) { HomeScreen(setUp(), {}, {}, onQuickLog = { n, s, r, w, right -> logged += listOf(n, s, r, w, right) }, now = { now }) } }
        rule.onNodeWithText(START_OR_LOG).performClick()
        rule.onNodeWithText("Quick log").performClick()
        rule.onNode(hasSetTextAction()).performTextInput("plank")
        rule.onNodeWithText("Plank").performClick()
        rule.onNodeWithText("Seconds").assertExists()
        rule.onNodeWithText("Log 3 × 30\u00A0s").performClick()
        assertEquals(listOf(listOf<Any?>("Plank", 3, 30, null, null)), logged)
    }

    @Test fun historyPrintsTheSeconds() {
        val state = setUp().then { Commands.quickLog(it, "Plank", 2, 45, 25, now) }
        rule.setContent { GzTheme(Palettes.darkBlue) { SessionScreen(state, state.oneOffs.values.single(), {}, {}) } }
        rule.onNodeWithText("2 × 45\u00A0s at 25 lb").assertExists()
    }

    /** The caption under the chart names the last workout, so a higher peak on the chart does not contradict it. */
    @Test fun theExercisePageSaysWhichWorkoutItsLongestHoldIsFrom() {
        val state = setUp().then { Commands.quickLog(it, "Plank", 2, 45, 25, now) }
        rule.setContent { GzTheme(Palettes.darkBlue) { ExerciseScreen(state, "plank", {}, {}, today = now.toLocalDate()) } }
        rule.onNodeWithText("longest hold last workout, at 25 lb").assertExists()
    }

    @Test fun historyPrintsASidePlanksSecondsOnEachSide() {
        val state = setUp().then { Commands.quickLog(it, "Side plank", 2, 45, 0, now, right = 40) }
        rule.setContent { GzTheme(Palettes.darkBlue) { SessionScreen(state, state.oneOffs.values.single(), {}, {}) } }
        rule.onNodeWithText("2 × 45\u00A0s\u00A0L, 40\u00A0s\u00A0R", substring = true).assertExists()
    }

    /** A hold quick logged while the workout runs is a hold to beat: a longer one on the row is a new record. */
    @Test fun aOneOffHoldLoggedMidWorkoutIsAHoldToBeat() {
        val cs = Celebrations()
        var state by mutableStateOf(plankDay())
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                CompositionLocalProvider(LocalCelebrations provides cs) {
                    WorkoutScreen(
                        state, now.plusMinutes(5), null,
                        onLog = { e, i, w, r, rpe, right -> state = state.then { Commands.logSet(it, e, i, r, w, now, rest, rpe, right = right) } },
                        onClear = { _, _ -> }, onEditWeight = {}, onSwap = {}, onSkipRest = {}, onEnd = {}, warmups = false,
                    )
                }
            }
        }
        rule.waitForIdle()
        state = state.then { Commands.quickLog(it, "Plank", 1, 30, null, now.plusMinutes(1)) }
        rule.waitForIdle()
        rule.onNodeWithContentDescription("Plank set 1 seconds").performTextReplacement("45")
        rule.onNodeWithContentDescription("Log Plank set 1").performClick()
        rule.waitForIdle()
        assertEquals(1, cs.queue.count { it.words.startsWith("New record: Plank") })
    }

    @Test fun theRecordToastNamesTheWeightAndTheTime() {
        val cs = Celebrations()
        val earlier = listOf(SetLogged("s0", "plank", "custom", "1x40", 1, 0, 0, 0, 25, false, seconds = 40, targetSeconds = 40))
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                CompositionLocalProvider(LocalCelebrations provides cs) {
                    SetRow(1, false, 40, 25, null, true, "Plank", null, null, { _, _, _, _ -> }, {}, holdRecord = { w, s -> holdRecord(earlier, w, s) })
                }
            }
        }
        rule.onNodeWithContentDescription("Plank set 1 seconds").performTextReplacement("45")
        rule.onNodeWithContentDescription("Log Plank set 1").performClick()
        assertEquals(listOf("New record: Plank 25 lb × 45 s"), cs.queue.map { it.words })
    }
}
