package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.OneOff
import dev.gzclp.tracker.log.bouts
import dev.gzclp.tracker.log.dayMix
import dev.gzclp.tracker.log.mondayOf
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.YearMonth

/** History's calendars: one week start, and today marked whatever it held. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class CalendarTest {
    @get:Rule val rule = createComposeRule()

    private fun mondayComesFirst() {
        val mon = rule.onNodeWithText("Mon").getBoundsInRoot().left
        val sun = rule.onNodeWithText("Sun").getBoundsInRoot().left
        assertTrue("Mon at $mon, Sun at $sun", mon < sun)
    }

    @Test fun monthStartsOnMonday() {
        rule.setContent { Column { MonthGrid(Demo.state, Demo.today, YearMonth.from(Demo.today), {}) } }
        mondayComesFirst()
    }

    @Test fun weekStartsOnMonday() {
        rule.setContent { Column { WeekView(Demo.state, emptyList(), mondayOf(Demo.today), Demo.today, {}, {}) } }
        mondayComesFirst()
    }

    @Test fun todayIsMarkedEvenAfterAWorkout() {
        val day = dayMix(Demo.state.bouts()).keys.max()
        rule.setContent { Column { MonthGrid(Demo.state, day, YearMonth.from(day), {}) } }
        rule.onNodeWithContentDescription("Today, ", substring = true).assertExists()
    }

    private val oneOffDay = AppState.fold(listOf(Entry(1, OffsetDateTime.parse("2026-11-10T07:30:00-08:00"), OneOff("o1", "push_up", 1, 20, 0, addedLb = 0.0, bodyweightLb = 180.0))))
    private val nov10 = LocalDate.of(2026, 11, 10)

    /** A day with only one-off sets keeps its mark, and reads as its sets as History's row has them, not as minutes of lifting. */
    @Test fun aOneOffDayInTheMonthReadsAsItsSets() {
        rule.setContent { Column { MonthGrid(oneOffDay, nov10.plusDays(5), YearMonth.from(nov10), {}) } }
        rule.onNodeWithContentDescription("Push-up · 1 × 20 on ", substring = true).assertExists()
        rule.onNodeWithContentDescription("0 min", substring = true).assertDoesNotExist()
    }

    @Test fun aOneOffDayInTheWeekReadsAsItsSets() {
        rule.setContent { Column { WeekView(oneOffDay, emptyList(), mondayOf(nov10), nov10.plusDays(5), {}, {}) } }
        rule.onNodeWithContentDescription("Push-up · 1 × 20 on ", substring = true).assertExists()
        rule.onNodeWithContentDescription("Lifting 0 min", substring = true).assertDoesNotExist()
    }

    /** Today's circle is the text color, no kind's: beside the blue lifting dots it never reads as a workout. */
    @Test @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE) fun todayIsNotAKindsColor() {
        val p = Palettes.dark
        var view: android.view.View? = null
        rule.setContent { view = androidx.compose.ui.platform.LocalView.current; GzTheme(p) { Box(Modifier.background(p.bg).padding(24.dp)) { DayCell(Demo.today, Demo.today, null, null) } } }
        val img = rule.runOnIdle { val v = view!!; android.graphics.Bitmap.createBitmap(v.width, v.height, android.graphics.Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) } }
        val at = with(rule.density) { Offset((24 + 18 - 13).dp.toPx(), (24 + 18).dp.toPx()) }
        val c = Color(img.getPixel(at.x.toInt(), at.y.toInt()))
        assertTrue("today's circle is $c", abs(c.red - p.fg.red) + abs(c.green - p.fg.green) + abs(c.blue - p.fg.blue) < 0.1f)
    }
}
