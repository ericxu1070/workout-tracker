package dev.gzclp.tracker.ui

import android.os.Looper
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.Recomposer
import androidx.compose.ui.platform.findViewTreeCompositionContext
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Duration

/**
 * The library at rest asks for no frames: each row's figure is its move's still, not a playing rep. Run outside a compose
 * test rule, which stops infinite animations, so a figure that played would ask for frames here as it does on a phone.
 * It destroys its activity at the end: a composition left up stays registered for Compose's snapshot changes, and its
 * queue keeps every later state change, with the screens behind them, for the rest of the run.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class LibraryAtRestTest {
    @Test fun theLibraryAsksForNoFramesAtRest() {
        val controller = Robolectric.buildActivity(ComponentActivity::class.java).setup()
        val activity = controller.get()
        activity.setContent { GzTheme(Palettes.light) { ExercisesScreen(Demo.state.copy(active = null), {}, {}, {}, today = Demo.today) } }
        val main = shadowOf(Looper.getMainLooper())
        val recomposer = activity.findViewById<ViewGroup>(android.R.id.content).getChildAt(0).findViewTreeCompositionContext() as Recomposer
        // Its first half second: each row's still is drawn live once and kept.
        main.idleFor(Duration.ofMillis(500))
        // Then, every 100 ms for a second, nothing waits on a frame. Playing, the rows' clock always did.
        try {
            repeat(10) {
                main.idleFor(Duration.ofMillis(100))
                assertFalse("the library waits on a frame at rest", recomposer.hasPendingWork)
            }
        } finally {
            controller.pause().stop().destroy()
            main.idle()
        }
    }
}
