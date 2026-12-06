package dev.gzclp.tracker.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * An exercise's page, with a page pushed over it and then Back, comes back as it was left (#187): scrolled past its title,
 * its small bar is up from its first frame back; reached by a ladder step and scrolled since, it keeps the scroll it was
 * left at, not the one the step opened it at.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h700dp-420dpi")
class ExerciseKeepsPlaceTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val idle = Demo.state.copy(active = null)
    private var route by mutableStateOf<String?>(FROM)

    private fun show() = rule.setContent {
        GzTheme(Palettes.light) {
            BackStack(route, { when (it) { null -> 0; OVER -> 2; else -> 1 } }, { route != null }, { null }, { route = null }) { r ->
                when (r) {
                    null -> Box(Modifier.fillMaxSize())
                    OVER -> Box(Modifier.fillMaxSize())
                    else -> ExerciseScreen(idle, r, { route = null }, {}, today = Demo.today, onOpen = { route = it })
                }
            }
        }
    }

    /** Pushes a page over [id]'s and goes Back to it. */
    private fun overAndBack(id: String) {
        route = OVER
        rule.waitForIdle()
        route = id
    }

    private fun titleTop(id: String) = rule.onNode(isHeading() and hasText(idle.name(id))).fetchSemanticsNode().boundsInRoot.top

    /** How many times [id]'s name shows: one more once the bar's small title is up. */
    private fun names(id: String) = rule.onAllNodes(hasText(idle.name(id)), useUnmergedTree = true).fetchSemanticsNodes().size

    @Test fun theBarIsUpOnTheFirstFrameBack() {
        show()
        val top = titleTop(FROM)
        val atTop = names(FROM)
        rule.onNode(hasText(idle.name(TO)) and hasClickAction()).performScrollTo()
        rule.waitForIdle()
        assertTrue("the page did not scroll past its title", titleTop(FROM) < top - 100f)
        assertEquals("the bar is not up before the push", atTop + 1, names(FROM))
        overAndBack(FROM)
        rule.mainClock.autoAdvance = false
        repeat(10) { if (rule.onAllNodes(isHeading() and hasText(idle.name(FROM))).fetchSemanticsNodes().isEmpty()) rule.mainClock.advanceTimeByFrame() }
        assertEquals("the bar was not up on the first frame back", atTop + 1, names(FROM))
    }

    @Test fun aLadderStepKeepsTheScrollItWasLeftAt() {
        show()
        val row = rule.onNode(hasText(idle.name(TO)) and hasClickAction())
        row.performScrollTo()
        rule.waitForIdle()
        row.performClick()
        rule.waitForIdle()
        val opened = titleTop(TO)
        rule.onNode(hasScrollAction()).performTouchInput { swipeDown() }
        rule.waitForIdle()
        val left = titleTop(TO)
        assertTrue("the page did not scroll away from where the step opened it: $opened then $left", left > opened + 100f)
        overAndBack(TO)
        rule.waitForIdle()
        assertEquals("the page came back at another scroll", left, titleTop(TO), 0.5f)
    }

    private companion object {
        const val FROM = "push_up"
        const val TO = "archer_push_up"
        const val OVER = "over"
    }
}
