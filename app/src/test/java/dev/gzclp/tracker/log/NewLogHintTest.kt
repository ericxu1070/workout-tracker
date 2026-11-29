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

    /** One session of [s0]'s next day, every set at the prescribed weight and reps, or as [sets] logs it. */
    private fun session(s0: AppState, sets: (Exercise, Int) -> Pair<Int, Double?> = { ex, _ -> ex.scheme.reps to null }): AppState {
        var s = s0.then { Commands.start(it, now) }
        for (ex in s.sessionExercises()) for (i in 1..ex.scheme.sets) {
            val (reps, rpe) = sets(ex, i)
            s = s.then { Commands.logSet(it, ex, i, reps, ex.weight!!, now, rest, rpe) }
        }
        return s.then { Commands.end(it, now.plusMinutes(50), null) }
    }

    private val reported = mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 100)
    private fun AppState.ex(day: String, id: String, tier: Tier) = exercises(program.day(day)!!).first { it.id == id && it.tier == tier }
    private fun AppState.offered(ex: Exercise) = strengthSuggestion(ex)?.takeIf { shouldSuggest(ex, it) }

    @Test fun oneSessionAsPrescribedShowsNoHintAnywhere() {
        val found = Programs.all.flatMap { p -> fiveRms.flatMap { rm -> hints(session(newLog(p.id, rm))).map { "${p.id} $rm $it" } } }
        assertTrue(found.take(10).joinToString("\n"), found.isEmpty())
    }

    @Test fun beatingT1OffersT2MoreByTheSameMargin() {
        // GZCLP A1 squat T1 is 190 lb 5x3+, A2 squat T2 145 lb 3x10, a 10 lb step.
        val start = newLog(Programs.GZCLP, reported)
        assertEquals(190, start.ex("A1", "squat", Tier.T1).weight)
        assertEquals(145, start.ex("A2", "squat", Tier.T2).weight)
        // 5 reps on the 3+ set: 190 x 5 to failure over 190 x 3 to failure is 1.06, and 145 x 1.06 is 155.
        val reps = session(start) { ex, i -> (if (ex.id == "squat" && i == ex.scheme.sets) 5 else ex.scheme.reps) to null }
        assertEquals(155, reps.offered(reps.ex("A2", "squat", Tier.T2)))
        // 4 reps beat it by 1.03: 150 lb, under one step, so nothing.
        val oneMore = session(start) { ex, i -> (if (ex.id == "squat" && i == ex.scheme.sets) 4 else ex.scheme.reps) to null }
        assertNull(oneMore.offered(oneMore.ex("A2", "squat", Tier.T2)))
        // RPE 7 entered on every set: the 3+ set had 3 in reserve, not 0, a margin of 1.09, so 160 lb.
        val easy = session(start) { ex, _ -> ex.scheme.reps to (if (ex.id == "squat") 7.0 else null) }
        assertEquals(160, easy.offered(easy.ex("A2", "squat", Tier.T2)))
        // Bench T2 done as written that day offers nothing.
        assertNull(reps.offered(reps.ex("A1", "bench", Tier.T2)))
    }

    @Test fun setsThatSupportMoreStillShowTheHint() {
        // Bench T2 105 lb 3x10 at RPE 4 beats 3x10 at 2 in reserve by 1.10; it progresses to 110 lb, and 110 x 1.10 rounds to 120,
        // which the 1RM estimate caps at 115.
        val s = session(newLog(Programs.GZCLP, reported)) { ex, _ -> ex.scheme.reps to (if (ex.id == "bench") 4.0 else null) }
        val bench = s.ex("A1", "bench", Tier.T2)
        assertEquals(110, bench.weight)
        assertEquals(115, s.offered(bench))
        assertEquals(115, s.adaptSessionStartEvents(s.program.day("A1")!!).filterIsInstance<ProgressionEvent>().single { it.exercise == "bench" }.toWeight)
    }

    @Test fun theHintNeedsTheMarginToReachOneFullStep() {
        // Bench T2 105 lb with a 5 lb step: 105 x margin has to round to 110, so the margin has to reach 107.5 / 105 = 1.0238.
        val s = newLog(Programs.GZCLP, reported)
        fun offered(margin: Double) = s.copy(strength = s.strength.observeMargin("bench", Tier.T2.id, margin)).let { it.offered(it.ex("A1", "bench", Tier.T2)) }
        assertEquals(110, offered(1.024))
        assertNull(offered(1.023))
    }

    @Test fun takingTheOfferUsesUpTheMargin() {
        // Bench 5RM 300: T2 is 200 lb by A1's second turn, and 6 reps on A2's bench T1 3+ set offers it 205.
        var s = session(newLog(Programs.GZCLP, mapOf(Lift.SQUAT to 225, Lift.BENCH to 300, Lift.DEADLIFT to 275, Lift.OHP to 100)))
        s = session(session(s)) { ex, i -> (if (ex.id == "bench" && i == ex.scheme.sets) 6 else ex.scheme.reps) to null }
        val offer = s.offered(s.ex("A1", "bench", Tier.T2))
        assertEquals(205, offer)
        val taken = s.then { Commands.editWeight(it, it.ex("A1", "bench", Tier.T2), offer!!) }
        assertEquals(205, taken.ex("A1", "bench", Tier.T2).weight)
        assertNull("offered again with no new sets", taken.offered(taken.ex("A1", "bench", Tier.T2)))
        val adapted = s.then { it.adaptSessionStartEvents(it.program.day("A1")!!) }
        assertEquals(205, adapted.ex("A1", "bench", Tier.T2).weight)
        assertTrue(adapted.adaptSessionStartEvents(adapted.program.day("A1")!!).isEmpty())
    }
}
