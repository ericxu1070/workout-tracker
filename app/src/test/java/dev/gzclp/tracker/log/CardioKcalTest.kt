package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.DistanceUnit
import dev.gzclp.tracker.engine.Mets
import dev.gzclp.tracker.engine.Norms
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.OffsetDateTime

/** Issue #148: cardio kcal is an estimate, MET x body weight in kg x hours, at the weigh-in in effect that day. */
class CardioKcalTest {
    private val t0 = OffsetDateTime.parse("2026-11-23T08:00:00-08:00")
    private val eightyKg = mapOf("bw" to BodyWeight("bw", t0.minusDays(3), 80 / Norms.KG_PER_LB))
    private val threeMiles = Math.round(3 * DistanceUnit.MI.meters).toInt()

    private fun daily(weighIns: Map<String, BodyWeight> = eightyKg) = AppState(bodyWeights = weighIns).dailyBodyWeight()
    private fun session(activity: String, sec: Long = 1800, m: Int? = null, at: OffsetDateTime = t0) = Cardio("c", activity, activity, at, sec, m)

    @Test fun eightyKgRunningSixMphForHalfAnHourIsAbout370() {
        val run = session("running", m = threeMiles)
        assertEquals("2024 Compendium 12050, running 6-6.3 mph", "12050", Mets.of("running", threeMiles, 1800)!!.code)
        assertEquals("9.3 x 80 kg x 0.5 h", 372.0, run.kcal(daily())!!, 0.01)
        assertEquals("about 370 kcal", kcalText(listOf(run), daily()))
    }

    @Test fun withoutADistanceAnActivityTakesItsGeneralValue() {
        assertEquals("8.0 x 80 x 0.5, Compendium 12150", 320.0, session("running").kcal(daily())!!, 0.01)
        assertEquals("6.8 x 80 x 1, stationary bike has no speed bands", 544.0, session("stationary_bike", 3600, m = 30_000).kcal(daily())!!, 0.01)
    }

    @Test fun walkingAndCyclingPickTheirSpeedBand() {
        assertEquals("3 mi in an hour, 17190", "17190", Mets.of("walking", threeMiles, 3600)!!.code)
        assertEquals("15 mi in an hour, 01040", "01040", Mets.of("cycling", 5 * threeMiles, 3600)!!.code)
    }

    @Test fun noWeighInByThatDayShowsNoNumberAndSaysSo() {
        val later = mapOf("bw" to BodyWeight("bw", t0.plusDays(1), 180.0))
        assertNull(session("running").kcal(daily(later)))
        assertEquals("kcal needs a weigh-in", kcalText(listOf(session("running")), daily(later)))
        assertEquals("kcal needs a weigh-in", kcalText(listOf(session("running")), daily(emptyMap())))
    }

    @Test fun aCustomActivityHasNoNumber() {
        val custom = Activities.typed("Parkour")!!.id
        assertNull(session(custom).kcal(daily()))
        assertNull(kcalText(listOf(session(custom), session("other")), daily()))
    }

    @Test fun theWeekTotalIsTheSumOfTheRowsItLists() {
        val week = listOf(session("running", m = threeMiles), session("yoga", 3600, at = t0.plusDays(1)), session("cycling", 3600, 5 * threeMiles, t0.plusDays(2)))
        assertEquals(listOf("about 370 kcal", "about 180 kcal", "about 800 kcal"), week.map { kcalText(listOf(it), daily()) })
        assertEquals("370 + 180 + 800, not 372 + 184 + 800 = 1,356 rounded to 1,360", "about 1,350 kcal", kcalText(week, daily()))
    }

    @Test fun everyBuiltInBesidesTheUnlistedHasAValue() {
        val none = Activities.all.filter { Mets.of(it.id, null, 1800) == null }.map { it.id }
        assertEquals(listOf("wheelchair", "roller_hockey", "pickleball", "other"), none)
    }
}
