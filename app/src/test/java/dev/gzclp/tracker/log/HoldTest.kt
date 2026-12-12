package dev.gzclp.tracker.log

import dev.gzclp.tracker.account.Lifts
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Cycle
import dev.gzclp.tracker.engine.Descriptions
import dev.gzclp.tracker.engine.Equipment
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.form.Motions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

/** Holds (issue 187, item 13): one set is a weight and the seconds held, and no reader scores it as a lift. */
class HoldTest {
    private val now = OffsetDateTime.parse("2026-12-06T09:30:00-08:00")
    private val rest = Tier.entries.associateWith { it.defaultRestSec }

    private fun AppState.then(at: OffsetDateTime = now, build: (AppState) -> List<Event>): AppState =
        build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, at, e)) }

    private fun started() = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        .then { Commands.logBodyWeight(it, null, now.minusDays(1), 180.0) }

    private fun plank(weight: Int, seconds: Int) = SetLogged("s1", "plank", "custom", "1x40", 1, 0, 0, 0, weight, false, seconds = seconds, targetSeconds = 40)

    /** A move named "... hold" or "... hang" is a hold, as are the named few whose names do not say so, and nothing else is. */
    @Test fun everyHoldInTheCatalogIsFlaggedWithEverythingAMoveHas() {
        val unnamed = setOf("plank", "side_plank", "wall_sit", "l_sit")
        for (m in Catalog.all) assertEquals(m.id, m.name.endsWith(" hold") || m.name.endsWith(" hang") || m.id in unnamed, m.id in Catalog.hold)
        assertEquals(10, Catalog.hold.size)
        for (id in Catalog.hold) {
            assertEquals(id, Equipment.Bodyweight, equipmentOf(id))
            assertNotNull(id, Muscles.of(id))
            assertNotNull(id, Descriptions.of(id))
            assertTrue(id, Motions.known(id))
        }
    }

    @Test fun aQuickLoggedHoldWritesItsSecondsAndNoReps() {
        val oneOff = Commands.quickLog(started(), "Plank", 1, 45, 25, now).filterIsInstance<OneOff>().single()
        val set = oneOff.asSet()
        assertEquals(listOf(45, 45, 0, 0, 25), listOf(set.seconds, set.targetSeconds, set.actualReps, set.targetReps, set.weight))
        assertEquals(25.0, set.addedLb)
        val line = LogCodec.encode(Entry(1, now, oneOff))
        assertTrue(line, line.contains("\"actual_reps\":0,") && line.endsWith("\"seconds\":45}"))
        assertEquals("45 s", set.reps)
    }

    /** A side plank is held one side at a time: one weight, the seconds on each side, and the lower side as the set's seconds. */
    @Test fun aQuickLoggedSidePlankWritesEachSidesSecondsAndTheLower() {
        val oneOff = Commands.quickLog(started(), "Side plank", 1, 45, 0, now, right = 40).filterIsInstance<OneOff>().single()
        val set = oneOff.asSet()
        assertEquals(listOf(45, 40, 40, 0), listOf(set.left, set.right, set.seconds, set.actualReps))
        val line = LogCodec.encode(Entry(1, now, oneOff))
        assertTrue(line, line.contains("\"actual_reps\":0,") && line.endsWith("\"left\":45,\"right\":40,\"seconds\":40}"))
        assertEquals("45 s L, 40 s R", set.reps)
    }

    @Test fun aQuickLogHoldsUpToTenMinutes() {
        assertTrue(Commands.quickLog(started(), "Plank", 1, 600, null, now).isNotEmpty())
        assertTrue(Commands.quickLog(started(), "Plank", 1, 601, null, now).isEmpty())
        assertTrue(Commands.quickLog(started(), "Push-up", 1, 101, null, now).isEmpty())
    }

    /** 3.5 ignores keys it does not know: it reads a hold as 0 reps of 0, which is never short and scores nothing. */
    @Test fun aReaderThatIgnoresTheSecondsScoresNothing() {
        val set = Commands.quickLog(started(), "Plank", 1, 45, 25, now).filterIsInstance<OneOff>().single().asSet()
        val asOld = LogCodec.decode(LogCodec.encode(Entry(1, now, set)).replace(",\"seconds\":45,\"target_seconds\":45", ""))!!.event as SetLogged
        assertEquals(listOf(0, 0), listOf(asOld.actualReps, asOld.targetReps))
        assertFalse(asOld.short)
        assertEquals(0, asOld.estimate(emptyMap(), 180.0))
        assertNull(best(now, listOf(asOld), emptyMap(), 180.0))
    }

    /** A set line as a phone wrote it before the plank was a hold: a custom "plank" with [reps] and no seconds. */
    private fun oldPlank(session: String, index: Int, reps: Int, weight: Int) =
        """{"v":2,"seq":7,"ts":"2026-11-02T18:45:10-08:00","type":"set","session_id":"$session","exercise":"plank","tier":"custom","stage":"3x60","set_index":$index,"target_reps":60,"actual_reps":$reps,"target_weight":0,"weight":$weight,"amrap":false}"""

    /** [this] with a finished workout [id] at [at] read from the log: its start, the [sets] lines, its end. */
    private fun AppState.read(id: String, at: OffsetDateTime, vararg sets: String): AppState {
        val ts = LogCodec.TS.format(at)
        val start = """{"v":2,"seq":1,"ts":"$ts","type":"session_start","session_id":"$id","program":"gzclp","day":"A1","mode":"program","counts":true}"""
        val end = """{"v":2,"seq":1,"ts":"$ts","type":"session_end","session_id":"$id","program":"gzclp","day":"A1","started_at":"$ts","duration_sec":600}"""
        return (listOf(start) + sets + end).fold(this) { s, line -> s.apply(LogCodec.decode(line)!!.copy(seq = s.lastSeq + 1)) }
    }

    /** A hold has no reps, so a count logged against it before it was a hold was seconds: it reads as them, and the line stays as written. */
    @Test fun anOldPlankLineReadsAsSecondsAndStaysAsWritten() {
        val old = oldPlank("s1794191725", 1, 60, 0)
        assertEquals("60 s", started().read("s1794191725", now.minusDays(1), old).sessions.single().sets.single().reps)
        assertEquals(old, LogCodec.encode(LogCodec.decode(old)!!))
    }

    /** Old lines and new ones on a hold: the friend row, the chart and the record read their seconds, and nothing scores a lift. */
    @Test fun oldHoldLinesAreHoldsToEveryReader() {
        val earlier = started().read("s1", now.minusDays(2), oldPlank("s1", 1, 60, 0))
        val s = earlier.read("s2", now.minusDays(1), oldPlank("s2", 1, 50, 25), LogCodec.encode(Entry(1, now, plank(25, 45).copy(sessionId = "s2", setIndex = 2))))
        val rows = Lifts.rows(s, now).filter { it.exercise == "plank" }
        assertEquals(listOf(listOf(0, 60, 1, 0), listOf(25, 50, 2, 0)), rows.map { listOf(it.topWeight, it.topReps, it.sets, it.e1rm) })
        val log = s.exerciseLogs().single { it.id == "plank" }
        assertEquals(listOf(60 to 0, 50 to 25), log.holds().map { it.topReps to it.topWeight })
        assertTrue(log.bests.isEmpty())
        assertNull(log.recentBestSet())
        assertNull(s.pastBest("plank"))
        assertNull(s.strength.estimates["plank"])
        assertEquals(listOf(true, false), s.sessions.last().sets.map { it.short })
        val first = earlier.sessions.single().sets
        assertFalse(holdRecord(first, 0, 60))
        assertTrue(holdRecord(first, 0, 61))
        assertEquals(2, s.muscleWork(now.minusDays(1).toLocalDate(), now.minusDays(1).toLocalDate())[Muscle.ABS]?.sets)
    }

    @Test fun aRecordIsAHoldNoEarlierOneMatchedForWeightAndTime() {
        val earlier = listOf(plank(25, 40))
        assertFalse(holdRecord(emptyList(), 25, 40))
        assertFalse(holdRecord(earlier, 25, 40))
        assertFalse(holdRecord(earlier, 20, 30))
        assertTrue(holdRecord(earlier, 25, 41))
        assertTrue(holdRecord(earlier, 30, 20))
        assertFalse(holdRecord(earlier + plank(30, 60), 30, 45))
    }

    /** No estimate, best set or matchup; the muscle map, the friends row and the week count each set once. */
    @Test fun statsCountAHoldAsSetsAndScoreNoLift() {
        val s = started().then { Commands.quickLog(it, "Plank", 3, 45, 25, now) }
        val log = s.exerciseLogs().single { it.id == "plank" }
        assertTrue(log.bests.isEmpty())
        assertNull(log.recentBestSet())
        assertEquals(listOf(45 to 25), log.holds().map { it.topReps to it.topWeight })
        assertEquals("45 s", log.holds().single().reps)
        val row = Lifts.rows(s, now.plusDays(1)).single { it.exercise == "plank" }
        assertEquals(listOf(25, 45, 3, 0), listOf(row.topWeight, row.topReps, row.sets, row.e1rm))
        assertEquals(3, s.muscleWork(now.toLocalDate(), now.toLocalDate())[Muscle.ABS]?.sets)
        assertNull(s.pastBest("plank"))
    }

    /** In a split a hold's weeks are seconds at one weight; holding every heavy-week target adds the cycle bump. */
    @Test fun aSplitHoldGoesUpInSecondsThenInWeight() {
        var s = started().then { Commands.copySplit(it, "full_body", "Core") }
        val split = s.customPrograms.keys.single()
        s = s.then { Commands.chooseProgram(it, split) }
        for (day in s.program.days) {
            for (slot in day.slots) s = s.then { Commands.removeSplitExercise(it, split, day.id, slot.ex) }
            s = s.then { Commands.addSplitExercise(it, split, day.id, "Plank") }
        }
        assertEquals(Wave.HOLD, s.program.days.first().slots.single().wave)
        while (true) {
            val ex = Commands.missingWeight(s) ?: break
            s = s.then { Commands.startingWeight(it, ex, 0) }
        }
        val targets = mutableListOf<Pair<Int, Int?>>()
        for (week in 0..2) {
            val at = now.plusDays(week * 2L)
            s = s.then(at) { Commands.start(it, at) }
            val ex = s.sessionExercises().single()
            targets += ex.scheme.reps to ex.weight
            for (i in 1..ex.scheme.sets) s = s.then(at) { Commands.logSet(it, ex, i, ex.scheme.reps, ex.weight ?: 0, at, rest) }
            s = s.then(at.plusMinutes(10)) { Commands.end(it, at.plusMinutes(10), null) }
        }
        assertEquals(listOf(30 to 0, 40 to 0, 50 to 0), targets)
        val c = s.custom.entries.single { it.key.first == "plank" }.value
        assertEquals(listOf(Cycle.weight(c, s.step("plank")), c.week), listOf(5, 0))
        assertEquals(50, s.sessions.last().sets.first().targetSeconds)
    }
}
