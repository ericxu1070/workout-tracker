package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.OffsetDateTime
import java.time.YearMonth

/** One session type: sets done off any workout are one-offs with no session, and no session is kept with no set. */
class OneOffTest {
    @get:Rule val tmp = TemporaryFolder()

    private val t0 = OffsetDateTime.parse("2026-11-09T07:30:00-08:00")
    private val day = t0.toLocalDate()
    private val file get() = File(tmp.root, "log.jsonl")

    private fun fold(vararg events: Pair<OffsetDateTime, Event>) = AppState.fold(events.mapIndexed { i, (t, e) -> Entry(i + 1L, t, e) })
    private fun pushUps(id: String, i: Int, reps: Int) = OneOff(id, "push_up", i, reps, 0, addedLb = 0.0, bodyweightLb = 180.0)
    private fun ts(t: OffsetDateTime) = LogCodec.TS.format(t)

    private fun store() = Store(file).apply {
        dispatch(t0) { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        while (true) {
            val ex = Commands.missingWeight(state.value) ?: break
            dispatch(t0) { Commands.startingWeight(it, ex, 50) }
        }
    }

    @Test fun oneOffsFoldIntoEntriesOfTheirOwnThatAClearTakesAway() {
        val lines = arrayOf(
            t0 to pushUps("o1", 1, 20),
            t0 to pushUps("o1", 2, 15),
            t0.plusMinutes(5) to OneOff("o2", "pull_up", 1, 8, 0),
            t0.plusMinutes(9) to pushUps("o1", 2, 18),
        )
        val s = fold(*lines)
        assertNull(s.active)
        assertTrue("no session started or ended", s.sessions.isEmpty())
        assertEquals(listOf("o1", "o2"), s.records.map { it.id })
        val o1 = s.oneOffs.getValue("o1")
        assertEquals("a later line for a set replaces it", listOf(20, 18), o1.sets.map { it.actualReps })
        assertEquals(listOf("2x20", "2x20"), o1.sets.map { it.stage })
        assertEquals(t0 to 0L, o1.startedAt to o1.durationSec)
        assertTrue(o1.quick)
        assertEquals(setOf("o2"), fold(*lines, t0.plusMinutes(10) to OneOffCleared("o1")).oneOffs.keys)
    }

    @Test fun deletingAOneOffOrItsOneExerciseClearsTheEntry() {
        val s = fold(t0 to pushUps("o1", 1, 20))
        assertEquals(listOf(OneOffCleared("o1")), Commands.delete(s, Deletion.Workout("o1")))
        assertEquals(listOf(OneOffCleared("o1")), Commands.delete(s, Deletion.Exercise("o1", "push_up", "custom")))
    }

    @Test fun aRemapRenamesAOneOffsExerciseLikeASets() {
        val s = fold(
            t0 to ExerciseDefine("towel_row", "Towel row", false),
            t0 to OneOff("o1", "towel_row", 1, 12, 0),
            t0.plusDays(1) to ExerciseRemap("towel_row", "inverted_row", bodyweight = true),
            t0.plusDays(2) to OneOff("o2", "towel_row", 1, 10, 0),
        )
        val renamed = s.oneOffs.getValue("o1").sets.single()
        assertEquals(listOf<Any?>("inverted_row", 0, 0.0, null), listOf(renamed.exercise, renamed.weight, renamed.addedLb, renamed.bodyweightLb))
        assertEquals("a line after the remap stays as written", "towel_row", s.oneOffs.getValue("o2").sets.single().exercise)
    }

    @Test fun aOneOffMarksTheStreakDayTrainedWhereAnOldQuickLogNever() {
        val quickDay = t0.plusDays(1)
        val s = fold(
            t0 to pushUps("o1", 1, 20),
            quickDay to SessionStart("s1", Programs.GZCLP, "A1", mode = "quick", counts = false),
            quickDay to SetLogged("s1", "pull_up", "custom", "1x8", 1, 8, 8, 0, 0, false),
            quickDay to SessionEnd("s1", Programs.GZCLP, "A1", ts(quickDay.minusMinutes(2)), 120, counts = false),
        )
        assertTrue(s.sessions.single().quick)
        assertTrue(streak(s, emptyList(), day).today.workout)
        assertFalse(streak(s, emptyList(), quickDay.toLocalDate()).today.workout)
    }

    @Test fun aOneOffIsATrainingDayAndLiftsButNeverAWorkout() {
        val s = fold(t0 to pushUps("o1", 1, 20), t0 to pushUps("o1", 2, 15))
        val w = s.week(mondayOf(day))
        assertEquals(0 to 0L, w.workouts to w.gymSec)
        assertEquals(setOf(day), w.days.keys)
        assertEquals(listOf("push_up"), w.lifts.map { it.exercise })
        assertEquals(2, s.muscleWork(day, day).getValue(Muscle.CHEST).sets)
        assertEquals(day, s.firstDay())
        assertEquals(20, s.exerciseLogs().single().bests.single().topReps)
    }

    @Test fun monthLeavesOneOffsOutOfItsSessionsAndAverageButMarksTheirDay() {
        val lines = (0..2).flatMap { i ->
            val at = t0.plusDays(i * 2L)
            listOf(
                at to SessionStart("s$i", Programs.GZCLP, "A1"),
                at.plusMinutes(5) to SetLogged("s$i", "squat", Tier.T1.id, "5x3+", 1, 3, 3, 200, 200, false),
                at.plusHours(1) to SessionEnd("s$i", Programs.GZCLP, "A1", ts(at), 3600),
                at.plusDays(1) to pushUps("o$i", 1, 20),
            )
        }
        val s = fold(*lines.toTypedArray())
        val m = monthStats(s.bouts(), YearMonth.from(day), day.plusDays(20))
        assertEquals(3 to 3600L, m.sessions to m.liftSec)
        assertEquals(listOf(Kind.LIFT), dayMix(s.bouts()).getValue(day.plusDays(1)).map { it.kind })
    }

    @Test fun clearingAFinishedWorkoutsLastSetDropsItStepByStepAsTheFoldDoes() {
        val entries = listOf(
            t0 to SessionStart("s1", Programs.GZCLP, "A1"),
            t0.plusMinutes(5) to SetLogged("s1", "squat", Tier.T1.id, "5x3+", 1, 3, 3, 200, 200, false),
            t0.plusHours(1) to SessionEnd("s1", Programs.GZCLP, "A1", ts(t0), 3600),
            t0.plusHours(2) to SetCleared("s1", "squat", Tier.T1.id, 1),
        ).mapIndexed { i, (t, e) -> Entry(i + 1L, t, e) }
        val stepped = entries.fold(AppState()) { s, e -> s.apply(e) }
        assertTrue(stepped.sessions.isEmpty())
        assertEquals(AppState.fold(entries).sessions, stepped.sessions)
    }

    @Test fun finishingWithNoSetDiscardsTheWorkout() {
        val s = store()
        val before = s.state.value
        s.dispatch(t0) { Commands.start(it, t0) }
        val id = s.state.value.active!!.id
        assertEquals(listOf(SessionDiscard(id)), s.dispatch(t0) { Commands.end(it, t0.plusMinutes(3), null) }.map { it.event })

        s.dispatch(t0) { Commands.start(it, t0.plusHours(1)) }
        val ex = s.state.value.sessionExercises().first()
        s.dispatch(t0) { Commands.logSet(it, ex, 1, ex.scheme.reps, ex.weight!!, t0.plusHours(1), emptyMap()) }
        s.dispatch(t0) { Commands.clearSet(it, ex, 1) }
        assertTrue(s.dispatch(t0) { Commands.end(it, t0.plusHours(2), null) }.single().event is SessionDiscard)

        s.dispatch(t0) { Commands.startTop(it, t0.plusHours(3)) }
        assertTrue(s.dispatch(t0) { Commands.endTop(it, t0.plusHours(3), 1800) }.single().event is SessionDiscard)

        val after = s.state.value
        assertNull(after.active)
        assertTrue(after.sessions.isEmpty())
        assertEquals(before.nextDay, after.nextDay)
        assertEquals(before.gz, after.gz)
        assertEquals(after, Store(file).state.value)
    }

    @Test fun anOldSessionEndedWithNoSetIsDroppedInTheFold() {
        val modes = listOf(null, "program", "open", "top", "quick")
        val lines = modes.flatMapIndexed { i, mode ->
            val at = t0.plusDays(i.toLong())
            val start = SessionStart("s$i", Programs.GZCLP, "A1", mode = mode ?: "program", counts = mode != "quick")
            listOf(at to start, at.plusMinutes(2) to SessionEnd("s$i", Programs.GZCLP, "A1", ts(at), 120, counts = if (mode == "quick") false else null))
        }
        val s = fold(*lines.toTypedArray())
        assertNull(s.active)
        assertTrue(s.sessions.isEmpty())
        assertEquals("A1", s.nextDay.id)
        assertTrue(s.bouts().isEmpty())
        assertNull(s.firstDay())
    }
}
