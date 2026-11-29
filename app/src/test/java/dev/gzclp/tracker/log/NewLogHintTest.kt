package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

/** "Your recent sets say you can lift more" only when the lifter's own sets or weight edits say so, never from starting weights. */
class NewLogHintTest {
    private val now = OffsetDateTime.parse("2026-11-24T10:00:00-08:00")
    private val rest = Tier.entries.associateWith { it.defaultRestSec }

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    /** A new log on [program] from these 5RMs, with every other exercise given a starting weight. */
    private fun newLog(program: String, rm: Map<Lift, Int>): AppState {
        var s = AppState.fold(Commands.setup(rm, program).mapIndexed { i, e -> Entry(i + 1L, now, e) })
        for (d in s.program.days) for (ex in s.exercises(d)) if (ex.weight == null) s = s.then { Commands.startingWeight(it, ex, 60) }
        return s
    }

    /** Every hint [s] would show or auto-apply, as "day exercise tier: plan -> offered". */
    private fun hints(s: AppState): List<String> = s.program.days.flatMap { d ->
        s.exercises(d).mapNotNull { ex ->
            val offered = s.strengthSuggestion(ex)
            if (offered != null && s.shouldSuggest(ex, offered)) "${d.id} ${ex.id} ${ex.tier}: ${ex.weight} -> $offered" else null
        } + s.adaptSessionStartEvents(d).map { "${d.id} auto-adapt $it" }
    }

    private val fiveRms = (45..405 step 5).map { mapOf(Lift.SQUAT to it + 60, Lift.BENCH to it, Lift.DEADLIFT to it + 100, Lift.OHP to (it * 2 / 3).coerceAtLeast(45)) }

    @Test fun aNewLogShowsNoHintOnAnyProgramOrLift() {
        val found = Programs.all.flatMap { p -> fiveRms.flatMap { rm -> hints(newLog(p.id, rm)).map { "${p.id} $rm $it" } } }
        assertTrue(found.take(10).joinToString("\n"), found.isEmpty())
    }

    @Test fun theReportedLogShowsNoHintOnOverheadPress() {
        // The onboarding report: the default 5RMs, Overhead press T2 on GZCLP offered more than its 65 lb starting weight.
        val s = newLog(Programs.GZCLP, mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 100))
        val ohp = s.program.days.flatMap { s.exercises(it) }.filter { it.id == "ohp" }
        assertTrue(ohp.isNotEmpty())
        for (ex in ohp) assertNull("${ex.tier} ${ex.weight}", s.strengthSuggestion(ex)?.takeIf { s.shouldSuggest(ex, it) })
    }

    /** One session of [s]'s next day, every set at the prescribed weight and reps. */
    private fun asPrescribed(s0: AppState): AppState {
        var s = s0.then { Commands.start(it, now) }
        for (ex in s.sessionExercises()) for (i in 1..ex.scheme.sets) s = s.then { Commands.logSet(it, ex, i, ex.scheme.reps, ex.weight!!, now, rest) }
        return s.then { Commands.end(it, now.plusMinutes(50), null) }
    }

    private val reported = mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 100)
    private fun benchT2(s: AppState) = s.exercises(s.program.day("A1")!!).first { it.id == "bench" }

    @Test fun oneSessionAsPrescribedOffersNothingMoreOnTheLiftsItLogged() {
        for (p in Programs.all) {
            val before = newLog(p.id, reported)
            val done = before.exercises(before.nextDay).map { it.id to it.tier }.toSet()
            val after = asPrescribed(before)
            val same = after.program.days.flatMap { after.exercises(it) }.filter { (it.id to it.tier) in done }
                .filter { ex -> after.strengthSuggestion(ex)?.let { after.shouldSuggest(ex, it) } == true }
            assertTrue("${p.id}: $same", same.isEmpty())
        }
    }

    @Test fun setsThatSupportMoreStillShowTheHint() {
        // Bench T2 105 lb 3x10 done at RPE 4 is a 161 lb 1RM: 115 lb for 3x10 at 2 in reserve, a step over the 110 lb it progresses to.
        var s = newLog(Programs.GZCLP, reported).then { Commands.start(it, now) }
        val bench = s.sessionExercises().first { it.id == "bench" }
        assertEquals(105, bench.weight)
        for (i in 1..3) s = s.then { Commands.logSet(it, bench, i, 10, 105, now, rest, rpe = 4.0) }
        s = s.then { Commands.end(it, now.plusMinutes(50), null) }
        assertEquals(110, benchT2(s).weight)
        assertEquals(115, s.strengthSuggestion(benchT2(s)))
        assertTrue(s.shouldSuggest(benchT2(s), 115))
        assertEquals(115, s.adaptSessionStartEvents(s.program.day("A1")!!).filterIsInstance<ProgressionEvent>().single { it.exercise == "bench" }.toWeight)
    }

    @Test fun theHintNeedsTheLiftersOwnSetsToReachOneFullStep() {
        // Bench T2 105 lb with a 5 lb step: the hint needs the lifter's own 1RM to round to 110 lb at 3x10, so at least 107.5 x 1.4 = 150.5 lb.
        val s = newLog(Programs.GZCLP, reported)
        fun offered(own: Double) = s.copy(strength = s.strength.observeSession("bench", own)).let { st -> st.strengthSuggestion(benchT2(st))?.takeIf { st.shouldSuggest(benchT2(st), it) } }
        assertEquals(110, offered(150.6))
        assertNull(offered(150.3))
    }
}
