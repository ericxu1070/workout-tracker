package dev.gzclp.tracker.form

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.ui.FormView
import dev.gzclp.tracker.ui.GzTheme
import dev.gzclp.tracker.ui.Orbit
import dev.gzclp.tracker.ui.Palette
import dev.gzclp.tracker.ui.Palettes
import dev.gzclp.tracker.ui.Projector
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Tiles of the concept figures, drawn by the app's own [FormView], to join into the sheets that show them side by side:
 * CONCEPTS=$PWD/build/review/tiles ./gradlew recordRoborazziDebug --tests '*ConceptShots'
 * CONCEPTS_ONLY keeps to some figures (a concept's name, "mesh" for the app's own figure or "pieces" for the one before it)
 * and CONCEPTS_SETS to some sets of tiles (lineup, builds, sheet, gif, joints, steady).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w300dp-h240dp-420dpi")
class ConceptShots {
    private val out = System.getenv("CONCEPTS")?.let(::File)
    private val only = System.getenv("CONCEPTS_ONLY")?.ifEmpty { null }?.split(",")
    private val sets = System.getenv("CONCEPTS_SETS")?.ifEmpty { null }?.split(",")
    private val worn = Concepts.all + Concepts.builds
    private val figures get() = (listOf("mesh") + Concepts.all.map { it.name }).filter { only == null || it in only } + (only.orEmpty().filter { it == "pieces" })

    /** Draws and solves the figure as [name] while [block] runs, then as the app does again. */
    private fun wear(name: String, block: () -> Unit) {
        try {
            Body.worn = worn.firstOrNull { it.name == name }
            Figure.on = name == "mesh"
            block()
        } finally {
            Body.worn = null; Figure.on = true
        }
    }

    private val stand = HashMap<String?, Motion>()

    /** The motion of [id], or standing for none, solved for the figure worn now. */
    private fun motion(id: String?) = if (id != null) Motions.of(id) else stand.getOrPut(Body.worn?.name ?: Figure.on.toString()) { Motion(Tempo(1.0, 0.0, 1.0, 0.0)) { pelvis(V(0.0, STAND, 0.0)); feet() } }

    private fun focus(id: String?) = StretchMoves.ALL.firstOrNull { it.id == id }?.focus

    /** One tile as the app shows it: [id] at [d] from [yaw] and [pitch], in a view of [size]. */
    private fun tile(file: File, p: Palette, id: String?, d: Double, yaw: Float, pitch: Float, size: String = "w300dp-h240dp-420dpi") {
        RuntimeEnvironment.setQualifiers(size)
        val m = motion(id)
        captureRoboImage(file.path) {
            GzTheme(p) {
                Box(Modifier.fillMaxSize().background(p.bg)) {
                    FormView(m, Modifier.fillMaxSize().background(p.fill), focus = focus(id), still = d.toFloat(), orbit = Orbit().apply { this.yaw = yaw; this.pitch = pitch })
                }
            }
        }
    }

    /**
     * A close-up: the 240 dp view drawn [zoom] times larger than the tile and moved so the point [at] gives sits in its
     * middle, as FigureSheets does, so it is the same drawing, only nearer.
     */
    private fun close(file: File, p: Palette, id: String?, d: Double, yaw: Float, pitch: Float, zoom: Double, w: Int = SIDE, h: Int = SIDE, at: Poser.() -> V) {
        RuntimeEnvironment.setQualifiers("w${w}dp-h${h}dp-mdpi")
        val m = motion(id)
        val to = Poser().also { m.pose(it, d) }.let(at)
        val side = (SIDE * zoom).roundToInt()
        val pr = Projector()
        val dist = m.radius * 3.5f
        pr.set(yaw, pitch, m.center, dist, side * 0.46f * sqrt(dist * dist - m.radius * m.radius) / m.radius, side / 2f, side / 2f)
        pr.project(to.x.toFloat(), to.y.toFloat(), to.z.toFloat())
        val dx = (w / 2 - pr.sx).roundToInt(); val dy = (h / 2 - pr.sy).roundToInt()
        captureRoboImage(file.path) {
            GzTheme(p) {
                Box(Modifier.fillMaxSize().background(p.fill).clipToBounds()) {
                    CompositionLocalProvider(LocalDensity provides Density(side / 240f)) {
                        FormView(
                            m,
                            Modifier.layout { measurable, _ ->
                                val placed = measurable.measure(Constraints.fixed(side, side))
                                layout(w, h) { placed.place(dx, dy) }
                            },
                            focus = focus(id), still = d.toFloat(), orbit = Orbit().apply { this.yaw = yaw; this.pitch = pitch },
                        )
                    }
                }
            }
        }
    }

    private fun set(name: String, of: List<String> = figures, shots: (dir: File, figure: String) -> Unit) {
        assumeTrue("set CONCEPTS to a folder to render the concept tiles", out != null)
        if (sets != null && name !in sets) return
        for (f in of) wear(f) { shots(File(out, "$name/$f").also { it.mkdirs() }, f) }
    }

    private val themes = listOf(Palettes.light, Palettes.jade)

    /** Standing, from the front and from three-quarter, every figure at one scale: a metre is as long in each tile, and the floor as low. */
    private fun standing(dir: File) {
        val zoom = motion(null).radius * LINEUP / SIDE.toDouble()
        for (p in themes) {
            close(File(dir, "${p.id}-front.png"), p, null, 0.0, 0f, 4f, zoom, 210, 480) { V(0.0, 0.95, 0.0) }
            close(File(dir, "${p.id}-quarter.png"), p, null, 0.0, 35f, 15f, zoom, 210, 480) { V(0.0, 0.95, 0.0) }
        }
    }

    @Test fun lineup() = set("lineup") { dir, _ -> standing(dir) }

    /** The Gender and Build settings as two of the concepts could take them. */
    @Test fun builds() = set("builds", Concepts.builds.map { it.name }) { dir, _ -> standing(dir) }

    /** What a figure has to carry in the app: a spine and hip angle to read, a deep bend, a grip on a bar, an arm working, a floor stretch with its highlight, and the stretch list's 44 dp thumbnail. */
    @Test fun sheet() = set("sheet") { dir, _ ->
        for (p in themes) {
            tile(File(dir, "${p.id}-1-deadlift.png"), p, "deadlift", 0.0, 60f, 8f, CARD)
            tile(File(dir, "${p.id}-2-squat.png"), p, "squat", 1.0, 35f, 12f, CARD)
            tile(File(dir, "${p.id}-3-bench.png"), p, "bench", 0.5, 55f, 20f, CARD)
            tile(File(dir, "${p.id}-4-curl.png"), p, "hammer_curl", 0.6, 20f, 8f, CARD)
            tile(File(dir, "${p.id}-5-pigeon.png"), p, "hips_pigeon", 1.0, 35f, 18f, CARD)
            tile(File(dir, "${p.id}-6-thumb.png"), p, "hips_pigeon", 1.0, 35f, 15f, "w44dp-h44dp-xxxhdpi")
        }
    }

    /** A squat rep at its own tempo from three-quarter, a frame every [FRAME] seconds, to join into a GIF. */
    @Test fun gif() = set("gif") { dir, _ ->
        val m = Motions.of("squat")
        val n = (m.tempo.period / FRAME).roundToInt()
        for (i in 0 until n) tile(File(dir, "%03d.png".format(i)), Palettes.light, "squat", m.tempo.at(i * FRAME), 35f, 12f, "w160dp-h160dp-hdpi")
    }

    /** The joints, close and through a turn and a bend a few degrees at a time: where crossing pieces would show slivers or flicker. */
    @Test fun joints() = set("joints") { dir, _ ->
        val p = Palettes.light
        val elbow: Poser.() -> V = { this[Bone.FOREARM_L].o }
        val knee: Poser.() -> V = { this[Bone.SHIN_L].o }
        val hips: Poser.() -> V = { this[Bone.PELVIS].o }
        val chest: Poser.() -> V = { this[Bone.CHEST].at(0.0, 0.2, 0.0) }
        close(File(dir, "stand-front.png"), p, null, 0.0, 0f, 4f, 1.0) { V(0.0, 0.9, 0.0) }
        close(File(dir, "stand-quarter.png"), p, null, 0.0, 35f, 15f, 1.0) { V(0.0, 0.9, 0.0) }
        close(File(dir, "stand-side.png"), p, null, 0.0, 90f, 4f, 1.0) { V(0.0, 0.9, 0.0) }
        close(File(dir, "stand-back.png"), p, null, 0.0, 180f, 4f, 1.0) { V(0.0, 0.9, 0.0) }
        close(File(dir, "chest.png"), p, null, 0.0, 25f, 8f, 2.2, at = chest)
        close(File(dir, "squat.png"), p, "squat", 1.0, 35f, 12f, 1.0) { V(0.0, 0.75, 0.0) }
        close(File(dir, "squat-knee.png"), p, "squat", 1.0, 60f, 8f, 3.0, at = knee)
        close(File(dir, "squat-hips.png"), p, "squat", 1.0, 150f, 12f, 2.5, at = hips)
        close(File(dir, "deadlift.png"), p, "deadlift", 0.0, 60f, 8f, 1.0) { V(0.0, 0.6, 0.0) }
        close(File(dir, "curl.png"), p, "hammer_curl", 0.6, 20f, 8f, 1.0) { V(0.0, 0.9, 0.0) }
        for (i in 0 until 8) close(File(dir, "turn-elbow-%02d.png".format(i)), p, "hammer_curl", 0.6, 10f + i * 4, 8f, 4.0, at = elbow)
        for (i in 0 until 8) close(File(dir, "bend-elbow-%02d.png".format(i)), p, "hammer_curl", i / 7.0, 60f, 8f, 4.0, at = elbow)
        for (i in 0 until 8) close(File(dir, "bend-knee-%02d.png".format(i)), p, "squat", i / 7.0, 70f, 8f, 3.0, at = knee)
        for (i in 0 until 8) close(File(dir, "turn-hips-%02d.png".format(i)), p, "squat", 0.6, i * 45f, 10f, 2.2, at = hips)
    }

    /**
     * Flicker shows between frames a degree or a hundredth of a rep apart: an elbow through 12 degrees of turn and a knee
     * through 12 hundredths of a squat, close, and the arms overhead, where a large head is in their way.
     */
    @Test fun steady() = set("steady") { dir, _ ->
        val p = Palettes.light
        for (i in 0 until 12) close(File(dir, "yaw-%02d.png".format(i)), p, "hammer_curl", 0.6, 20f + i, 8f, 4.0) { this[Bone.FOREARM_L].o }
        for (i in 0 until 12) close(File(dir, "rep-%02d.png".format(i)), p, "squat", 0.5 + i * 0.01, 60f, 8f, 3.0) { this[Bone.SHIN_L].o }
        tile(File(dir, "overhead.png"), p, "ohp", 1.0, 20f, 8f, CARD)
    }

    private companion object {
        /** A close-up tile's side in pixels. */
        const val SIDE = 480

        /** The side in pixels of the view a line-up tile is cut from, for a figure whose camera sphere is a metre in radius. */
        const val LINEUP = 500

        /** A sheet's tile: the 240 dp an exercise's card gives the figure. */
        const val CARD = "w240dp-h240dp-xhdpi"

        /** Seconds between a GIF's frames. */
        const val FRAME = 0.1
    }
}
