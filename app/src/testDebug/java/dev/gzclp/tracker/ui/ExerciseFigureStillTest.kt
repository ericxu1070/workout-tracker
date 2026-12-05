package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.platform.InfiniteAnimationPolicy
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.log.AppState
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * An exercise page's figure turns while animations are on, and holds still once Remove animations is turned on while away from the app.
 * As on a phone, infinite animations run and animation durations follow the system setting live.
 */
@OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ExerciseFigureStillTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>(
        effectContext = object : InfiniteAnimationPolicy {
            override suspend fun <R> onInfiniteOperation(block: suspend () -> R): R = block()
        } + object : MotionDurationScale {
            override val scaleFactor get() = Settings.Global.getFloat(ApplicationProvider.getApplicationContext<android.app.Application>().contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        },
    )

    private fun top(): Bitmap {
        rule.waitForIdle()
        val v = rule.activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { rule.runOnUiThread { v.draw(android.graphics.Canvas(it)) } }
        return Bitmap.createBitmap(b, 0, 0, b.width / 2, b.height / 3)
    }

    private fun moves(): Boolean {
        rule.mainClock.advanceTimeBy(500)
        val a = top()
        rule.mainClock.advanceTimeBy(700)
        return !a.sameAs(top())
    }

    @Test fun theFigureStopsWhenRemoveAnimationsTurnsOnWhileAway() {
        rule.mainClock.autoAdvance = false
        rule.setContent { GzTheme(Palettes.dark) { ExerciseScreen(AppState(), "squat", {}, {}) } }
        assertTrue("the figure turns with animations on", moves())
        Settings.Global.putFloat(rule.activity.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 0f)
        rule.activityRule.scenario.moveToState(Lifecycle.State.STARTED)
        rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
        assertFalse("the figure still turns", moves())
    }
}
