package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs

/**
 * The Exercises tab at rest shows its large title whole. In Liquid Glass the search field's sticky header painted the page
 * 36 dp up over the title's lower half, on the owner's phone and here alike; font scale and the status bar did not matter.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class LargeTitleAtRestTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun theExercisesTitleIsWholeAtRestInEachLookFontScaleAndInset() {
        var look by mutableStateOf(Palettes.darkBlue)
        var scale by mutableStateOf(1f)
        var inset by mutableStateOf(0)
        rule.setContent {
            val d = LocalDensity.current
            val motion = remember(look) { Motion(if (look.glass) LoadedEffects else emptySet()) }
            CompositionLocalProvider(LocalDensity provides Density(d.density, scale), LocalMotion provides motion) {
                GzTheme(look) {
                    Box(Modifier.fillMaxSize().padding(top = with(d) { inset.toDp() })) {
                        TabFrame(Tab.Exercises, {}) { ExercisesScreen(Demo.state.copy(active = null), {}, {}, {}, today = Demo.today) }
                    }
                }
            }
        }
        rule.mainClock.autoAdvance = false
        val cut = mutableListOf<String>()
        for (p in listOf(Palettes.darkBlue, Palettes.glass)) for (s in listOf(1f, 1.1f, 1.3f, 2f)) for (i in listOf(0, 80)) {
            look = p; scale = s; inset = i
            rule.mainClock.advanceTimeBy(1000)
            val title = rule.onAllNodesWithText("Exercises").fetchSemanticsNodes().map { it.boundsInRoot }.minBy { it.top }
            val view = rule.activity.window.decorView
            val image = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888).also { view.draw(Canvas(it)) }
            val px = IntArray(image.width * image.height).also { image.getPixels(it, 0, image.width, 0, 0, image.width, image.height) }
            val bg = p.bg.toArgb()
            fun ink(c: Int) = (0..2).sumOf { abs((c shr (it * 8) and 0xff) - (bg shr (it * 8) and 0xff)) } > 120
            val rows = (title.center.y.toInt() until title.bottom.toInt().coerceAtMost(image.height))
            val inked = rows.count { y -> (title.left.toInt() until title.right.toInt()).any { x -> ink(px[y * image.width + x]) } }
            if (inked < rows.count() / 3) cut += "${p.id} at ${s}x with a ${i} px inset: $inked of ${rows.count()} lower rows inked"
        }
        assertTrue("the large title is cut: $cut", cut.isEmpty())
    }
}
