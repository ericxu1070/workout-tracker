package dev.gzclp.tracker.log

import dev.gzclp.tracker.food.FoodLog
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.OffsetDateTime

class StreakTest {
    private val pst = OffsetDateTime.parse("2026-11-01T08:00:00-08:00")
    private val today: LocalDate = pst.toLocalDate().plusDays(9)

    private var seq = 0L
    private fun fold(events: List<Pair<OffsetDateTime, Event>>) = AppState.fold(events.map { (t, e) -> Entry(++seq, t, e) })
    private fun at(day: Long, h: Int = 8) = pst.plusDays(day).withHour(h)

    /** A full day [day] days after Nov 1: water and a weigh-in in the log, a meal as a photo time. */
    private fun full(day: Long, h: Int = 8): List<Pair<OffsetDateTime, Event>> {
        val t = at(day, h)
        return listOf(t to WaterLogged("w$day", LogCodec.TS.format(t), 250), t to BodyWeightLogged("b$day", LogCodec.TS.format(t), 180.0))
    }
    private fun meals(vararg days: Long) = days.map { at(it, 12) }

    /** Nov 1 to Nov 9 full, today (Nov 10) not yet. */
    private val nine = (0L..8L).flatMap { full(it) }
    private val nineMeals = meals(*(0L..8L).toList().toLongArray())

    @Test fun countsFullDaysInARowThroughYesterdayWhileTodayIsInProgress() {
        val s = streak(fold(nine), nineMeals, today)
        assertEquals(9, s.days)
        assertFalse(s.today.done)
        assertEquals(listOf("meal", "water", "weigh-in"), s.today.missing)
        assertEquals(today.minusDays(1), s.through)
        assertNull(s.ended)
    }

    @Test fun todayCountsOnceItsLastNeedIsLogged() {
        val state = fold(nine + full(9))
        assertEquals(9, streak(state, nineMeals, today).days)
        val s = streak(state, nineMeals + meals(9), today)
        assertEquals(10, s.days)
        assertTrue(s.today.done)
        assertEquals(today, s.through)
    }

    @Test fun aMissedMealEndsIt() {
        val s = streak(fold(nine), nineMeals - at(4, 12), today)
        assertEquals(4, s.days) // Nov 6 to Nov 9
    }

    @Test fun missedWaterEndsIt() {
        val s = streak(fold(nine.filterNot { (_, e) -> e is WaterLogged && e.id == "w6" }), nineMeals, today)
        assertEquals(2, s.days)
    }

    @Test fun aMissedWeighInEndsIt() {
        val s = streak(fold(nine.filterNot { (_, e) -> e is BodyWeightLogged && e.entryId == "b8" }), nineMeals, today)
        assertEquals(0, s.days)
        assertEquals(8, s.ended) // the row says it ended, the day after
    }

    @Test fun aMissedPlannedWorkoutEndsIt() {
        val s = streak(fold(nine), nineMeals, today, missedWorkouts = setOf(today.minusDays(3)))
        assertEquals(2, s.days)
        // A planned workout today is not missed until the day is over.
        assertEquals(9, streak(fold(nine), nineMeals, today, missedWorkouts = setOf(today)).days)
    }

    @Test fun theRestartCountsFromTheNextFullDay() {
        val s = streak(fold(nine.filterNot { (_, e) -> e is WaterLogged && e.id == "w3" }), nineMeals, today)
        assertEquals(5, s.days) // Nov 5 to Nov 9
        assertNull(s.ended)
    }

    @Test fun anEndedStreakIsShownForOneDayOnly() {
        val two = streak(fold(nine), nineMeals, today.plusDays(1))
        assertEquals(0, two.days)
        assertEquals(9, two.ended)
        val three = streak(fold(nine), nineMeals, today.plusDays(2))
        assertNull(three.ended)
    }

    @Test fun deletingOrMovingAPastEntryChangesTheStreak() {
        val cleared = fold(nine + (at(9) to BodyWeightCleared("b5")))
        assertEquals(3, streak(cleared, nineMeals, today).days)
        // An edit moving Nov 6's weigh-in to Nov 5 leaves Nov 6 without one.
        val moved = fold(nine + (at(9) to BodyWeightLogged("b5", LogCodec.TS.format(at(4, 20)), 181.0)))
        assertEquals(3, streak(moved, nineMeals, today).days)
        val waterGone = fold(nine + (at(9) to WaterCleared("w7")))
        assertEquals(1, streak(waterGone, nineMeals, today).days)
    }

    @Test fun aScannedFoodCountsItsDayUntilItIsRemoved() {
        val scans = (0L..8L).map { at(it) to FoodEstimate(FoodLog.scanName(at(it, 15)), "Yogurt", 150, 150, true, barcode = "0123456789012") }
        assertEquals(9, streak(fold(nine + scans), emptyList(), today).days)
        val removed = at(8, 20) to (scans.last().second as FoodEstimate).copy(confirmed = false)
        assertEquals(0, streak(fold(nine + scans + removed), emptyList(), today).days)
    }

    @Test fun aMealEstimateCountsAfterItsPhotoIsGone() {
        val estimates = (0L..8L).map { at(it) to FoodEstimate(FoodLog.name(at(it, 12)), "Rice", 400, 600, confirmed = true) }
        assertEquals(9, streak(fold(nine + estimates), emptyList(), today).days)
    }

    @Test fun aTimeZoneChangeKeepsEachDayWhereItWasLogged() {
        // Flying east after Nov 5: from then on the phone logs at -05:00, just after midnight there, still the evening before back home.
        val east = (5L..8L).flatMap { d ->
            val t = OffsetDateTime.parse("2026-11-01T00:30:00-05:00").plusDays(d)
            listOf(t to WaterLogged("e$d", LogCodec.TS.format(t), 250), t to BodyWeightLogged("f$d", LogCodec.TS.format(t), 180.0))
        }
        val eastMeals = (5L..8L).map { OffsetDateTime.parse("2026-11-01T00:45:00-05:00").plusDays(it) }
        val state = fold((0L..4L).flatMap { full(it) } + east)
        assertEquals(9, streak(state, meals(0, 1, 2, 3, 4) + eastMeals, today).days)
    }

    @Test fun aWorkoutShowsButIsNeverRequired() {
        assertFalse(streak(fold(nine), nineMeals, today).today.workout)
        assertEquals(9, streak(fold(nine), nineMeals, today).days)
    }

    @Test fun noLogNoStreak() {
        val s = streak(AppState(), emptyList(), today)
        assertEquals(0, s.days)
        assertNull(s.ended)
    }

    @Test fun milestonesAreSevenAndEveryDoubling() {
        assertEquals(listOf(7 to 0, 14 to 1, 28 to 2, 56 to 3, 112 to 4, 224 to 5, 448 to 6, 896 to 7), (1..1000).mapNotNull { d -> milestoneStep(d)?.let { d to it } })
        assertNull(milestoneStep(0))
    }

    @Test fun eachMilestoneIsReachedOnItsDay() {
        for (n in listOf(7, 14, 28, 56, 112)) {
            val start = today.minusDays(n - 1L)
            val days = (0 until n).map { start.plusDays(it.toLong()).atTime(8, 0).atOffset(pst.offset) }
            val events = days.flatMapIndexed { i, t -> listOf(t to WaterLogged("w$i", LogCodec.TS.format(t), 250), t to BodyWeightLogged("b$i", LogCodec.TS.format(t), 180.0)) }
            val s = streak(fold(events), days.map { it.withHour(12) }, today)
            assertEquals(n, s.days)
            assertTrue(s.today.done)
            assertEquals(Integer.numberOfTrailingZeros(n / 7), milestoneStep(s.days))
        }
    }
}
