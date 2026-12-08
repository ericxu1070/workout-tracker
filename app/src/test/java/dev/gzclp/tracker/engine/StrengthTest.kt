package dev.gzclp.tracker.engine

import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.ExerciseMeta
import dev.gzclp.tracker.log.ProgressionEvent
import dev.gzclp.tracker.log.SessionEnd
import dev.gzclp.tracker.log.SessionStart
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.StrengthState
import dev.gzclp.tracker.log.adaptSessionStartEvents
import dev.gzclp.tracker.log.shouldSuggest
import dev.gzclp.tracker.log.strengthModel
import dev.gzclp.tracker.log.strengthSuggestion
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

class StrengthTest {

    private val now = OffsetDateTime.parse("2026-11-24T10:00:00-08:00")

    @Test
    fun ohpScenarioYieldsT1Suggestion110Or115() {
        val freshState = StrengthState().observeManualEdit("ohp", 95.0, 10)
        val freshSuggestion = freshState.suggest("ohp", reps = 3, targetRir = 2.0)
        assertEquals(115, freshSuggestion)

        val baseline = e1rm(105.0, 3, 2.0)
        val updatedState = StrengthState().observeSession("ohp", baseline)
            .observeManualEdit("ohp", 95.0, 10)
        val updatedSuggestion = updatedState.suggest("ohp", reps = 3, targetRir = 2.0)
        assertEquals(110, updatedSuggestion)

        val entries = listOf(
            Entry(1, now.minusDays(2), ProgressionEvent("ohp", "t1", "initial", toWeight = 105, toStage = "5x3+")),
            Entry(2, now.minusDays(1), ProgressionEvent("ohp", "t2", "manual_edit", toWeight = 95, toStage = "3x10")),
        )
        val replayed = dev.gzclp.tracker.log.AppState.fold(entries).strengthModel()
        val replayedSuggestion = replayed.suggest("ohp", reps = 3, targetRir = 2.0)
        assertNotNull(replayedSuggestion)
        assertTrue("Expected 110 or 115 but was $replayedSuggestion", replayedSuggestion in listOf(110, 115))
    }

    @Test
    fun asymmetricEmaRisesFastAndDropsSlower() {
        val baseline = 100.0

        val up = updateEma(baseline, 150.0, alphaUp = 0.4, alphaDown = 0.15)
        assertEquals(120.0, up, 0.001)

        val down = updateEma(up, 70.0, alphaUp = 0.4, alphaDown = 0.15)
        assertEquals(112.5, down, 0.001)

        var state = StrengthState().observeSession("squat", 100.0)
        state = state.observeSession("squat", 150.0)
        assertEquals(120.0, state.estimate("squat")!!, 0.001)
        state = state.observeSession("squat", 70.0)
        assertEquals(112.5, state.estimate("squat")!!, 0.001)

        assertTrue(Math.abs(up - baseline) > Math.abs(down - up))
    }

    @Test
    fun rpeHandlingRirEqualsTenMinusRpe() {
        assertEquals(2.0, rirForSet(8.0, false), 0.001)
        assertEquals(1.5, rirForSet(8.5, false), 0.001)
        assertEquals(1.0, rirForSet(9.0, true), 0.001)
        assertEquals(0.0, rirForSet(10.0, false), 0.001)

        assertEquals(0.0, rirForSet(null, amrap = true), 0.001)
        assertEquals(2.0, rirForSet(null, amrap = false), 0.001)

        val load = 200.0
        val reps = 5
        assertEquals(200.0 * (1.0 + 7.0 / 30.0), e1rm(load, reps, rirForSet(8.0, false)), 0.001)

        assertEquals(200.0 * (1.0 + 5.0 / 30.0), e1rm(load, reps, rirForSet(10.0, false)), 0.001)
    }

    @Test
    fun oneRepToFailureIsTheLoadItself() {
        assertEquals(300.0, e1rm(300.0, 1, rirForSet(10.0, false)), 0.001)
        assertEquals(300.0, e1rm(300.0, 1, rirForSet(null, true)), 0.001)
        assertEquals(330.0, e1rm(300.0, 1, rirForSet(8.0, false)), 0.001)
        assertEquals(330.0, e1rm(300.0, 1, rirForSet(null, false)), 0.001)
        assertEquals(300, suggestLoad(300.0, 1, 0.0))
    }

    @Test
    fun setsOverTwelveRepsIgnored() {
        assertEquals(0.0, e1rm(100.0, 13, 0.0), 0.001)
        assertEquals(0.0, e1rm(100.0, 15, 2.0), 0.001)
        assertEquals(0.0, e1rm(100.0, 20, 0.0), 0.001)

        assertTrue(e1rm(100.0, 12, 0.0) > 0.0)

        val entries = listOf(
            Entry(1, now, SessionStart("s1", "gzclp", "A1")),
            Entry(2, now, SetLogged("s1", "lat_pulldown", "t3", "3x15+", 1, 15, 15, 100, 100, false)),
            Entry(3, now, SetLogged("s1", "lat_pulldown", "t3", "3x15+", 2, 15, 13, 100, 100, false)),
            Entry(4, now, SessionEnd("s1", "gzclp", "A1", now.toString(), 3600)),
        )
        val model = dev.gzclp.tracker.log.AppState.fold(entries).strengthModel()
        assertNull(model.estimate("lat_pulldown"))
    }

    @Test
    fun manualEditPropagatesToSiblingTier() {
        val entries = listOf(
            Entry(1, now, ProgressionEvent("bench", "t2", "manual_edit", toWeight = 155, toStage = "3x8")),
        )
        val model = dev.gzclp.tracker.log.AppState.fold(entries).strengthModel()

        assertEquals(175, model.suggest("bench", reps = 3, targetRir = 2.0))

        assertEquals(145, model.suggest("bench", reps = 10, targetRir = 3.0))

        assertEquals(130, model.suggest("bench", reps = 15, targetRir = 3.0))
    }

    @Test
    fun chipThresholdExceedsByAtLeastOneIncrement() {
        val fiveRm = mapOf(Lift.BENCH to 165, Lift.SQUAT to 225)
        val setupEvents = Commands.setup(fiveRm, Programs.GZCLP)
        var seq = 0L
        val entries = setupEvents.map { Entry(++seq, now, it) }.toMutableList()

        entries.add(Entry(++seq, now, ProgressionEvent("bench", "t2", "manual_edit", fromWeight = 105, toWeight = 185, toStage = "3x8")))

        val appState = dev.gzclp.tracker.log.AppState.fold(entries)
        val dayA2 = appState.program.day("A2")!!
        val benchEx = appState.exercises(dayA2).first { it.id == "bench" }
        val suggestion = appState.strengthSuggestion(benchEx)
        assertNotNull(suggestion)
        assertEquals(185, suggestion)
        assertTrue(appState.shouldSuggest(benchEx, suggestion!!))
    }

    @Test
    fun autoAdaptWeightsAtSessionStart() {
        val fiveRm = mapOf(Lift.OHP to 125, Lift.SQUAT to 225)
        val setupEvents = Commands.setup(fiveRm, Programs.GZCLP)
        var seq = 0L
        val entries = setupEvents.map { Entry(++seq, now, it) }.toMutableList()

        entries.add(Entry(++seq, now, ProgressionEvent("ohp", "t2", "manual_edit", fromWeight = 80, toWeight = 95, toStage = "3x10")))
        val appState = dev.gzclp.tracker.log.AppState.fold(entries)

        val dayB1 = appState.program.day("B1")!!
        val adaptEvents = appState.adaptSessionStartEvents(dayB1)
        assertFalse(adaptEvents.isEmpty())
        val ohpAdapt = adaptEvents.filterIsInstance<ProgressionEvent>().firstOrNull { it.exercise == "ohp" }
        assertNotNull(ohpAdapt)
        assertEquals(ChangeKind.MANUAL_EDIT.id, ohpAdapt!!.kind)
        assertEquals(105, ohpAdapt.fromWeight)
        assertEquals(110, ohpAdapt.toWeight)
    }

    @Test
    fun manualEditDownAfterAStrongSessionLowersTheModel() {
        val fiveRm = mapOf(Lift.SQUAT to 245, Lift.BENCH to 175, Lift.DEADLIFT to 295, Lift.OHP to 115)
        var state = AppState.fold(Commands.setup(fiveRm, Programs.GZCLP).mapIndexed { i, e -> Entry(i.toLong(), now, e) })
        val day = state.nextDay
        state = Commands.startOpen(state, now).fold(state) { s, e -> s.apply(Entry(50, now, e)) }
        val squat = state.exercises(day).first { it.id == "squat" && it.tier == Tier.T1 }
        state = Commands.logSet(state, squat, 1, 5, 300, now, emptyMap()).fold(state) { s, e -> s.apply(Entry(51, now, e)) }
        state = Commands.end(state, now.plusMinutes(30), null).fold(state) { s, e -> s.apply(Entry(52, now, e)) }
        val strong = state.strengthModel().estimate("squat")!!
        val t1 = state.exercises(day).first { it.id == "squat" && it.tier == Tier.T1 }
        state = Commands.editWeight(state, t1, 150).fold(state) { s, e -> s.apply(Entry(53, now, e)) }
        val after = state.strengthModel().estimate("squat")!!
        assertTrue("a lower manual edit lowers the estimate ($after < $strong)", after < strong)
    }

    @Test
    fun aWeakSessionOffersNothingBelowThePlan() {
        val fiveRm = mapOf(Lift.SQUAT to 245, Lift.BENCH to 175, Lift.DEADLIFT to 295, Lift.OHP to 115)
        var state = AppState.fold(Commands.setup(fiveRm, Programs.GZCLP).mapIndexed { i, e -> Entry(i.toLong(), now, e) })
        val day = state.nextDay
        state = Commands.start(state, now).fold(state) { s, e -> s.apply(Entry(50, now, e)) }
        val squat = state.exercises(day).first { it.id == "squat" && it.tier == Tier.T1 }
        for (i in 1..5) state = Commands.logSet(state, squat, i, 1, squat.weight!!, now, emptyMap()).fold(state) { s, e -> s.apply(Entry(50L + i, now, e)) }
        state = Commands.end(state, now.plusMinutes(30), null).fold(state) { s, e -> s.apply(Entry(60, now, e)) }
        val ex = state.exercises(day).first { it.id == "squat" && it.tier == Tier.T1 }
        val offer = state.strengthSuggestion(ex)
        assertFalse("offered $offer lb against a plan of ${ex.weight}", offer != null && state.shouldSuggest(ex, offer))
        assertTrue(state.adaptSessionStartEvents(day).none { it is ProgressionEvent && it.exercise == "squat" && it.tier == Tier.T1.id })
    }
}
