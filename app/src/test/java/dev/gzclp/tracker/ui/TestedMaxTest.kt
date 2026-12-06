package dev.gzclp.tracker.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.NormLift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.ExerciseLog
import dev.gzclp.tracker.log.epley
import dev.gzclp.tracker.log.exerciseLogs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.OffsetDateTime

/** His tested 1RM beside the estimate on an exercise's page, recording a max from there, and which one his standing ranks. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class TestedMaxTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val now = Demo.now
    private val idle = Demo.state.copy(active = null)
    private fun AppState.at(t: OffsetDateTime, build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, t, e)) }
    private fun AppState.log(id: String): ExerciseLog = exerciseLogs().first { it.id == id }

    /** A new lifter's squat log: each pair is days from Jun 1 and (sets, reps, weight), done as a quick log. */
    private fun squats(vararg done: Pair<Long, Triple<Int, Int, Int>>): ExerciseLog {
        val t0 = OffsetDateTime.parse("2026-06-01T18:00:00-07:00")
        var s = AppState().at(t0) { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        for ((day, set) in done) { val t = t0.plusDays(day); s = s.at(t) { Commands.quickLog(it, "Squat", set.first, set.second, set.third, t) } }
        return s.log("squat")
    }

    private fun page(state: AppState, id: String, onQuickLog: (String, Int, Int, Int?, Int?) -> Unit = { _, _, _, _, _ -> }) =
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(state, id, {}, {}, today = Demo.today, now = { now }, onQuickLog = onQuickLog) } }

    @Test fun theTestedMaxIsTheHeaviestSingleWithTheDayHeFirstLiftedIt() {
        val log = squats(0L to Triple(1, 1, 300), 5L to Triple(3, 5, 280), 9L to Triple(1, 1, 315), 14L to Triple(1, 1, 315), 20L to Triple(1, 2, 330))
        val max = testedMax(log)!!
        // The double at 330 is heavier, but not a single; 315 twice counts from its first day.
        assertEquals(315, max.lb)
        assertEquals(log.sessions[2].first.startedAt, max.at)
        // Over time it holds until beaten: 300, still 300 after the fives, then 315 from day 9 on.
        assertEquals(listOf(300, 300, 315, 315, 315), testedMaxes(log, log.bests.map { it.at }).map { it.lb })
        // A single with no weight on the bar is no max.
        assertNull(testedMax(squats(0L to Triple(1, 1, 0))))
        // The demo squat's heaviest single is a programmed 10×1+ day: the log does not tell it from a max attempt.
        assertEquals(280, testedMax(idle.log("squat"))!!.lb)
    }

    @Test fun thePageShowsTheTestedMaxBesideTheEstimate() {
        page(idle, "squat")
        val max = testedMax(idle.log("squat"))!!
        rule.onNodeWithContentDescription("Tested 1RM ${max.lb} lb, Heaviest single, ${Fmt.shortDate(max.at)}").performScrollTo().assertExists()
        rule.onNodeWithContentDescription("Estimated 1RM ${dev.gzclp.tracker.log.recentBests(idle.log("squat").bests).last().e1rm} lb", substring = true).assertExists()
    }

    @Test fun anExerciseWithNoSingleShowsOnlyTheEstimate() {
        assertNull(testedMax(idle.log("bench")))
        page(idle, "bench")
        rule.onNodeWithText("estimated 1RM", substring = true).assertExists()
        assertTrue(rule.onAllNodesWithLabel("Tested").isEmpty())
        // The chart has no Tested line either: its description names only the estimate and the top set.
        assertFalse(rule.onRoot().fetchSemanticsNode().let(::descriptions).any { "Tested" in it })
    }

    @Test fun theTwoMaxesCannotBeConfused() {
        page(idle, "squat")
        val said = descriptions(rule.onRoot().fetchSemanticsNode())
        // Every number a screen reader hears says which max it is, and the chart names its lines Est., Top and Tested.
        assertEquals(1, said.count { it.startsWith("Tested 1RM ") })
        assertEquals(1, said.count { it.startsWith("Estimated 1RM ") })
        val chart = said.single { "Top" in it && ";" in it }
        assertTrue(chart, "Est. " in chart && "Tested " in chart && " 1RM " !in chart)
    }

    @Test fun recordAMaxOpensQuickLogOnThisExerciseWithOneSetOfOneRep() {
        var state by mutableStateOf(idle)
        var got: List<Any?>? = null
        rule.setContent {
            GzTheme(Palettes.light) {
                ExerciseScreen(state, "squat", {}, {}, today = Demo.today, now = { now }, onQuickLog = { n, s, r, w, _ ->
                    got = listOf(n, s, r, w)
                    state = state.at(now) { Commands.quickLog(it, n, s, r, 300, now) }
                })
            }
        }
        rule.onNodeWithText("Record a max").performScrollTo().assertIsEnabled().performClick()
        rule.onNode(hasText("Exercise") and hasText("Squat")).assertExists()
        rule.onNodeWithText("Log 1 × 1").performClick()
        assertEquals(listOf("Squat", 1, 1, quickDefaults(idle, "squat").third), got)
        // The single he just logged is his tested max now, dated today.
        rule.onNodeWithContentDescription("Tested 1RM 300 lb, Heaviest single, ${Fmt.shortDate(now)}").performScrollTo().assertExists()
    }

    @Test fun recordAMaxWaitsWhileAWorkoutRuns() {
        page(Demo.state, "squat")
        rule.onNodeWithText("Record a max").performScrollTo().assertIsNotEnabled()
        rule.onNodeWithText("Opens again once this workout ends.").assertExists()
    }

    @Test fun theStandingRanksTheHigherOfTheHeaviestSingleAndTheEstimate() {
        val reps = epley(280, 5)
        // A single heavier than his reps predict: the single, at the weight lifted, not Epley's thirtieth more.
        assertEquals(Rated(330, true), rated(squats(0L to Triple(3, 5, 280), 7L to Triple(1, 1, 330))))
        // A light programmed single never pulls him under what his reps show.
        assertEquals(Rated(reps, false), rated(squats(0L to Triple(3, 5, 280), 7L to Triple(10, 1, 290))))
        // A tie goes to the single: it is the same kind of number the curve is drawn from.
        assertEquals(Rated(reps, true), rated(squats(0L to Triple(3, 5, 280), 7L to Triple(1, 1, reps))))
        // Only the last 90 days count, as before.
        assertEquals(Rated(reps, false), rated(squats(0L to Triple(1, 1, 400), 100L to Triple(3, 5, 280))))
        assertEquals("Tested 1RM 330 lb", Rated(330, true).what)
        assertEquals("Estimated 1RM 327 lb", Rated(327, false).what)
    }

    @Test fun theStandingSaysWhichNumberItRanks() {
        val maxed = idle.at(now) { Commands.quickLog(it, "Squat", 1, 1, 400, now) }
        assertEquals(Rated(400, true), maxed.ratedLifts()[NormLift.SQUAT])
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(maxed, "squat", {}, {}, birthYear = 1992, today = Demo.today, initialView = 2) } }
        rule.onNodeWithText("Tested 1RM 400 lb, more than", substring = true).performScrollTo().assertExists()
        rule.onNodeWithText("Yours is your heaviest single", substring = true).assertExists()
    }

    @Test fun theStrengthScreenNamesEachLiftsNumber() {
        val maxed = idle.at(now) { Commands.quickLog(it, "Squat", 1, 1, 400, now) }
        rule.setContent { GzTheme(Palettes.light) { StrengthScreen(maxed, false, 1992, Demo.today, {}, {}, {}, {}) } }
        rule.onNodeWithText("Tested 1RM 400 lb").assertExists()
        rule.onNodeWithText("Estimated 1RM ${maxed.ratedLifts().getValue(NormLift.BENCH).lb} lb").assertExists()
    }

    /** Every content description and text on screen. */
    private fun descriptions(root: androidx.compose.ui.semantics.SemanticsNode): List<String> {
        fun all(n: androidx.compose.ui.semantics.SemanticsNode): List<androidx.compose.ui.semantics.SemanticsNode> = listOf(n) + n.children.flatMap(::all)
        return all(root).flatMap { n -> n.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty() + n.config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text } }
    }

    private fun androidx.compose.ui.test.junit4.ComposeContentTestRule.onAllNodesWithLabel(word: String) =
        descriptions(onRoot().fetchSemanticsNode()).filter { it.startsWith("$word 1RM") }
}
