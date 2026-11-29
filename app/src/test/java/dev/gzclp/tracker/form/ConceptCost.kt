package dev.gzclp.tracker.form

import android.graphics.Picture
import android.view.View
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.junit4.createComposeRule
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.ui.ComposeActivity
import dev.gzclp.tracker.ui.FormView
import dev.gzclp.tracker.ui.GzTheme
import dev.gzclp.tracker.ui.Orbit
import dev.gzclp.tracker.ui.Palettes
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * What each concept costs to draw beside the app's mesh figure: its triangles and vertices, and the time a frame takes on
 * this machine's JVM recorded into a Picture, which is the posing, lighting, cutting and sorting the UI thread pays for and
 * none of the rasterising. CONCEPTS_COST=$PWD/build/review/cost.txt ./gradlew testDebugUnitTest --tests '*ConceptCost'
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w300dp-h240dp-420dpi")
class ConceptCost {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    @Test fun frames() {
        val out = System.getenv("CONCEPTS_COST")
        assumeTrue("set CONCEPTS_COST to a file to time the concepts", out != null)
        val names = listOf("mesh") + Concepts.all.map { it.name }
        val moves = listOf("squat", "bench", "hips_pigeon")
        val figure = mutableStateOf("mesh")
        val move = mutableStateOf(moves[0])
        val at = mutableFloatStateOf(0f)
        val yaw = mutableFloatStateOf(0f)
        var view: View? = null
        fun wear(name: String) { Body.worn = Concepts.all.firstOrNull { it.name == name }; Figure.on = name == "mesh" }
        try {
            rule.setContent {
                view = LocalView.current
                wear(figure.value)
                val focus = StretchMoves.ALL.firstOrNull { it.id == move.value }?.focus
                GzTheme(Palettes.light) {
                    key(figure.value, move.value) {
                        FormView(Motions.of(move.value), Modifier.fillMaxSize(), focus = focus, still = at.floatValue, orbit = Orbit().apply { this.yaw = yaw.floatValue; pitch = 12f })
                    }
                }
            }
            val lines = ArrayList<String>()
            // Twice through, and the first time only warms the JIT.
            for (pass in 0..1) for (name in names) {
                val took = ArrayList<Long>()
                for (id in moves) {
                    rule.runOnIdle { wear(name); figure.value = name; move.value = id }
                    for (i in 0 until FRAMES) {
                        at.floatValue = i / (FRAMES - 1f); yaw.floatValue = i * 360f / FRAMES
                        rule.runOnIdle {
                            wear(name)
                            val v = view!!
                            val pic = Picture()
                            val c = pic.beginRecording(v.width, v.height)
                            val t = System.nanoTime()
                            v.draw(c)
                            took += System.nanoTime() - t
                            pic.endRecording()
                        }
                    }
                }
                if (pass == 0) continue
                took.sort()
                val worn = Concepts.all.firstOrNull { it.name == name }
                // A hand has an open shape and a fist, and wears one at a time.
                val pieces = worn?.pieces?.filter { it.fist != true }
                val verts = pieces?.sumOf { it.mesh.verts } ?: (Figure.mesh.verts + (Figure.hair?.verts ?: 0))
                val tris = pieces?.sumOf { it.mesh.tris } ?: (Figure.mesh.tris + (Figure.hair?.tris ?: 0))
                lines += "$name pieces=${pieces?.size ?: 1} verts=$verts tris=$tris median_ms=${"%.2f".format(took[took.size / 2] / 1e6)} p90_ms=${"%.2f".format(took[took.size * 9 / 10] / 1e6)}"
            }
            File(out!!).writeText(lines.joinToString("\n") + "\n")
        } finally {
            Body.worn = null; Figure.on = true
        }
    }

    private companion object {
        /** Frames timed of each move, through its rep and once round it. */
        const val FRAMES = 240
    }
}
