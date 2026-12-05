package dev.gzclp.tracker

import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.form.Figure
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.form.Poser
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.ui.FormView
import dev.gzclp.tracker.ui.GzTheme
import dev.gzclp.tracker.ui.Palettes

/**
 * One move playing full screen, as the pieces or (with the extra mesh) the Figure mesh in the body named by the extra
 * shape (male by default), to compare them and time frames:
 * adb shell am start -n dev.gzclp.tracker.debug/dev.gzclp.tracker.FormBench -e id squat --ez mesh true -e shape female
 * With the extra frames, it instead solves every exercise and stretch (or the comma-separated extra ids) and times posing each
 * that many frames through its move, off screen, logging each move's median and worst ms a frame and its first solve, then the heaviest:
 * adb shell am start -n dev.gzclp.tracker.debug/dev.gzclp.tracker.FormBench --ez mesh true --ei frames 400
 */
class FormBench : ComponentActivity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        Figure.on = intent.getBooleanExtra("mesh", false)
        Figure.shape = intent.getStringExtra("shape") ?: "male"
        // First open, split into reading the mesh (none for the pieces) and solving the move: adb logcat -s FormBench
        val frames = intent.getIntExtra("frames", 0)
        if (frames > 0) { Thread { time(frames, intent.getStringExtra("ids")?.split(",")) }.start(); return }
        val start = SystemClock.elapsedRealtimeNanos()
        if (Figure.on) Figure.mesh
        val read = SystemClock.elapsedRealtimeNanos()
        val motion = Motions.of(intent.getStringExtra("id") ?: "squat")
        Log.i("FormBench", "read ${(read - start) / 1_000_000} ms, solve ${(SystemClock.elapsedRealtimeNanos() - read) / 1_000_000} ms")
        val p = Palettes.darkGreen
        setContent { GzTheme(p) { FormView(motion, Modifier.fillMaxSize().background(p.bg)) } }
    }

    /** Solves each move, then poses it [frames] times evenly through its move as FormView does a frame, timing each pose. */
    private fun time(frames: Int, only: List<String>?) {
        val ids = only ?: (Catalog.all.map { it.id } + StretchMoves.ALL.map { it.id })
        val p = Poser()
        val ms = DoubleArray(frames)
        val rows = ArrayList<Triple<String, Double, Double>>()
        var solving = 0L
        for (id in ids) {
            val t0 = SystemClock.elapsedRealtimeNanos()
            val m = Motions.of(id)
            val solve = SystemClock.elapsedRealtimeNanos() - t0
            solving += solve
            // A first pass warms the JIT, as a move played a while does.
            for (k in 0 until frames) m.pose(p, k / (frames - 1.0))
            for (k in 0 until frames) {
                val t = SystemClock.elapsedRealtimeNanos()
                m.pose(p, k / (frames - 1.0))
                ms[k] = (SystemClock.elapsedRealtimeNanos() - t) / 1e6
            }
            ms.sort()
            rows += Triple(id, ms[frames / 2], ms[frames - 1])
            Log.i("FormBench", "pose $id median ${"%.3f".format(ms[frames / 2])} ms, worst ${"%.3f".format(ms[frames - 1])} ms, first solve ${solve / 1_000_000} ms")
        }
        val medians = rows.map { it.second }.sorted()
        val heavy = rows.maxBy { it.second }
        Log.i("FormBench", "pose all ${rows.size}: median of medians ${"%.3f".format(medians[medians.size / 2])} ms, heaviest ${heavy.first} median ${"%.3f".format(heavy.second)} ms worst ${"%.3f".format(heavy.third)} ms, worst frame of any ${"%.3f".format(rows.maxOf { it.third })} ms (${rows.maxBy { it.third }.first}), first solve of all ${solving / 1_000_000} ms")
    }
}
