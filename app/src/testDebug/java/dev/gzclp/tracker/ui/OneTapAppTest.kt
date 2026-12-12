package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.log.SetKey
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.sync.Mirror
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** In the app, a fast second tap on a set's check or on the Food tab's water pill writes no second line. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class OneTapAppTest {
    private val log get() = File(ApplicationProvider.getApplicationContext<Application>().filesDir, Mirror.NAME)

    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            dev.gzclp.tracker.AppModel.reset()
            Demo.build(log)
        }

        override fun after() = dev.gzclp.tracker.AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun lines() = log.readLines().count { it.isNotBlank() }
    private fun clickLabel(label: String) = SemanticsMatcher("click label $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }

    @Test fun aDoubleTapOnASetsCheckLogsTheSetOnce() {
        val s = Store(log).state.value
        val a = s.active!!
        val (ex, i) = s.exercises(a.day).firstNotNullOf { ex -> (1..ex.scheme.sets).firstOrNull { SetKey(ex.id, ex.tier, it) !in a.sets }?.let { ex to it } }
        val before = lines()
        rule.onNode(clickLabel("Log ${ex.name} set $i")).performScrollTo()
        rule.tapTwice({ rule.onNode(clickLabel("Log ${ex.name} set $i")) }, { rule.onNode(clickLabel("Clear ${ex.name} set $i")) })
        assertEquals(before + 1, lines())
        assertNotNull(Store(log).state.value.active!!.sets[SetKey(ex.id, ex.tier, i)])
    }

    @Test fun aDoubleTapOnTheFoodTabsWaterPillLogsOneCup() {
        rule.onAllNodesWithText("Food").onFirst().performClick()
        rule.waitForIdle()
        val ml = dev.gzclp.tracker.AppModel.get(ApplicationProvider.getApplicationContext()).waterCupMl
        val before = lines()
        val pill = rule.onNodeWithContentDescription("Log $ml ml of water").performScrollTo()
        rule.tapTwice({ pill }, { pill })
        assertEquals(before + 1, lines())
    }
}
