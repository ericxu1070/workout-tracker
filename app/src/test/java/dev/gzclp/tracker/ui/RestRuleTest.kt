package dev.gzclp.tracker.ui

import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.SetKey
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

/** Which logged set starts a rest, and how the weekly volume bars scale. */
class RestRuleTest {
    private val now = OffsetDateTime.parse("2026-11-27T18:48:00-08:00")

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    private fun started(): AppState {
        var s = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        while (true) {
            val missing = Commands.missingWeight(s) ?: return s
            s = s.then { Commands.startingWeight(it, missing, 50) }
        }
    }

    @After fun reset() = OpenSessionManager.reset()

    /** Every set but the workout's last starts a rest; the last starts none, so End workout shows at once rather than Skip rest. */
    @Test fun theLastSetOfAWorkoutStartsNoRest() {
        var s = started().then { Commands.start(it, now) }
        val rows = s.sessionExercises().flatMap { ex -> (1..ex.scheme.sets).map { ex to it } }
        rows.dropLast(1).forEach { (ex, i) ->
            assertTrue("${ex.name} set $i", startsRest(s, SetKey(ex.id, ex.tier, i)))
            s = s.then { Commands.logSet(it, ex, i, ex.scheme.reps, ex.weight!!, now, emptyMap()) }
        }
        val (ex, i) = rows.last()
        assertFalse("the last set", startsRest(s, SetKey(ex.id, ex.tier, i)))
    }

    /** An open session counts its cards' rows, not the day's prescription: its last row starts no rest either. */
    @Test fun theLastRowOfAnOpenSessionStartsNoRest() {
        val idle = started()
        var s = idle.then { Commands.startOpen(it, now) }
        OpenSessionManager.start(fromToday = true, idle) {}
        val rows = OpenSessionManager.exercises.flatMap { o -> (1..o.setsCount).map { o.exercise to it } }
        rows.dropLast(1).forEach { (ex, i) ->
            assertTrue("${ex.name} set $i", startsRest(s, SetKey(ex.id, ex.tier, i)))
            s = s.then { Commands.logSet(it, ex, i, ex.scheme.reps, ex.weight ?: 100, now, emptyMap()) }
        }
        val (ex, i) = rows.last()
        assertFalse("the last row", startsRest(s, SetKey(ex.id, ex.tier, i)))
    }

    /** Pull at 25 of 10 draws a bar two and a half times Chest's 10 of 10, each with its tick at 10. */
    @Test fun aGroupPastItsTargetDrawsPastItsTick() {
        val bars = volumeBars(mapOf(MuscleGroup.Pull to 25, MuscleGroup.Chest to 10), emptyMap())
        assertEquals(1f to 0.4f, bars[MuscleGroup.Pull])
        assertEquals(0.4f to 0.4f, bars[MuscleGroup.Chest])
    }
}
