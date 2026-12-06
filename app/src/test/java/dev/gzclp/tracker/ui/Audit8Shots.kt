package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalInspectionMode
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.util.TimeZone

/**
 * What issue 184 changed: the exercise page's Add to split and Quick log, Social's friend code, friends and feed, the body weight
 * chart's dates, and the Percentile view opened from Strength, at a 411 dp phone at 100% text and a 320 dp one at 200%, in
 * Performance and Liquid Glass: `./gradlew recordRoborazziDebug --tests '*Audit8Shots*' -PgzclpShots=<absolute dir>` writes
 * them to `<absolute dir>/audit8`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class Audit8Shots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "audit8")
    private val looks = listOf(Palettes.dark, Palettes.glass)
    private val sizes = listOf(Triple("w411", 411, 1f), Triple("w320-x2", 320, 2f))
    private val idle = Demo.state.copy(active = null)

    private fun shots(name: String, height: Int = 891, content: @Composable () -> Unit) {
        out.mkdirs()
        for (p in looks) for ((size, w, scale) in sizes) {
            RuntimeEnvironment.setQualifiers("w${w}dp-h${height}dp-420dpi")
            RuntimeEnvironment.setFontScale(scale)
            captureRoboImage(File(out, "${p.id}-$name-$size.png").path) {
                CompositionLocalProvider(LocalInspectionMode provides true) { GzTheme(p) { Box(Modifier.fillMaxSize()) { content() } } }
            }
        }
        RuntimeEnvironment.setQualifiers("w411dp-h891dp-420dpi")
        RuntimeEnvironment.setFontScale(1f)
    }

    @Test fun exerciseButtons() = shots("exercise-buttons", height = 4000) { ExerciseScreen(idle, "bench", {}, {}) }

    @Test fun social() {
        TimeZone.setDefault(TimeZone.getTimeZone(SocialDemo.zone))
        shots("social", height = 6000) { SocialScreen(SocialDemo.account, SocialDemo.ui, SocialDemo.today, {}, {}, {}, {}, {}, {}, {}) }
    }

    @Test fun bodyWeight() = shots("body-weight") { BodyWeightScreen(idle, Demo.today, {}, {}, {}) }

    @Test fun percentileFromStrength() =
        shots("percentile") { ExerciseScreen(idle, "bench", {}, {}, birthYear = 1992, today = Demo.today, initialView = 2) }
}
