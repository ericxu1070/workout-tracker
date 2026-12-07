package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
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
import kotlin.math.abs
import kotlin.math.ceil

/**
 * Every width from 320 to 440 dp, text at 100% to 200%, the RPE line hidden and shown, for a two-sided lift, a one-sided lift, a
 * two-sided hold and a one-sided hold: every check and timer keeps its full 44 dp inside the row, Add RPE and Hide RPE are never
 * cut, and the RPE field on its own line starts under the weight field,
 * or 4 dp past its label where the label is wider (1.1 dp at 200% text). Run at two densities, since the row rounds to whole pixels.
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

    /** Taps each move's Add RPE, or Hide RPE, where its RPE field is tucked behind one. */
    private fun toggle(verb: String) {
        for (m in moves) if (rule.onAllNodesWithContentDescription("$verb RPE for $m").fetchSemanticsNodes().isNotEmpty()) {
            rule.onAllNodesWithContentDescription("$verb RPE for $m")[0].performClick()
        }
    }

    /** Every miss across the sweep, each as its case and the widths it shows at. */
    private fun sweep(): List<String> {
        val state = day()
        var scale by mutableFloatStateOf(1f)
        var width by mutableIntStateOf(320)
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, scale)) {
                GzTheme(Palettes.dark) {
                    Box(Modifier.width(width.dp)) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) }
                }
            }
        }
        val d = rule.density.density
        val check = with(rule.density) { CHECK.roundToPx() }
        val gap = with(rule.density) { Space.xs.roundToPx() }
        val fieldPad = with(rule.density) { Space.md.roundToPx() }
        val misses = linkedMapOf<String, MutableList<Int>>()
        fun miss(case: String, what: String) = misses.getOrPut("$case: $what") { mutableListOf() }.add(width)
        fun measure(case: String) {
            rule.waitForIdle()
            val box = with(rule.density) { width.dp.roundToPx() }
            val end = box - rule.onAllNodesWithText("Set").fetchSemanticsNodes().first().boundsInRoot.left
            for (m in moves) for (label in listOf("Log $m set 1", "Start timer, $m set 1", "Start timer, $m set 1 left", "Start timer, $m set 1 right")) {
                val b = rule.onAllNodesWithContentDescription(label).fetchSemanticsNodes().firstOrNull()?.boundsInRoot ?: continue
                if (b.width < check - 0.5f) miss(case, "\"$label\" narrow (${"%.1f".format(b.width / d)} dp)")
                if (b.right > end + 0.5f) miss(case, "\"$label\" past the row's end")
            }
            for (m in moves) for (label in listOf("Add RPE for $m", "Hide RPE for $m")) {
                val node = rule.onAllNodesWithContentDescription(label).fetchSemanticsNodes().firstOrNull() ?: continue
                val layouts = mutableListOf<TextLayoutResult>()
                node.config[SemanticsActions.GetTextLayoutResult].action!!(layouts)
                if (layouts.any { it.size.width < it.multiParagraph.intrinsics.maxIntrinsicWidth - 1f }) miss(case, "\"$label\" cut")
                if (node.boundsInRoot.right > end + 0.5f) miss(case, "\"$label\" past the row's end")
            }
            val labels = rule.onAllNodesWithText("RPE").fetchSemanticsNodes()
            for (m in moves) {
                val rpe = rule.onAllNodesWithContentDescription("$m set 1 RPE").fetchSemanticsNodes().firstOrNull()?.boundsInRoot ?: continue
                val weight = rule.onAllNodesWithContentDescription("$m set 1 weight").fetchSemanticsNodes().first().boundsInRoot
                if (rpe.top < weight.bottom) continue
                val label = labels.first { it.boundsInRoot.right <= rpe.left && it.boundsInRoot.top < rpe.center.y && it.boundsInRoot.bottom > rpe.center.y }
                val layouts = mutableListOf<TextLayoutResult>()
                label.config[SemanticsActions.GetTextLayoutResult].action!!(layouts)
                val text = label.boundsInRoot.left + ceil(layouts.first().multiParagraph.intrinsics.maxIntrinsicWidth)
                val at = maxOf(weight.left, text + gap + fieldPad)
                val where = "starts at ${"%.2f".format(rpe.left / d)} dp, the weight field at ${"%.2f".format(weight.left / d)}, the label ends at ${"%.2f".format(text / d)}"
                if (abs(rpe.left - at) > 1.01f) miss(case, "\"$m\" RPE field off the larger of the weight field and the label plus 4 dp: $where")
                if (rpe.left - weight.left > 1.5f * d) miss(case, "\"$m\" RPE field more than 1.5 dp right of the weight field: $where")
            }
        }
        for (s in listOf(1f, 1.15f, 1.3f, 1.5f, 1.8f, 2f)) for (w in 320..440) {
            scale = s
            width = w
            measure("text ${(s * 100).toInt()}%, RPE hidden")
            toggle("Add")
            measure("text ${(s * 100).toInt()}%, RPE shown")
            toggle("Hide")
        }
        return misses.map { (k, v) -> "$k at ${v.joinToString()} dp" }
    }

    private fun check() = sweep().let { assertTrue(it.joinToString("\n"), it.isEmpty()) }

    @Config(qualifiers = "w480dp-h4000dp-420dpi") @Test fun everyWidthAt420dpi() = check()
    @Config(qualifiers = "w480dp-h4000dp-440dpi") @Test fun everyWidthAt440dpi() = check()
}
