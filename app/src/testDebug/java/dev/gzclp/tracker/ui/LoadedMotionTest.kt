package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.RoborazziTaskType
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.math.abs
import kotlin.math.max

/**
 * Loaded moves as Performance does: a push, a pop and a sheet, run side by side in the two modes on one clock, draw the same
 * frame at every step. Both halves use the plain palette, so Liquid Glass's surfaces, which Loaded alone has, are left out.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
/** 400 dp wide, so each half is a whole number of pixels and the two line up pixel for pixel. */
@Config(sdk = [35], qualifiers = "w400dp-h891dp-420dpi")
class LoadedMotionTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    @get:Rule val dir = TemporaryFolder()

    private var route by mutableStateOf<String?>(null)
    private var sheet by mutableStateOf(false)

    @Test fun aPushAPopAndASheetDrawTheSameFramesInBothModes() {
        rule.setContent {
            GzTheme(Palettes.light) {
                Row(Modifier.fillMaxSize()) {
                    for (fx in listOf(LoadedEffects, emptySet())) {
                        val motion = remember { Motion(fx) }
                        CompositionLocalProvider(LocalMotion provides motion) {
                            Box(Modifier.weight(1f).fillMaxHeight().clipToBounds()) { Stage() }
                        }
                    }
                }
            }
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        steps("push") { route = "page" }
        steps("pop") { route = null }
        steps("sheet") { sheet = true }
        steps("sheet closing") { sheet = false }
    }

    @androidx.compose.runtime.Composable
    private fun Stage() {
        BackStack(route, { if (it == null) 0 else 1 }, { route != null }, { null }, { route = null }) { r ->
            Box(Modifier.fillMaxSize().background(if (r == null) Color.White else Color(0xFF3060C0))) {
                Box(Modifier.offset(24.dp, 120.dp).size(120.dp, 48.dp).background(if (r == null) Color(0xFFC03030) else Color.White))
            }
        }
        Sheet(sheet, { sheet = false }, backdrop = null) {
            Box(Modifier.fillMaxWidth().height(240.dp).background(Color(0xFF30A060)))
        }
    }

    /** Makes [change], then compares the two halves on each frame from the next one until the motion has long settled. */
    private fun steps(what: String, change: () -> Unit) {
        rule.runOnIdle(change)
        var ms = 0
        for (step in listOf(16, 16, 16, 34, 50, 50, 100, 150, 300)) {
            rule.mainClock.advanceTimeBy(step.toLong())
            ms += step
            val b = shot("$what-$ms")
            val half = b.width / 2
            var most = 0
            for (y in 0 until b.height step 3) for (x in 0 until half step 3) {
                val l = b.getPixel(x, y)
                val r = b.getPixel(x + half, y)
                most = max(most, max(abs(android.graphics.Color.red(l) - android.graphics.Color.red(r)), max(abs(android.graphics.Color.green(l) - android.graphics.Color.green(r)), abs(android.graphics.Color.blue(l) - android.graphics.Color.blue(r)))))
            }
            assertTrue("$what, $ms ms in: Loaded's frame differs from Performance's by $most of 255", most <= 8)
        }
    }

    private fun shot(name: String): Bitmap {
        val f = File(dir.root, "$name.png")
        rule.onRoot().captureRoboImage(f.path, RoborazziOptions(taskType = RoborazziTaskType.Record))
        return BitmapFactory.decodeFile(f.path)
    }
}
