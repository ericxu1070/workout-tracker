package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTouchInput
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assume.assumeNotNull
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * Loaded's motion as frames, for the PR: a push, the Muscle filter's sheet opening, and a step tapped under Learn in this
 * order (`./gradlew recordRoborazziDebug --tests '*MotionShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class MotionShots {
    @get:Rule val rule = createComposeRule()
    private val idle = Demo.state.copy(active = null)
    private var route by mutableStateOf<String?>(null)
    private val list = LazyListState()

    private fun out(): File {
        val out = System.getProperty("gzclp.shots")
        assumeNotNull(out)
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
        return File(out)
    }

    private fun show(start: String? = null, loaded: Boolean = true) {
        route = start
        rule.setContent {
            val motion = remember { Motion(if (loaded) LoadedEffects else emptySet()) }
            CompositionLocalProvider(LocalMotion provides motion) {
                GzTheme(if (loaded) Palettes.light.glassed else Palettes.light) {
                    Box(Modifier.fillMaxSize().watchTaps(motion)) {
                        BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
                            if (r == null) TabFrame(Tab.Exercises, {}) { ExercisesScreen(idle, { route = it }, {}, {}, today = Demo.today, list = list) }
                            else ExerciseScreen(idle, r, { route = null }, {}, today = Demo.today, onOpen = { route = it })
                        }
                    }
                }
            }
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
    }

    private fun frames(name: String, at: List<Long> = listOf(0, 50, 100, 150, 250, 450)) {
        var now = 0L
        for (t in at) {
            rule.mainClock.advanceTimeBy(t - now)
            now = t
            rule.onRoot().captureRoboImage(File(out(), "$name-%03d.png".format(t)).path)
        }
    }

    /** Squat's page pushed with no row armed: in Loaded it once rose from the middle of the screen; now it slides in. */
    @Test fun push() {
        out()
        show()
        route = "squat"
        frames("push")
    }

    @Test fun sheet() {
        out()
        show()
        rule.onAllNodesWithText("All muscles").onFirst().performTouchInput { click() }
        frames("sheet")
    }

    /** Bench press opened from its row, then Back, and the list scrolled 600 px over the next 300 ms, starting 60 ms in. */
    private fun backThenScroll(loaded: Boolean) {
        val look = if (loaded) "loaded" else "performance"
        out()
        show(loaded = loaded)
        rule.mainClock.autoAdvance = true
        rule.onNode(androidx.compose.ui.test.hasScrollToNodeAction()).performScrollToNode(hasText("Bench press") and hasClickAction())
        rule.runOnIdle { kotlinx.coroutines.runBlocking { list.scrollBy(250f) } }
        rule.waitForIdle()
        rule.onAllNodes(hasText("Bench press") and hasClickAction()).onFirst().performClick()
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.mainClock.advanceTimeBy(1500)
        rule.onNode(androidx.compose.ui.test.hasContentDescription("Back") and hasClickAction()).performClick()
        for (k in 0 until 50) {
            if (k in 4 until 23) rule.runOnIdle { list.dispatchRawDelta(-600f / 19) }
            rule.mainClock.advanceTimeBy(16)
            if (k % 3 == 0 || k == 49) rule.onRoot().captureRoboImage(File(out(), "$look-back-%02d.png".format(k)).path)
        }
        rule.mainClock.advanceTimeBy(2000)
        rule.onRoot().captureRoboImage(File(out(), "$look-back-rest.png").path)
    }

    @Test fun backThenScrollLoaded() = backThenScroll(true)
    @Test fun backThenScrollPerformance() = backThenScroll(false)

    /** Ladder pages with the most room kept for a longer step: Muscle-up's How to do it, and Pike push-up's name. */
    private fun roomKept(id: String) {
        out()
        show(id)
        rule.mainClock.advanceTimeBy(1000)
        rule.onRoot().captureRoboImage(File(out(), "room-$id.png").path)
    }

    @Test fun roomKeptMuscleUp() = roomKept("muscle_up")
    @Test fun roomKeptPikePushUp() = roomKept("pike_push_up")

    /** Push-up's page scrolled to its ladder, then Archer push-up tapped on it: before, the first frame, and at rest. */
    @Test @Config(qualifiers = "w411dp-h700dp-420dpi") fun ladder() {
        out()
        show("push_up")
        rule.mainClock.autoAdvance = true
        rule.onNode(hasText("Archer push-up") and hasClickAction()).performScrollTo()
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.onRoot().captureRoboImage(File(out(), "ladder-before.png").path)
        rule.onNode(hasText("Archer push-up") and hasClickAction()).performClick()
        frames("ladder", listOf(16, 32, 48, 100, 1000))
    }
}
