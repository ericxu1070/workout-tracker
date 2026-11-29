package dev.gzclp.tracker

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.ui.FigureWell
import dev.gzclp.tracker.ui.GzTheme
import dev.gzclp.tracker.ui.Palettes
import dev.gzclp.tracker.ui.THUMB
import dev.gzclp.tracker.ui.figureTime

/**
 * The extra count of library thumbnails playing at once, to time what each one costs a frame: run it at 0, 1, 8 and 16 and
 * compare `adb shell dumpsys gfxinfo dev.gzclp.tracker.debug` after a few seconds of each. The extra fps caps their clock.
 * adb shell am start -n dev.gzclp.tracker.debug/dev.gzclp.tracker.LibraryBench --ei count 8 --ei fps 30
 */
class LibraryBench : ComponentActivity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val count = intent.getIntExtra("count", 8)
        val fps = intent.getIntExtra("fps", 0).takeIf { it > 0 }
        val ids = Catalog.all.mapNotNull { Motions.resolve(it.id) }.take(count).onEach { Motions.of(it) }
        val p = Palettes.light
        setContent {
            GzTheme(p) {
                val t = figureTime(true, fps)
                FlowRow(Modifier.fillMaxSize().background(p.bg), Arrangement.SpaceEvenly, Arrangement.SpaceEvenly) {
                    for (id in ids) FigureWell(id, t, Modifier.size(THUMB))
                }
            }
        }
    }
}
