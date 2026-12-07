package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.form.Worked
import dev.gzclp.tracker.stretch.StretchMoves
import org.junit.Assume.assumeNotNull
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * The muscles an exercise works, lit on its figure at the exercise page's size (379 by 237 dp), for the PR: four moves before
 * and after in three themes, three moves through their rep, the squat at the start of its rep in every theme, and the bench
 * press from around its circle
 * (`./gradlew recordRoborazziDebug --tests '*FigureGlowShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w1600dp-h1400dp-xhdpi")
class FigureGlowShots {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Before fun recording() {
        assumeNotNull(System.getProperty("gzclp.shots"))
        assumeTrue(System.getProperty("roborazzi.test.record") == "true")
    }

    private fun save(name: String) {
        val out = System.getProperty("gzclp.shots")
        rule.waitForIdle()
        val v = rule.activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { rule.runOnUiThread { v.draw(android.graphics.Canvas(it)) } }
        File(out).mkdirs()
        File(out, name).outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** [id]'s figure [d] of the way through its rep, playing it, in the exercise page's well, lit when [lit]. */
    @Composable
    private fun Well(p: Palette, id: String, lit: Boolean, yaw: Float? = null, d: Float = 0.5f, w: Int = 379, h: Int = 237) {
        val motion = remember(id) { Motions.of(id) }
        Box(Modifier.size(w.dp, h.dp).clip(RoundedCornerShape(Radius.md)).background(p.fill)) {
            FormView(motion, Modifier.fillMaxSize(), focus = if (lit) StretchMoves.of(id)?.focus ?: Worked.of(id) else null, still = d, orbit = remember { Orbit(yaw ?: motion.yaw ?: DEFAULT_YAW) }, moving = true)
        }
    }

    @Composable
    private fun Sheet(p: Palette, content: @Composable () -> Unit) = GzTheme(p) {
        Column(Modifier.fillMaxSize().background(p.bg).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) { content() }
    }

    private fun beforeAfter(p: Palette, name: String) {
        val moves = listOf("squat", "bench", "pull_up", "deadlift")
        rule.setContent {
            Sheet(p) {
                for (lit in listOf(false, true)) {
                    Txt(if (lit) "After" else "Before", Type.headline, color = p.fg)
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (id in moves) Well(p, id, lit) }
                }
            }
        }
        save("glow-$name.png")
    }

    @Test fun darkBlue() = beforeAfter(Palettes.darkBlue, "dark-blue")
    @Test fun lightGraphite() = beforeAfter(Palettes.light, "light-graphite")
    @Test fun liquidGlass() = beforeAfter(Palettes.glass, "liquid-glass")

    @Test fun everyTheme() {
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                Column(Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color.Gray).padding(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    (Palettes.all + Palettes.glass).chunked(4).forEach { row ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { for (p in row) GzTheme(p) { Column(Modifier.background(p.bg).padding(4.dp)) { Txt("${p.name}, start of the rep", Type.footnote, color = p.fg2); Well(p, "squat", true, d = 0f) } } }
                    }
                }
            }
        }
        save("glow-every-theme.png")
    }

    private fun strip(p: Palette, name: String) {
        rule.setContent {
            Sheet(p) {
                for ((id, turn) in listOf("squat" to 0f, "bench" to 0f, "pull_up" to 180f)) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    val home = Motions.of(id).yaw ?: DEFAULT_YAW
                    for ((d, at) in listOf(0f to "start", 0.5f to "middle", 1f to "far end")) Column {
                        Txt("$id${if (turn != 0f) " from behind" else ""}, $at", Type.footnote, color = p.fg2)
                        Well(p, id, true, home + turn, d)
                    }
                }
            }
        }
        save("glow-rep-$name.png")
    }

    @Test fun repDarkBlue() = strip(Palettes.darkBlue, "dark-blue")
    @Test fun repLightGraphite() = strip(Palettes.light, "light-graphite")
    @Test fun repLiquidGlass() = strip(Palettes.glass, "liquid-glass")

    @Test fun benchAround() {
        val home = Motions.of("bench").yaw ?: DEFAULT_YAW
        rule.setContent {
            Sheet(Palettes.darkBlue) {
                for (p in listOf(Palettes.darkBlue, Palettes.light)) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    for (turn in listOf(0f, 60f, 120f, 240f)) GzTheme(p) { Column(Modifier.background(p.bg)) { Txt("${turn.toInt()} degrees round", Type.footnote, color = p.fg2); Well(p, "bench", true, home + turn) } }
                }
            }
        }
        save("glow-bench-around.png")
    }

    /** Each one-sided move from its idle side and from the one that works, a two-sided squat, and the three adductor stretches from the front. */
    private fun sides(p: Palette, name: String) {
        val moves = listOf("single_arm_dumbbell_curl", "single_leg_deadlift", "one_arm_push_up", "pistol_squat", "side_plank", "squat")
        val stretches = listOf("hips_foam_roll_adductors", "hips_cossack_squat", "hips_rocking_frog")
        rule.setContent {
            Sheet(p) {
                for ((turn, at) in listOf(-60f to "idle side", 60f to "working side")) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (id in moves) Column { Txt("$id, $at", Type.footnote, color = p.fg2); Well(p, id, true, turn, w = 250, h = 250) }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (id in stretches) for (turn in listOf(0f, 180f)) Column { Txt("$id, ${if (turn == 0f) "front" else "back"}", Type.footnote, color = p.fg2); Well(p, id, true, turn, w = 250, h = 250) }
                }
            }
        }
        save("glow-sides-$name.png")
    }

    @Test fun sidesPerformance() = sides(Palettes.darkBlue, "performance")
    @Test fun sidesLiquidGlass() = sides(Palettes.glass, "liquid-glass")
}
