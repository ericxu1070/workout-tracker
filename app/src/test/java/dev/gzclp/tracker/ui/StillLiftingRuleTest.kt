package dev.gzclp.tracker.ui

import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.OffsetDateTime

/** A workout reads as left open once three hours pass after its newest set, or after its start while it has none. */
class StillLiftingRuleTest {
    private val start = OffsetDateTime.parse("2026-11-25T18:00:00-08:00")
    private val setup = Commands.setup(Lift.entries.associateWith { 100 }, Programs.GZCLP).fold(AppState()) { s, e -> s.apply(Entry(0, start, e)) }
    private val weighed = generateSequence(setup) { s ->
        Commands.missingWeight(s)?.let { ex -> Commands.startingWeight(s, ex, 50).fold(s) { st, e -> st.apply(Entry(0, start, e)) } }
    }.last()
    private val open = Commands.start(weighed, start).fold(weighed) { s, e -> s.apply(Entry(1, start, e)) }

    @Test fun withNoSetsTheStartCounts() {
        val a = open.active!!
        assertNull(stillLifting(a, start.plusHours(3)))
        assertEquals(start, stillLifting(a, start.plusHours(3).plusSeconds(1)))
    }

    @Test fun theNewestSetCounts() {
        val ex = open.exercises(open.active!!.day).first()
        val t = start.plusMinutes(50)
        val s = Commands.logSet(open, ex, 1, ex.scheme.reps, ex.weight!!, t, emptyMap()).fold(open) { st, e -> st.apply(Entry(2, t, e)) }
        assertNull(stillLifting(s.active!!, start.plusHours(3).plusSeconds(1)))
        assertNull(stillLifting(s.active!!, t.plusHours(3)))
        assertEquals(t, stillLifting(s.active!!, t.plusHours(3).plusSeconds(1)))
    }
}
