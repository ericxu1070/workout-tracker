package dev.gzclp.tracker.ui

import dev.gzclp.tracker.engine.DistanceUnit
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Cardio
import dev.gzclp.tracker.log.CardioRun
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate
import java.time.OffsetDateTime

class CardioUiTest {
    private val start = OffsetDateTime.parse("2026-11-12T07:05:23-08:00")

    @Test fun minutesDropZeroMinutesOnWholeHours() {
        assertEquals("52 min", Fmt.minutes(52 * 60))
        assertEquals("1 hr 20 min", Fmt.minutes(80 * 60))
        assertEquals("3 hr", Fmt.minutes(180 * 60))
        assertEquals("1 hr", Fmt.minutes(59 * 60 + 45))
        assertEquals("<1 min", Fmt.minutes(14))
        assertEquals("0 min", Fmt.minutes(0))
    }

    @Test fun theRunningClockStopsWhenStopIsTapped() {
        val run = CardioRun("c1", "running", "Running", start)
        val now = start.plusSeconds(34)
        assertEquals(now, cardioClock(run, null, now))
        assertEquals(start.plusSeconds(14), cardioClock(run, SheetState.CardioStop(run, 14), now))
        assertEquals(now, cardioClock(run, SheetState.CardioStop(run, 14, now = now), now))
        assertEquals(now, cardioClock(run, SheetState.CardioStop(run.copy(id = "c0"), 14), now))
    }

    @Test fun timeRangeSharesTheSuffixWithinHalfADay() {
        assertEquals("7:05 – 7:46 AM", Fmt.timeRange(start, start.withMinute(46)))
        assertEquals("11:40 AM – 12:20 PM", Fmt.timeRange(start.withHour(11).withMinute(40), start.withHour(12).withMinute(20)))
    }

    @Test fun distanceSliderReachesTenMilesOrABitPastTheLongest() {
        assertEquals(10.0, distanceMax(DistanceUnit.MI, null, 0.0), 1e-9)
        assertEquals(10.0, distanceMax(DistanceUnit.MI, 8047, 0.0), 1e-9)
        assertEquals(15.6, distanceMax(DistanceUnit.MI, 20921, 0.0), 1e-9)
        assertEquals(26.2, distanceMax(DistanceUnit.MI, 8047, 26.2), 1e-9)
        assertEquals(2000.0, distanceMax(DistanceUnit.YD, 1509, 0.0), 1e-9)
        assertEquals(12000.0, distanceMax(DistanceUnit.M, 10000, 0.0), 1e-9)
    }

    @Test fun distanceTexts() {
        assertEquals("5.0", distanceValue(5.0000001, DistanceUnit.MI))
        assertEquals("3.12", distanceValue(3.12, DistanceUnit.MI))
        assertEquals("1,650", distanceValue(1650.0, DistanceUnit.YD))
        assertEquals("5.00 mi", distanceText(8047, DistanceUnit.MI))
        assertEquals("1,650 yd", distanceText(1509, DistanceUnit.YD))
    }

    @Test fun paceOrSpeedFollowsTheActivity() {
        assertEquals("2:00 /100 yd", cardioPace("swimming", DistanceUnit.YD, 1372, 1800))
        assertEquals("2:00 /500 m", cardioPace("rowing_machine", DistanceUnit.M, 2000, 480))
        assertEquals("15.0 mph", cardioPace("cycling", DistanceUnit.MI, 24140, 3600))
        assertEquals("1:00:00 /mi", cardioPace("hiking", DistanceUnit.MI, 3219, 7200))
    }

    @Test fun endTimePickerSetsTheDurationWithinBounds() {
        assertEquals(41 * 60L, durationEndingAt(start, 7, 46, 4 * 3600))
        assertEquals(3600L, durationEndingAt(start, 9, 30, 3600))
        assertEquals(5 * 3600 + 55 * 60L, durationEndingAt(start.withHour(19), 1, 0, 86_400))
        assertEquals(60L, durationEndingAt(start, 7, 6, 3600))
    }

    @Test fun rpeSliderStops() {
        val run = CardioRun("c1", "running", "Running", start)
        assertNull(SheetState.CardioStop(run, 60).rpeValue)
        assertEquals(1.0, SheetState.CardioStop(run, 60, rpe = 1).rpeValue!!, 0.0)
        assertEquals(7.5, SheetState.CardioStop(run, 60, rpe = 14).rpeValue!!, 0.0)
        assertEquals(10.0, SheetState.CardioStop(run, 60, rpe = 19).rpeValue!!, 0.0)
        assertEquals(8047, SheetState.CardioStop(run, 60, distance = 5.0).distanceM)
        assertNull(SheetState.CardioStop(run.copy(activity = "yoga"), 60, distance = 5.0).distanceM)
    }

    @Test fun weekRunsMondayToSundayByEachSessionsOwnDate() {
        fun c(id: String, at: String) = Cardio(id, "running", "Running", OffsetDateTime.parse(at), 1800)
        val s = AppState(cardio = listOf(
            c("sun", "2026-11-08T23:30:00-08:00"), c("mon", "2026-11-09T00:10:00-08:00"),
            c("sun2", "2026-11-15T23:59:00-08:00"), c("next", "2026-11-16T00:00:00-08:00"),
        ).associateBy { it.id })
        assertEquals(listOf("sun2", "mon"), s.cardioWeek(LocalDate.parse("2026-11-09")).map { it.id })
    }

    @Test fun editSheetPrefillsAndSavesNothingWhenUnchanged() {
        val now = start.plusDays(1)
        val c = Cardio("c1", "running", "Running", start, 41 * 60 + 7, 4989, 7.5, "Easy")
        val state = AppState(cardio = mapOf(c.id to c))
        val s = cardioEdit(c, now)
        assertEquals(7.5, s.rpeValue!!, 1e-9)
        assertEquals(4989, s.distanceM)
        val run = s.run
        assertEquals(
            emptyList<Any>(),
            dev.gzclp.tracker.log.Commands.logCardio(state, run.id, dev.gzclp.tracker.engine.Activity(run.activity, run.name), run.startedAt, s.durationSec, s.distanceM, s.rpeValue, s.notes, now),
        )
        assertEquals(4989, s.withActivity(dev.gzclp.tracker.engine.Activities.of("walking")!!).distanceM)
        assertNull(s.withActivity(dev.gzclp.tracker.engine.Activities.of("yoga")!!).distanceM)
        assertNull(cardioEdit(c.copy(rpe = null), now).rpeValue)
    }
}
