package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.log.Bout
import dev.gzclp.tracker.log.Kind
import dev.gzclp.tracker.log.Segment
import dev.gzclp.tracker.log.dayMix
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** Month's dots, each sized by its kind's minutes that day (#187 item 10). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class MonthDotsTest {
    @get:Rule val rule = createComposeRule()

    private val small = DOT_STEPS[0].second
    private val middle = DOT_STEPS[1].second
    private val large = DOT_STEPS[2].second

    @Test fun threeSizesAtTheirBounds() {
        assertEquals(small, dotSize(0))
        assertEquals(small, dotSize(29 * 60L + 59))
        assertEquals(middle, dotSize(30 * 60L))
        assertEquals(middle, dotSize(59 * 60L + 59))
        assertEquals(large, dotSize(60 * 60L))
        assertTrue("the steps read apart", small < middle && middle < large)
    }

    @Test fun twoSessionsOfOneKindAddUp() {
        val day = Demo.today
        val lift = dayMix(listOf(Bout(Kind.LIFT, day, 20 * 60L, 0.0), Bout(Kind.LIFT, day, 15 * 60L, 0.0)))
            .getValue(day).single { it.kind == Kind.LIFT }
        assertEquals(35 * 60L, lift.sec)
        assertEquals(middle, dotSize(lift.sec))
    }

    @Test fun aDaysRowIsTheSameHeightWhateverItsDots() {
        fun seg(kind: Kind, min: Long) = Segment(kind, min * 60, 1f, 1f)
        val days = listOf(null, listOf(seg(Kind.LIFT, 10)), listOf(seg(Kind.LIFT, 45)), listOf(seg(Kind.LIFT, 90), seg(Kind.CARDIO, 90), seg(Kind.STRETCH, 90)))
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                Row(Modifier.fillMaxWidth()) {
                    days.forEachIndexed { i, mix ->
                        Box(Modifier.weight(1f).testTag("day$i")) { DayCell(Demo.today.minusDays(3), Demo.today, mix, null, Modifier.fillMaxWidth(), sized = true) }
                    }
                }
            }
        }
        val heights = days.indices.map { rule.onNodeWithTag("day$it").getUnclippedBoundsInRoot().let { b -> b.bottom - b.top } }
        assertTrue("every day's height is the same: $heights", heights.all { it == heights[0] })
        assertEquals("the number's circle, its gap, and the largest dot", (36.dp + Space.xs + large).value, heights[0].value, 1f)
    }

    /** At 320 dp and 200% text each day is whole, and its cell holds three of the largest dots with their gaps. */
    @Config(qualifiers = "w320dp-h891dp-420dpi")
    @Test fun nothingCutOffAt320dpAndLargeText() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(Palettes.darkBlue) { Box(Modifier.fillMaxSize()) { TabFrame(Tab.History, {}) { HistoryScreen(Demo.state.copy(active = null), HistoryView.Month, {}, {}, {}, Demo.today) {} } } } }
        val days = rule.onAllNodes(SemanticsMatcher("a day with training") { n ->
            n.config.getOrNull(SemanticsProperties.ContentDescription)?.any { "min on " in it && "Nov" in it } == true
        }).fetchSemanticsNodes()
        assertTrue("the demo's November has days with training", days.size > 20)
        with(rule.density) {
            for (d in days) {
                val h = d.boundsInRoot.height.toDp()
                val w = d.boundsInRoot.width.toDp()
                assertTrue("a day is ${h} tall, cut from ${36.dp + Space.xs + large}", h >= 36.dp + Space.xs + large - 1.dp)
                assertTrue("a day is ${w} wide, under three dots and their gaps", w >= large * 3 + Space.xs * 2)
            }
        }
    }
}
