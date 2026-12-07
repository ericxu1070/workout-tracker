package dev.gzclp.tracker.log

import dev.gzclp.tracker.account.Lifts
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

/** One-sided moves (issue 187, item 14): one weight, reps on the left and on the right, read everywhere as the lower side. */
class OneSidedTest {
    private val now = OffsetDateTime.parse("2026-12-06T09:30:00-08:00")
    private val rest = Tier.entries.associateWith { it.defaultRestSec }

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    private fun started() = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        .then { Commands.logBodyWeight(it, null, now.minusDays(1), 180.0) }

    /** A move named "Single-..." or "One-..." is one-sided, as are the named few whose names do not say so (the side plank, a hold, is held one side at a time), and nothing else is. */
    @Test fun theCatalogFlagsTheMovesDoneOneLegAtATime() {
        val unprefixed = setOf("pistol_squat", "weighted_pistol_squat", "assisted_pistol_squat", "shrimp_squat", "bulgarian_split_squat", "side_plank")
        for (m in Catalog.all) assertEquals(m.id, m.name.startsWith("Single-") || m.name.startsWith("One-") || m.id in unprefixed, m.id in Catalog.oneSided)
        assertTrue(Catalog.oneSided.containsAll(unprefixed + "single_arm_dumbbell_curl" + "one_arm_pull_up"))
    }

    @Test fun aQuickLogOfASingleArmDumbbellCurlWritesTheLeftAndTheRight() {
        val set = Commands.quickLog(started(), "Single-arm dumbbell curl", 1, 12, 30, now, right = 10).filterIsInstance<SetLogged>().single()
        assertEquals("single_arm_dumbbell_curl", set.exercise)
        assertEquals(listOf(12, 10, 10, 30), listOf(set.left, set.right, set.actualReps, set.weight))
        assertTrue(LogCodec.encode(Entry(1, now, set)).endsWith("\"left\":12,\"right\":10}"))
    }

    @Test fun aQuickLogOfAOneSidedMoveWritesBothSidesOnOneLineReadAsTheLower() {
        val events = Commands.quickLog(started(), "Bulgarian split squat", 1, 10, 25, now, right = 8)
        val set = events.filterIsInstance<SetLogged>().single()
        assertEquals(listOf(10, 8, 8), listOf(set.left, set.right, set.actualReps))
        val line = LogCodec.encode(Entry(1, now, set))
        assertTrue(line, line.contains("\"actual_reps\":8,") && line.endsWith("\"left\":10,\"right\":8}"))
        assertEquals("10 L, 8 R", set.reps)
    }

    @Test fun theRightSideStartsFromTheLeftWhenNotGiven() {
        val set = Commands.quickLog(started(), "Shrimp squat", 1, 6, null, now).filterIsInstance<SetLogged>().single()
        assertEquals(listOf(6, 6, 6), listOf(set.left, set.right, set.actualReps))
    }

    /** An ordinary set and a custom move stay as they were: no side fields, the same bytes as 3.5 wrote. */
    @Test fun anOrdinarySetAndACustomMoveEncodeAsBefore() {
        val s = started()
        val curl = Commands.quickLog(s, "Barbell curl", 1, 10, 60, now, right = 4).filterIsInstance<SetLogged>().single()
        assertEquals(
            """{"v":2,"seq":1,"ts":"2026-12-06T09:30:00-08:00","type":"set","session_id":"s1796578200","exercise":"barbell_curl","tier":"custom","stage":"1x10","set_index":1,"target_reps":10,"actual_reps":10,"target_weight":0,"weight":60,"amrap":false}""",
            LogCodec.encode(Entry(1, now, curl)),
        )
        val custom = Commands.quickLog(s, "Single-leg wall sit", 1, 10, null, now, right = 4).filterIsInstance<SetLogged>().single()
        assertNull(custom.left)
        assertEquals(10, custom.actualReps)
    }

    /** A line from 3.5 and older has no sides: it decodes, prints its reps as one number, and encodes back byte for byte. */
    @Test fun anOldPistolSquatLineLoadsAndReadsAsBefore() {
        val old = """{"v":2,"seq":7,"ts":"2026-11-02T18:45:10-08:00","type":"set","session_id":"s1794191725","exercise":"pistol_squat","tier":"custom","stage":"3x10","set_index":1,"target_reps":10,"actual_reps":10,"target_weight":0,"weight":0,"amrap":false,"added_lb":0.0,"bodyweight_lb":180.0}"""
        val entry = LogCodec.decode(old)!!
        val set = entry.event as SetLogged
        assertEquals("10", set.reps)
        assertEquals(old, LogCodec.encode(entry))
    }

    /** 3.5 ignores keys it does not know, so it reads the line with no sides: its reps are the lower side, and so is its estimate. */
    @Test fun aReaderThatIgnoresTheSidesGetsTheLowerSide() {
        val set = Commands.quickLog(started(), "Bulgarian split squat", 1, 10, 25, now, right = 8).filterIsInstance<SetLogged>().single()
        val asOld = (LogCodec.decode(LogCodec.encode(Entry(1, now, set)).replace(",\"left\":10,\"right\":8", ""))!!.event as SetLogged)
        assertEquals(8, asOld.actualReps)
        assertEquals(set.estimate(emptyMap(), 180.0), asOld.estimate(emptyMap(), 180.0))
    }

    /** Estimates, the session's best set, the friends row and the muscle map all count a one-sided set once, on its lower side. */
    @Test fun statsScoreTheLowerSideAndCountOneSet() {
        val s = started().then { Commands.quickLog(it, "Bulgarian split squat", 1, 10, 25, now, right = 8) }
        val log = s.exerciseLogs().single { it.id == "bulgarian_split_squat" }
        val best = log.bests.single()
        assertEquals(8, best.topReps)
        assertEquals("10 L, 8 R", best.reps)
        assertEquals(epley(0.84 * 180 + 25, 8), best.e1rm)
        assertEquals("10 L, 8 R", log.recentBestSet()!!.text)
        val row = Lifts.rows(s, now.plusDays(1)).single { it.exercise == "bulgarian_split_squat" }
        assertEquals(listOf(25, 8, 1), listOf(row.topWeight, row.topReps, row.sets))
        assertEquals(1, s.sessions.single().sets.size)
    }
}
