package dev.gzclp.tracker.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.math.abs

/**
 * Debug-only (ui-test-manifest): a tap on a pill selector only slides the resting pill there. It glides over in about a third of a second
 * and lands; the bar never swells, the pill never lifts and, in Liquid Glass (Loaded), never clears to glass, not for a frame.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ThumbTapTest {
    @get:Rule val rule = createComposeRule()

    private fun look() = rule.onNode(SemanticsMatcher.keyIsDefined(ThumbLookKey)).fetchSemanticsNode().config[ThumbLookKey]()

    /** Runs [frames] 16 ms frames with the clock held, returning how the thumb looks on each. */
    private fun watch(frames: Int) = List(frames) { rule.mainClock.advanceTimeByFrame(); look() }

    private fun settle() {
        rule.mainClock.autoAdvance = true
        rule.mainClock.advanceTimeBy(2000)
        rule.waitForIdle()
    }

    /** [content] in [p], in Loaded when [p] is Liquid Glass, as the owner runs it. */
    private fun show(p: Palette, content: @Composable () -> Unit) = rule.setContent {
        CompositionLocalProvider(LocalMotion provides remember { Motion(if (p.glass) LoadedEffects else emptySet()) }) { GzTheme(p) { content() } }
    }

    /** Taps at [at], the finger down for [hold] frames as a real tap is, with the clock held; how the thumb looks on each frame of the second after. */
    private fun tapAndWatch(at: Offset, hold: Int = 6): List<ThumbLook> {
        rule.mainClock.autoAdvance = false
        rule.onRoot().performTouchInput { down(at) }
        val held = watch(hold)
        rule.onRoot().performTouchInput { up() }
        return (held + watch(60 - hold)).also { settle() }
    }

    private fun tapAndWatch(label: String, hold: Int = 6): List<ThumbLook> {
        rule.waitForIdle()
        return tapAndWatch(rule.onNodeWithText(label).fetchSemanticsNode().boundsInRoot.center, hold)
    }

    /** Every frame is the plain resting pill: no lift, no swell, no glass. */
    private fun assertResting(frames: List<ThumbLook>) = frames.forEachIndexed { f, l ->
        assertEquals("lift at frame $f", 0f, l.lift, 0f)
        assertEquals("swell at frame $f", 1f, l.swell, 0f)
        assertEquals("glass at frame $f", 0f, l.glass, 0f)
    }

    /**
     * Checks the slide from segment 0 to [to]: the resting pill on every frame, moving only toward [to], never past it, landing there in
     * about a third of a second and staying.
     */
    private fun assertSlides(p: Palette, label: String, to: Int, content: @Composable () -> Unit) {
        show(p, content)
        val frames = tapAndWatch(label)
        assertResting(frames + look())
        for ((a, b) in frames.zipWithNext()) assertTrue("steady toward $to: ${a.x} to ${b.x}", b.x >= a.x - 1e-4f && b.x <= to + 1e-3f)
        // Landed: within a twentieth of a segment, 4 dp on the tab bar, with only the glide's slow last creep to go.
        val start = frames.indexOfFirst { it.x > 0f }
        val land = frames.indexOfFirst { abs(it.x - to) < landed }
        assertTrue("still gliding 150 ms in: ${frames[start + 8].x}", frames[start + 8].x > 0.2f && frames[start + 8].x < to * 0.9f)
        assertTrue("lands ${land - start} frames after it starts", land - start in 12..24)
        assertEquals(to.toFloat(), look().x, 0f)
        rule.onNodeWithText(label).assertIsSelected()
    }

    private val landed = 0.05f
    private var seg by mutableStateOf(0)
    private var tab by mutableStateOf(Tab.Workout)
    private var mode by mutableStateOf(0)
    private val modes = listOf("Lifting", "Cardio", "Stretching")

    @Composable private fun segmented() = Segmented(listOf("Day", "Week", "Month"), seg, { seg = it })
    @Composable private fun tabBar() = TabBar(tab) { tab = it }
    @Composable private fun workoutSwitch() = WorkoutPages(mode, { mode = it }, {}) { Txt("${modes[it]} page", Type.body) }

    @Test fun segmentedTapInLoaded() { assertSlides(Palettes.glass, "Month", 2) { segmented() }; assertEquals(2, seg) }
    @Test fun segmentedTapInLightLoaded() { assertSlides(Palettes.light.glassed, "Month", 2) { segmented() }; assertEquals(2, seg) }
    @Test fun segmentedTapInPerformance() { assertSlides(Palettes.light, "Month", 2) { segmented() }; assertEquals(2, seg) }
    @Test fun tabBarTapInLoaded() { assertSlides(Palettes.glass, Tab.entries[3].label, 3) { tabBar() }; assertEquals(Tab.entries[3], tab) }
    @Test fun tabBarTapInPerformance() { assertSlides(Palettes.dark, Tab.entries[3].label, 3) { tabBar() }; assertEquals(Tab.entries[3], tab) }
    @Test fun workoutSwitchTapInLoaded() { assertSlides(Palettes.glass, "Stretching", 2) { workoutSwitch() }; assertEquals(2, mode) }
    @Test fun workoutSwitchTapInPerformance() { assertSlides(Palettes.light, "Stretching", 2) { workoutSwitch() }; assertEquals(2, mode) }

    // The nearest segment and the farthest.
    @Test fun aTapOnTheNextTab() { assertSlides(Palettes.glass, Tab.entries[1].label, 1) { tabBar() } }
    @Test fun aTapOnTheFarthestTab() { assertSlides(Palettes.dark, Tab.entries.last().label, Tab.entries.lastIndex) { tabBar() } }
    @Test fun aTapOnTheNextPage() { assertSlides(Palettes.glass, "Cardio", 1) { workoutSwitch() }; assertEquals(1, mode) }

    /** A tap the selection never follows (the caller keeps its tab) moves nothing. */
    @Test fun aDeclinedTapMovesNothing() {
        show(Palettes.glass) { TabBar(Tab.Workout) {} }
        for (l in tapAndWatch("History") + look()) assertEquals(ThumbLook(0f, 1f, 0f, 0f), l)
    }

    /** A tap on the segment already chosen, finger down 96 ms on the pill, moves nothing and grows nothing. */
    @Test fun tapOnTheChosenSegmentStaysPut() {
        show(Palettes.glass) { segmented() }
        for (l in tapAndWatch("Day") + look()) assertEquals(ThumbLook(0f, 1f, 0f, 0f), l)
        assertEquals(0, seg)
    }

    /** The same on the tab bar, whose taps pick as the finger lands: a tap on the current tab changes nothing visible. */
    @Test fun tapOnTheCurrentTabStaysPut() {
        show(Palettes.glass) { tabBar() }
        for (l in tapAndWatch(Tab.Workout.label) + look()) assertEquals(ThumbLook(0f, 1f, 0f, 0f), l)
        assertEquals(Tab.Workout, tab)
    }

    /** A finger that rests on the pill past a long press holds it: only then does it lift and the bar swell, and both settle once it lets go. */
    @Test fun aLongPressOnThePillLifts() {
        show(Palettes.glass) { segmented() }
        rule.waitForIdle()
        val day = rule.onNodeWithText("Day").fetchSemanticsNode().boundsInRoot
        rule.mainClock.autoAdvance = false
        rule.onRoot().performTouchInput { down(day.center) }
        val frames = watch(70)
        val press = android.view.ViewConfiguration.getLongPressTimeout()
        assertResting(frames.take(press / 16 - 1))
        assertEquals(1f, frames.last().lift, 0.02f)
        assertTrue("bar swells: ${frames.last().swell}", frames.last().swell > 1.02f)
        rule.onRoot().performTouchInput { up() }
        settle()
        assertEquals(ThumbLook(0f, 1f, 0f, 0f), look())
    }

    /** A tap on the next segment just past the pill's edge, where a finger that drags would grab the pill, is still only a tap: the pill slides. */
    @Test fun aTapBesideThePillOnlySlides() {
        show(Palettes.glass) { segmented() }
        rule.waitForIdle()
        val bar = rule.onNode(SemanticsMatcher.keyIsDefined(ThumbLookKey)).fetchSemanticsNode().boundsInRoot
        val px = rule.density.density
        val segment = (bar.width - 8 * px) / 3
        val frames = tapAndWatch(Offset(bar.left + 4 * px + segment + 4 * px, bar.center.y))
        assertResting(frames + look())
        assertEquals(1, seg)
        assertEquals(1f, look().x, 0f)
    }

    /** A finger that catches the sliding pill and stays takes it over from where it is: only then does it lift, growing on to its held size without dipping. */
    @Test fun aGrabMidSlideLifts() {
        show(Palettes.glass) { segmented() }
        rule.waitForIdle()
        val bar = rule.onRoot().fetchSemanticsNode().boundsInRoot
        val month = rule.onNodeWithText("Month").fetchSemanticsNode().boundsInRoot
        rule.mainClock.autoAdvance = false
        rule.onRoot().performTouchInput { down(month.center); up() }
        val before = watch(6).last()
        assertTrue("caught mid-slide: $before", before.x > 0.05f && before.x < 1.5f)
        assertEquals(0f, before.lift, 0f)
        rule.onRoot().performTouchInput { down(Offset(bar.left + bar.width * (before.x + 0.5f) / 3, bar.center.y)) }
        val held = listOf(before) + watch(60)
        for ((a, b) in held.zipWithNext()) {
            assertTrue("lift dips: ${a.lift} to ${b.lift}", b.lift >= a.lift - 1e-3f)
            assertTrue("swell dips: ${a.swell} to ${b.swell}", b.swell >= a.swell - 1e-4f)
        }
        assertEquals(1f, held.last().lift, 0.02f)
        rule.onRoot().performTouchInput { up() }
        settle()
        assertEquals(1f, look().swell, 0f)
        assertEquals(0f, look().lift, 0f)
    }

    /** A second tap while the pill is still sliding sends it on to the new segment without a jump, at rest the whole way, and it lands there. */
    @Test fun aSecondTapMidSlideCarriesOn() {
        show(Palettes.dark) { tabBar() }
        rule.waitForIdle()
        val food = rule.onNodeWithText("Food").fetchSemanticsNode().boundsInRoot
        val history = rule.onNodeWithText("History").fetchSemanticsNode().boundsInRoot
        rule.mainClock.autoAdvance = false
        rule.onRoot().performTouchInput { down(food.center); up() }
        val first = watch(8)
        rule.onRoot().performTouchInput { down(history.center); up() }
        val frames = first + watch(60)
        settle()
        assertResting(frames)
        // No frame moves the pill further than a four-tab glide does at its fastest, about 0.43 of a tab: nothing snaps.
        for ((a, b) in frames.zipWithNext()) assertTrue("x jumps: ${a.x} to ${b.x}", abs(b.x - a.x) < 0.5f)
        assertEquals(ThumbLook(1f, 1f, 0f, 0f), look())
        assertEquals(Tab.History, tab)
    }
}

/** With the system's Remove animations on, a tap lands the pill at once and never grows the bar or the pill, not even for a frame. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
@OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
class ThumbTapNoMotionTest {
    @get:Rule val rule = createComposeRule(effectContext = object : androidx.compose.ui.MotionDurationScale { override val scaleFactor = 0f })

    @Test fun aTapJumpsWithoutGrowing() {
        var seg by mutableStateOf(0)
        rule.setContent { GzTheme(Palettes.glass) { Segmented(listOf("Day", "Week", "Month"), seg, { seg = it }) } }
        rule.waitForIdle()
        val b = rule.onNodeWithText("Month").fetchSemanticsNode().boundsInRoot
        rule.mainClock.autoAdvance = false
        rule.onRoot().performTouchInput { down(b.center); up() }
        repeat(20) { f ->
            rule.mainClock.advanceTimeByFrame()
            val l = rule.onNode(SemanticsMatcher.keyIsDefined(ThumbLookKey)).fetchSemanticsNode().config[ThumbLookKey]()
            assertEquals("swell at frame $f", 1f, l.swell, 1e-3f)
            assertEquals("lift at frame $f", 0f, l.lift, 1e-3f)
        }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(2, seg)
        assertEquals(2f, rule.onNode(SemanticsMatcher.keyIsDefined(ThumbLookKey)).fetchSemanticsNode().config[ThumbLookKey]().x, 0f)
    }
}
