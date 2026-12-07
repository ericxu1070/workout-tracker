package dev.gzclp.tracker.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Density
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.text.TextLayoutResult
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.OffsetDateTime

/**
 * Every set row's check, and every hold's timer, keeps its full 44 dp, and Add RPE is never cut: a two-sided lift, a one-sided lift,
 * a two-sided hold and a one-sided hold, at 320, 360, 393 and 411 dp, with text at 100%, 130% and 200%, the RPE line hidden and shown.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class SetRowCheckTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    private val now = OffsetDateTime.parse("2026-12-07T09:30:00-08:00")
    private val moves = listOf("Bench press", "Pistol squat", "Plank", "Side plank")

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    /** A started split day of [moves], their weights set. */
    private fun day(): AppState {
        var s = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
            .then { Commands.logBodyWeight(it, null, now.minusDays(1), 180.0) }
            .then { Commands.copySplit(it, "full_body", "Mixed") }
        val split = s.customPrograms.keys.single()
        s = s.then { Commands.chooseProgram(it, split) }
        val d = s.nextDay
        for (slot in d.slots) s = s.then { Commands.removeSplitExercise(it, split, d.id, slot.ex) }
        for (m in moves) s = s.then { Commands.addSplitExercise(it, split, d.id, m) }
        while (true) {
            val ex = Commands.missingWeight(s) ?: break
            s = s.then { Commands.startingWeight(it, ex, 100) }
        }
        return s.then { Commands.start(it, now) }
    }

    /** The cases at this test's width whose check or timer is narrower than 44 dp or leaves the screen. */
    private fun shortButtons(width: Int): List<String> {
        val state = day()
        var scale by mutableFloatStateOf(1f)
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, scale)) {
                GzTheme(Palettes.dark) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) }
            }
        }
        val d = rule.density.density
        val failures = mutableListOf<String>()
        fun measure(case: String) {
            rule.waitForIdle()
            val screen = rule.onAllNodes(isRoot()).fetchSemanticsNodes().first().boundsInRoot.right
            for (m in moves) for (label in listOf("Log $m set 1", "Start timer, $m set 1", "Start timer, $m set 1 left", "Start timer, $m set 1 right")) {
                val b = rule.onAllNodesWithContentDescription(label).fetchSemanticsNodes().firstOrNull()?.boundsInRoot ?: continue
                if (b.width / d < 43.5f || b.right > screen + 0.5f) failures += "w$width $case: \"$label\" is ${"%.1f".format(b.width / d)} dp wide, right edge ${"%.1f".format(b.right / d)} of ${"%.1f".format(screen / d)}"
            }
            for (m in moves) for (label in listOf("Add RPE for $m", "Hide RPE for $m")) {
                val node = rule.onAllNodesWithContentDescription(label).fetchSemanticsNodes().firstOrNull() ?: continue
                val layouts = mutableListOf<TextLayoutResult>()
                node.config[SemanticsActions.GetTextLayoutResult].action!!(layouts)
                layouts.firstOrNull { it.size.width < it.multiParagraph.intrinsics.maxIntrinsicWidth - 1f }?.let { failures += "w$width $case: \"$label\" is cut to ${it.size.width / d} of ${it.multiParagraph.intrinsics.maxIntrinsicWidth / d} dp" }
            }
        }
        for (s in listOf(1f, 1.3f, 2f)) {
            scale = s
            measure("text ${(s * 100).toInt()}%, RPE hidden")
            toggle("Add")
            measure("text ${(s * 100).toInt()}%, RPE shown")
            toggle("Hide")
        }
        return failures
    }

    /** Taps each move's Add RPE, or Hide RPE, where its RPE field is tucked behind one. */
    private fun toggle(verb: String) {
        for (m in moves) rule.onAllNodesWithContentDescription("$verb RPE for $m").fetchSemanticsNodes().firstOrNull()?.let {
            rule.onAllNodesWithContentDescription("$verb RPE for $m")[0].performClick()
        }
    }

    private fun check(width: Int) = shortButtons(width).let { assertTrue(it.joinToString("\n"), it.isEmpty()) }

    @Config(qualifiers = "w320dp-h4000dp-420dpi") @Test fun everyButtonKeeps44dpAt320() = check(320)
    @Config(qualifiers = "w360dp-h4000dp-420dpi") @Test fun everyButtonKeeps44dpAt360() = check(360)
    @Config(qualifiers = "w393dp-h4000dp-420dpi") @Test fun everyButtonKeeps44dpAt393() = check(393)
    @Config(qualifiers = "w411dp-h4000dp-420dpi") @Test fun everyButtonKeeps44dpAt411() = check(411)
}
