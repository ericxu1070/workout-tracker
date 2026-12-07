package dev.gzclp.tracker.log

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalTime
import java.time.OffsetDateTime

class WaterTest {
    private val t0 = OffsetDateTime.parse("2026-12-01T09:30:00-08:00")
    private val day = LocalDate.parse("2026-12-01")

    @Test
    fun logAndClearWater() {
        val state = AppState()
        val events = WaterLog.logWater(state, 350, t0, "wt1795836600")
        assertEquals(1, events.size)
        val event = events.first() as WaterLogged
        assertEquals("wt1795836600", event.id)
        assertEquals(350, event.ml)

        val applied = state.apply(Entry(1, t0, event))
        assertEquals(1, applied.water.size)
        assertEquals(350, WaterLog.totalMlForDay(applied, day))

        val clearEvents = WaterLog.clearWater("wt1795836600")
        assertEquals(1, clearEvents.size)
        val cleared = applied.apply(Entry(2, t0.plusMinutes(5), clearEvents.first()))
        assertEquals(0, cleared.water.size)
        assertEquals(0, WaterLog.totalMlForDay(cleared, day))
    }

    @Test
    fun expectedIntakeLinearPace() {
        val wake = LocalTime.of(7, 0)
        val goal = 2800

        assertEquals(0, WaterLog.expectedIntakeMl(LocalTime.of(6, 30), goal, wake, activeHours = 14))

        assertEquals(0, WaterLog.expectedIntakeMl(LocalTime.of(7, 0), goal, wake, activeHours = 14))

        assertEquals(1400, WaterLog.expectedIntakeMl(LocalTime.of(14, 0), goal, wake, activeHours = 14))

        assertEquals(2100, WaterLog.expectedIntakeMl(LocalTime.of(17, 30), goal, wake, activeHours = 14))

        assertEquals(2800, WaterLog.expectedIntakeMl(LocalTime.of(21, 0), goal, wake, activeHours = 14))

        assertEquals(2800, WaterLog.expectedIntakeMl(LocalTime.of(22, 0), goal, wake, activeHours = 14))
    }

    @Test
    fun deficitCalculation() {
        val wake = LocalTime.of(7, 0)
        val goal = 2800

        assertEquals(600, WaterLog.intakeDeficitMl(400, LocalTime.of(12, 0), goal, wake, activeHours = 14))

        assertEquals(-200, WaterLog.intakeDeficitMl(1200, LocalTime.of(12, 0), goal, wake, activeHours = 14))
    }

    @Test
    fun reminderLogic() {
        val wake = LocalTime.of(7, 0)
        val goal = 2800

        assertFalse(WaterLog.shouldRemind(0, LocalTime.of(6, 0), goal, wake))

        assertFalse(WaterLog.shouldRemind(1000, LocalTime.of(21, 30), goal, wake))

        assertTrue(WaterLog.shouldRemind(400, LocalTime.of(12, 0), goal, wake))

        assertFalse(WaterLog.shouldRemind(600, LocalTime.of(12, 0), goal, wake))

        assertFalse(
            WaterLog.shouldRemind(
                currentIntakeMl = 400,
                now = LocalTime.of(12, 0),
                goalMl = goal,
                wakeTime = wake,
                lastReminderTime = LocalTime.of(11, 0),
            )
        )

        assertTrue(
            WaterLog.shouldRemind(
                currentIntakeMl = 400,
                now = LocalTime.of(12, 0),
                goalMl = goal,
                wakeTime = wake,
                lastReminderTime = LocalTime.of(10, 15),
            )
        )
    }

    @Test
    fun volumeShowsMlAndOz() {
        assertEquals("300 ml", WaterLog.formatVolume(300))
    }

    @Test
    fun recommendedGoalFollowsBodyWeightAndTheDaysActivity() {
        assertEquals(WaterLog.DEFAULT_GOAL_ML, WaterLog.recommendedMl(null, 0, 0))
        val kg80 = 80 / 0.45359237
        assertEquals(2400, WaterLog.recommendedMl(kg80, 0, 0))
        assertEquals(2900, WaterLog.recommendedMl(kg80, 3600, 0))
        assertEquals(2900, WaterLog.recommendedMl(kg80, 0, 1800))
        assertEquals(4400, WaterLog.recommendedMl(kg80, 10 * 3600, 10 * 3600))
        assertEquals(8000, WaterLog.recommendedMl(900.0, 0, 0))

        val base = AppState(bodyWeights = mapOf("b" to BodyWeight("b", t0.minusDays(3), kg80)))
        val set = SetLogged("s", "squat", "t1", "5x3+", 1, 3, 3, 200, 200, false)
        val lift = SessionRecord("s", base.program, base.nextDay, t0, 3600, listOf(set))
        val run = Cardio("c", "run", "Run", t0.withHour(18), 1800)
        val yesterday = SessionRecord("y", base.program, base.nextDay, t0.minusDays(1), 3600, listOf(set))
        val deleted = SessionRecord("d", base.program, base.nextDay, t0, 3600, emptyList())
        val state = base.copy(sessions = listOf(lift, yesterday, deleted), cardio = mapOf("c" to run))
        assertEquals(2400, WaterLog.recommendedMl(base, day))
        assertEquals(3400, WaterLog.recommendedMl(state, day))
        assertEquals(2500, WaterLog.recommendedMl(state, day.minusDays(4)))
        assertEquals(3000, WaterLog.goalMl(state, day, 3000))
        assertEquals(3400, WaterLog.goalMl(state, day, null))
    }
}
