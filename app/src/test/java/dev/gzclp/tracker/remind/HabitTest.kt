package dev.gzclp.tracker.remind

import dev.gzclp.tracker.food.Meal
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.log.WaterLogged
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.OffsetDateTime
import java.time.ZoneOffset

class HabitTest {

    @Test
    fun midnightCrossingMeals() {
        val t0030 = LocalTime.of(0, 30)
        assertEquals(1230, timeToMinutesFrom4am(t0030))

        val t2330 = LocalTime.of(23, 30)
        assertEquals(1170, timeToMinutesFrom4am(t2330))

        assertEquals(t0030, minutesFrom4amToTime(1230.0))
        assertEquals(t2330, minutesFrom4amToTime(1170.0))

        assertEquals(0, timeToMinutesFrom4am(LocalTime.of(4, 0)))
        assertEquals(LocalTime.of(4, 0), minutesFrom4amToTime(0.0))
        assertEquals(1439, timeToMinutesFrom4am(LocalTime.of(3, 59)))
        assertEquals(LocalTime.of(3, 59), minutesFrom4amToTime(1439.0))

        val monNight = LocalDateTime.of(2026, 11, 23, 23, 30)
        val tueEarly = LocalDateTime.of(2026, 11, 24, 0, 30)
        assertEquals(LocalDate.of(2026, 11, 23), logicalDateOf(monNight))
        assertEquals(LocalDate.of(2026, 11, 23), logicalDateOf(tueEarly))
        assertEquals(DayOfWeek.MONDAY, logicalDateOf(monNight).dayOfWeek)
        assertEquals(DayOfWeek.MONDAY, logicalDateOf(tueEarly).dayOfWeek)

        val m1 = timeToMinutesFrom4am(t2330).toDouble()
        val m2 = timeToMinutesFrom4am(t0030).toDouble()
        val diff = kotlin.math.abs(m2 - m1)
        assertEquals(60.0, diff, 0.001)

        var tracker = MealTracker()
        val monday1 = LocalDate.of(2026, 11, 23)
        val monday2 = LocalDate.of(2026, 11, 30)
        tracker = tracker.addMeal(monday1, m1)
        assertEquals(1, tracker.slots[DayOfWeek.MONDAY]?.size)

        tracker = tracker.addMeal(monday2, m2)
        val monSlots = tracker.slots[DayOfWeek.MONDAY]
        assertNotNull(monSlots)
        assertEquals(1, monSlots!!.size)
        assertEquals(2, monSlots[0].n)
        assertEquals(1188.0, monSlots[0].mean, 0.001)
        assertEquals(LocalTime.of(23, 48), monSlots[0].time())
    }

    @Test
    fun aMealNearFourInTheMorningKeepsItsOwnSlot() {
        val monday = LocalDate.of(2026, 11, 23)
        val tracker = MealTracker().addMeal(monday, 10.0).addMeal(monday.plusDays(7), 1430.0)
        assertEquals("4:10 and 3:50 are the two ends of one logical day, not 20 minutes apart", listOf(10.0, 1430.0), tracker.slots[DayOfWeek.MONDAY]!!.map { it.mean }.sorted())
    }

    @Test
    fun shrinkageCalculationTowardsAllDaysMean() {
        val ema = WeekdayEma(
            mean = doubleArrayOf(300.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
            n = intArrayOf(1, 0, 0, 0, 0, 0, 0),
            allMean = 240.0,
            allN = 5,
        )

        val monPred = ema.predictMinutes(DayOfWeek.MONDAY)
        assertNotNull(monPred)
        assertEquals(260.0, monPred!!, 0.0001)
        assertEquals(LocalTime.of(8, 20), ema.predictTime(DayOfWeek.MONDAY))

        val tuePred = ema.predictMinutes(DayOfWeek.TUESDAY)
        assertNotNull(tuePred)
        assertEquals(240.0, tuePred!!, 0.0001)
        assertEquals(LocalTime.of(8, 0), ema.predictTime(DayOfWeek.TUESDAY))

        val ema2 = ema.copy(n = intArrayOf(2, 0, 0, 0, 0, 0, 0))
        assertEquals(270.0, ema2.predictMinutes(DayOfWeek.MONDAY)!!, 0.0001)
        assertEquals(LocalTime.of(8, 30), ema2.predictTime(DayOfWeek.MONDAY))

        val emptyEma = WeekdayEma()
        assertNull(emptyEma.predictMinutes(DayOfWeek.MONDAY))
        assertNull(emptyEma.predictTime(DayOfWeek.MONDAY))
    }

    @Test
    fun slotAssignmentAndExpiry() {
        var tracker = MealTracker()
        val monday1 = LocalDate.of(2026, 1, 5)

        tracker = tracker.addMeal(monday1, 480.0)
        var slots = tracker.slots[DayOfWeek.MONDAY].orEmpty()
        assertEquals(1, slots.size)
        assertEquals(480.0, slots[0].mean, 0.001)
        assertEquals(1, slots[0].n)
        assertEquals(LocalTime.of(12, 0), slots[0].time())

        tracker = tracker.addMeal(monday1, 540.0)
        slots = tracker.slots[DayOfWeek.MONDAY].orEmpty()
        assertEquals(1, slots.size)
        assertEquals(2, slots[0].n)
        assertEquals(498.0, slots[0].mean, 0.001)
        assertEquals(LocalTime.of(12, 18), slots[0].time())

        tracker = tracker.addMeal(monday1, 840.0)
        slots = tracker.slots[DayOfWeek.MONDAY].orEmpty()
        assertEquals(2, slots.size)
        assertEquals(LocalTime.of(12, 18), slots[0].time())
        assertEquals(LocalTime.of(18, 0), slots[1].time())

        assertEquals(listOf(LocalTime.of(12, 18), LocalTime.of(18, 0)), tracker.predict(monday1))

        val monday3 = monday1.plusDays(14)
        assertEquals(listOf(LocalTime.of(12, 18), LocalTime.of(18, 0)), tracker.predict(monday3))

        val monday4 = monday1.plusDays(21)
        assertEquals(listOf(LocalTime.of(12, 18), LocalTime.of(18, 0)), tracker.predict(monday4))

        val pastExpiry = monday1.plusDays(22)
        assertEquals(emptyList<LocalTime>(), tracker.predict(pastExpiry))
        assertEquals(3, tracker.addMeal(monday4, 180.0).slots[DayOfWeek.MONDAY]?.size)
        assertEquals(1, tracker.addMeal(monday1.plusDays(28), 180.0).slots[DayOfWeek.MONDAY]?.size)

        var cappedTracker = MealTracker()
        val d0 = LocalDate.of(2026, 1, 5)
        cappedTracker = cappedTracker.addMeal(d0, 120.0)
        cappedTracker = cappedTracker.addMeal(d0, 360.0)
        cappedTracker = cappedTracker.addMeal(d0, 600.0)
        cappedTracker = cappedTracker.addMeal(d0, 840.0)
        assertEquals(4, cappedTracker.slots[DayOfWeek.MONDAY]?.size)

        val d1 = d0.plusDays(7)
        cappedTracker = cappedTracker.addMeal(d1, 1080.0)
        assertEquals(4, cappedTracker.slots[DayOfWeek.MONDAY]?.size)
    }

    @Test
    fun mondayPatternDiffersFromTuesdayStayingSeparate() {
        var tracker = MealTracker()
        val mon = LocalDate.of(2026, 11, 23)
        val tue = LocalDate.of(2026, 11, 24)

        tracker = tracker.addMeal(mon, 450.0)
        tracker = tracker.addMeal(tue, 570.0)

        val monPred = tracker.predict(mon)
        val tuePred = tracker.predict(tue)

        assertEquals(1, monPred.size)
        assertEquals(1, tuePred.size)
        assertEquals(LocalTime.of(11, 30), monPred[0])
        assertEquals(LocalTime.of(13, 30), tuePred[0])

        tracker = tracker.addMeal(mon.plusDays(7), 465.0)
        tracker = tracker.addMeal(tue.plusDays(7), 555.0)

        val monPred2 = tracker.predict(mon.plusDays(7))
        val tuePred2 = tracker.predict(tue.plusDays(7))

        assertEquals(LocalTime.of(11, 35), monPred2[0])
        assertEquals(LocalTime.of(13, 26), tuePred2[0])

        assertTrue(monPred2[0].isBefore(LocalTime.of(12, 0)))
        assertTrue(tuePred2[0].isAfter(LocalTime.of(13, 0)))
    }

    @Test
    fun rebuildFromAppStateAndFoodLog() {
        val zone = ZoneOffset.ofHours(-8)
        val t0 = OffsetDateTime.of(2026, 11, 23, 7, 0, 0, 0, zone)

        val entries = listOf(
            Entry(1, t0, BodyWeightLogged("w1", LogCodec.TS.format(t0), 180.0)),
            Entry(2, t0.plusDays(1).withHour(7).withMinute(15), BodyWeightLogged("w2", LogCodec.TS.format(t0.plusDays(1).withHour(7).withMinute(15)), 180.5)),
            Entry(3, t0.plusDays(2).withHour(7).withMinute(30), BodyWeightLogged("w3", LogCodec.TS.format(t0.plusDays(2).withHour(7).withMinute(30)), 181.0)),
            Entry(4, t0.withHour(20).withMinute(0), StretchLogged("s1", LogCodec.TS.format(t0.withHour(20).withMinute(0)), "full", 600)),
            Entry(5, t0.withHour(9).withMinute(0), WaterLogged("wt1", LogCodec.TS.format(t0.withHour(9).withMinute(0)), 250)),
        )
        val state = AppState.fold(entries)

        val meals = listOf(
            Meal(File("/dummy/meal1.jpg"), t0.withHour(12).withMinute(0)),
            Meal(File("/dummy/meal2.jpg"), t0.withHour(18).withMinute(0)),
        )

        val model = rebuildHabits(state, meals, zone)

        assertEquals(3, model.count(HabitKind.WEIGH_IN))
        val predWeighIn = model.predict(HabitKind.WEIGH_IN, t0.toLocalDate())
        assertEquals(1, predWeighIn.size)

        assertEquals(2, model.count(HabitKind.MEAL))
        val predMeals = model.predict(HabitKind.MEAL, t0.toLocalDate())
        assertEquals(listOf(LocalTime.of(12, 0), LocalTime.of(18, 0)), predMeals)

        assertEquals(1, model.count(HabitKind.STRETCH))
        assertEquals(1, model.predict(HabitKind.STRETCH, t0.toLocalDate()).size)
    }

    @Test
    fun aLateNightWeighInIsNotTheDaysFirst() {
        val zone = ZoneOffset.UTC
        val evening = OffsetDateTime.of(LocalDateTime.of(2026, 11, 23, 22, 0), zone)
        val night = OffsetDateTime.of(LocalDateTime.of(2026, 11, 24, 0, 30), zone)
        val state = listOf(BodyWeightLogged("a", LogCodec.TS.format(night), 180.0), BodyWeightLogged("b", LogCodec.TS.format(evening), 180.0))
            .mapIndexed { i, e -> Entry(i.toLong(), evening, e) }.fold(AppState()) { s, e -> s.apply(e) }
        val model = rebuildHabits(state, emptyList(), zone)
        assertEquals(LocalTime.of(22, 0), model.weighIn.predictTime(DayOfWeek.MONDAY))
    }

    @Test
    fun aLearnedSlotAfterMidnightFiresThatNightNotADayLate() {
        val mondayEvening = java.time.ZonedDateTime.of(2026, 11, 23, 21, 0, 0, 0, ZoneOffset.UTC)
        val monday = mondayEvening.toLocalDate()
        val next = HabitAlarm.nextTime(mondayEvening, 20) { d -> if (d == monday) listOf(LocalTime.of(0, 30)) else emptyList() }
        assertEquals(java.time.ZonedDateTime.of(2026, 11, 24, 0, 50, 0, 0, ZoneOffset.UTC), next)
        val afternoon = HabitAlarm.nextTime(mondayEvening) { listOf(LocalTime.of(14, 0)) }
        assertEquals(java.time.ZonedDateTime.of(2026, 11, 24, 14, 0, 0, 0, ZoneOffset.UTC), afternoon)
    }
}
