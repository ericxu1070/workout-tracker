package dev.gzclp.tracker.ui

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertContentDescriptionContains
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.percentOffset
import androidx.compose.ui.test.performTouchInput
import dev.gzclp.tracker.log.CardioRun
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.MuscleSpan
import dev.gzclp.tracker.log.muscleWindow
import dev.gzclp.tracker.log.muscleWork
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class MuscleMapTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val sunday = Demo.today.minusDays(1)
    private val idle = Demo.state.copy(active = null)

    @Test fun theAppOpensOnExercisesUnlessASessionIsRunning() {
        assertEquals(Tab.Exercises, homeTab(idle))
        assertEquals(Tab.Workout, homeTab(Demo.state))
        assertEquals(Tab.Workout, homeTab(idle.copy(cardioActive = CardioRun("c", "run", "Run", Demo.now))))
    }

    @Test fun frontAndBackFiguresShareScaleAndBaseline() {
        for (g in listOf("m", "f")) {
            val (front, back) = listOf("${g}f", "${g}b").mapIndexed { i, id ->
                val v = BodyPaths.views.getValue(id)
                val f = fit(v, i, 1080f, 900f, 40f)
                val b = (v.parts.map { it.second } + v.outline).map { it.getBounds() }
                listOf((b.minOf { it.top } - v.y) * f.s + f.dy, (b.maxOf { it.bottom } - v.y) * f.s + f.dy, (b.maxOf { it.right } - b.minOf { it.left }) * f.s)
            }
            for ((k, what) in listOf("top", "bottom", "width").withIndex()) assertEquals("$g $what", front[k], back[k], 2f)
        }
    }

    @Test fun aDayWithNoSetsKeysAsNoSets() {
        rule.setContent { GzTheme(Palettes.darkBlue) { MuscleScale(emptyMap(), 1) } }
        rule.onNodeWithText("No sets").assertExists()
        rule.onAllNodesWithText("0 to", substring = true).assertCountEquals(0)
    }

    @Test fun tappingAMuscleShowsItsNameAndSets() {
        val week = muscleWindow(sunday, MuscleSpan.Week)
        val chest = idle.muscleWork(week.first, week.second).getValue(Muscle.CHEST).sets
        rule.setContent { GzTheme(Palettes.darkBlue) { ExercisesScreen(idle, {}, {}, {}, today = sunday) } }
        val map = rule.onNodeWithContentDescription("Muscles worked: ", substring = true)
        map.assertExists()
        // The front figure's chest, in a 340 dp tall chart on a 411 dp wide screen.
        map.performTouchInput { click(percentOffset(0.244f, 0.255f)) }
        rule.onNodeWithText("Chest").assertExists()
        rule.onNodeWithText("$chest sets").assertExists()
        // Between the figures is no muscle, so the name goes.
        map.performTouchInput { click(percentOffset(0.5f, 0.5f)) }
        rule.onAllNodesWithText("Chest").assertCountEquals(0)
    }

    @Test fun aTapJustOutsideAMusclePicksItAndAFarOneNothing() {
        val v = BodyPaths.views.getValue("mf")
        // The leftmost muscle on the front figure: nothing but skin lies left of it.
        val (m, path) = v.parts.filter { it.first != null }.minBy { it.second.getBounds().left }
        val b = path.getBounds()
        val y = b.center.y
        // Walk in from the left to the muscle's edge on that row.
        val edge = generateSequence(b.left - 2f) { it + 1f }.first { v.muscleAt(it, y, 0f) != null }
        assertEquals(m, v.muscleAt(edge, y, 0f))
        assertEquals(null, v.muscleAt(edge - 4f, y, 0f))
        assertEquals(m, v.muscleAt(edge - 4f, y, 6f))
        assertEquals(null, v.muscleAt(edge - 40f, y, 6f))
    }

    @Test fun theSwitchHoldsDayWeekAndMonthAndStartsOnWeek() {
        // The last day lifted, so Day has sets of its own, fewer than its week's.
        val day = idle.sessions.maxOf { it.startedAt }.toLocalDate()
        rule.setContent { GzTheme(Palettes.darkBlue) { ExercisesScreen(idle, {}, {}, {}, today = day) } }
        rule.onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).assertCountEquals(3)
        val said = { span: MuscleSpan ->
            val w = muscleWindow(day, span)
            val n = idle.muscleWork(w.first, w.second)[Muscle.QUADS]?.sets ?: 0
            "Quads ${if (n == 1) "1 set" else "$n sets"}"
        }
        assertNotEquals(said(MuscleSpan.Day), said(MuscleSpan.Week))
        rule.onNodeWithContentDescription("Muscles worked: ", substring = true).assertContentDescriptionContains(said(MuscleSpan.Week), substring = true)
        rule.onNodeWithText("Day").performClick()
        rule.waitForIdle()
        rule.onNodeWithContentDescription("Muscles worked: ", substring = true).assertContentDescriptionContains(said(MuscleSpan.Day), substring = true)
    }
}
