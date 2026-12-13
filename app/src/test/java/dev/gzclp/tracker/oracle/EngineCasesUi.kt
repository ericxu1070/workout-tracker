package dev.gzclp.tracker.oracle

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import dev.gzclp.tracker.ui.Palettes
import dev.gzclp.tracker.ui.thumbRing
import dev.gzclp.tracker.ui.thumbRinged
import kotlinx.serialization.json.JsonElement

/** Every token of the fourteen palettes a user can pick, as ARGB hex, one case per palette in `oracle/cases/palettes.json`. */
object EngineCasesUi {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf("palettes" to ::palettes)

    private fun hex(c: Color) = "%08X".format(c.toArgb())

    private fun palettes(): List<JsonElement> = Palettes.all.map { p ->
        EngineCasesB.j(
            mapOf(
                "in" to mapOf("id" to p.id),
                "out" to mapOf(
                    "name" to p.name, "dark" to p.dark,
                    "bg" to hex(p.bg), "elevated" to hex(p.elevated), "fg" to hex(p.fg), "fg2" to hex(p.fg2), "fg3" to hex(p.fg3),
                    "accent" to hex(p.accent), "onAccent" to hex(p.onAccent), "red" to hex(p.red), "onRed" to hex(p.onRed),
                    "separator" to hex(p.separator), "fill" to hex(p.fill), "fillPressed" to hex(p.fillPressed), "scrim" to hex(p.scrim),
                    "pill" to hex(p.pill), "stepPill" to hex(p.stepPill), "bar" to hex(p.bar), "muscle" to hex(p.muscle),
                    "thumbRing" to hex(p.thumbRing()), "thumbRinged" to thumbRinged(p),
                    "kinds" to listOf(p.kinds.lift, p.kinds.cardio, p.kinds.stretch, p.kinds.on).map(::hex),
                    "surfaces" to p.surfaces.map(::hex),
                ),
            ),
        )
    }
}
