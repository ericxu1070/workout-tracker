package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalInspectionMode
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.log.Deletion
import dev.gzclp.tracker.log.weighIns
import dev.gzclp.tracker.log.weighInScale
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.util.TimeZone

/**
 * What issue 181 changed: the sheets that put two pills side by side, Social's request rows, the strength suggestion on the
 * Workout tab and Upcoming, and the exercise page's figure, at a 411 dp phone at 100% text and a 320 dp one at 200%, in
 * Performance and Liquid Glass: `./gradlew recordRoborazziDebug --tests '*Audit7Shots*' -PgzclpShots=<absolute dir>` writes
 * them to `<absolute dir>/audit7`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class Audit7Shots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "audit7")
    private val looks = listOf(Palettes.dark, Palettes.glass)
    private val sizes = listOf(Triple("w411", 411, 1f), Triple("w320-x2", 320, 2f))

    private fun shots(name: String, height: Int = 891, looks: List<Palette> = this.looks, content: @Composable () -> Unit) {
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

    private fun sheet(name: String, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
        val idle = Demo.state.copy(active = null)
        shots(name) { Box(Modifier.fillMaxSize()) { BodyWeightScreen(idle, Demo.today, {}, {}, {}); Sheet(true, {}) { content() } } }
    }

    @Test fun sheets() {
        val idle = Demo.state.copy(active = null)
        val live = Demo.state
        val last = idle.weighIns().last()
        sheet("end-workout") { SheetContent(SheetState.EndConfirm(3), live, {}, {}, {}) }
        sheet("edit-weigh-in") { SheetContent(SheetState.BodyWeight(last.id, weighInScale(last, last.at.toLocalDate()), last.at, Demo.today), idle, {}, {}, {}) }
        sheet("delete-workout") { SheetContent(SheetState.Delete(Deletion.Workout("x")), idle, {}, {}, {}) }
        sheet("count-toward-program") { OpenSessionCountSheet({}, {}) }
    }

    @Test fun social() {
        TimeZone.setDefault(TimeZone.getTimeZone(SocialDemo.zone))
        shots("social-requests", height = 5000) { SocialScreen(SocialDemo.account, SocialDemo.ui, SocialDemo.today, {}, {}, {}, {}, {}, {}, {}) }
    }

    @Test fun suggestion() {
        val idle = Demo.state.copy(active = null)
        shots("next-workout") { HomeScreen(idle, {}, {}) }
        shots("upcoming", height = 2000) { UpcomingScreen(idle, Demo.today, {}) }
        shots("in-workout", height = 3000) { WorkoutScreen(Demo.state, Demo.now, null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}) }
    }

    @Test fun exercisePage() {
        val idle = Demo.state.copy(active = null)
        shots("exercise-detail", looks = looks + listOf(Palettes.light, Palettes.light.glassed)) { ExerciseScreen(idle, "bench", {}, {}) }
        val made = idle.apply(dev.gzclp.tracker.log.Entry(idle.lastSeq + 1, Demo.now, dev.gzclp.tracker.log.ExerciseDefine("custom_sled_drag", "Sled drag", false)))
        shots("exercise-percentile") { ExerciseScreen(Demo.state.copy(active = null), "bench", {}, {}, birthYear = 1992, today = Demo.today, initialView = 2) }
        shots("exercise-made") { ExerciseScreen(made, "custom_sled_drag", {}, {}) }
    }
}
