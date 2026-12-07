package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.SetKey
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.sync.Mirror
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** A cleared set and a deleted weigh-in each offer Undo, and Undo puts back exactly what was there; Back mid-workout returns to it. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class UndoAppTest {
    private val log get() = File(ApplicationProvider.getApplicationContext<Application>().filesDir, Mirror.NAME)

    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            dev.gzclp.tracker.AppModel.reset()
            Demo.build(log)
        }

        override fun after() = dev.gzclp.tracker.AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun clickLabel(label: String) = SemanticsMatcher("click label $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }
    private fun tap(text: String) = rule.onAllNodesWithText(text).onFirst().performClick().also { rule.waitForIdle() }

    @Test fun undoingAClearedSetPutsItBackWithItsTimeWeightRepsAndRpe() {
        val key = SetKey("squat", Tier.T1, 3)
        val saved = Store(log).state.value.active!!.sets[key]
        assertNotNull("the demo has squat set 3 logged", saved)
        rule.onNode(clickLabel("Clear Squat set 3")).performScrollTo().performClick()
        rule.waitForIdle()
        rule.waitUntil(5000) { Store(log).state.value.active!!.sets[key] == null }
        rule.onNodeWithText("Cleared Squat set 3").assertExists()
        tap("Undo")
        rule.waitUntil(5000) { Store(log).state.value.active!!.sets[key] != null }
        assertEquals(saved, Store(log).state.value.active!!.sets[key])
        rule.onNode(clickLabel("Clear Squat set 3")).assertExists()
    }

    /** Back from another tab mid-workout returns to the workout, not to Exercises. */
    @Test fun backFromHistoryMidWorkoutLandsOnTheWorkout() {
        tap("History")
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        rule.waitForIdle()
        val workout = listOf("End workout", "Skip rest").sumOf { rule.onAllNodesWithText(it).fetchSemanticsNodes().size }
        assertTrue("not on the workout", workout > 0)
    }

    @Test fun deletingAWeighInOffersUndo() {
        val before = Store(log).state.value.bodyWeights
        val last = before.values.maxBy { it.at }
        tap("Exercises")
        tap("Body weight")
        rule.onAllNodesWithText(Fmt.lb(last.lb)).onFirst().performClick()
        rule.waitForIdle()
        rule.onNodeWithText("Edit weigh-in").assertExists()
        tap("Delete weigh-in")
        rule.waitUntil(5000) { Store(log).state.value.bodyWeights.size == before.size - 1 }
        rule.onNodeWithText("Deleted weigh-in").assertExists()
        tap("Undo")
        rule.waitUntil(5000) { Store(log).state.value.bodyWeights == before }
    }
}
