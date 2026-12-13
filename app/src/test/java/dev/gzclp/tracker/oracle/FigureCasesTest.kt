package dev.gzclp.tracker.oracle

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import kotlin.math.abs

/**
 * The checked-in `oracle/cases/figure_*.json` files are what [FigureCases] writes now; `-PgzclpUpdateGolden=1` rewrites
 * them. Numbers match to 1e-6, the figure's own tolerance (`oracle/README.md`), so a move changed by any visible amount
 * fails here.
 */
class FigureCasesTest {
    @Test
    fun casesMatchTheCheckedInFiles() {
        val stale = FigureCases.files.mapNotNull { (name, cases) ->
            val file = File("../oracle/cases/$name.json")
            val now = cases()
            if (System.getProperty("gzclp.updateGolden") != null) {
                file.parentFile.mkdirs()
                file.writeText(EngineCasesB.text(now))
                return@mapNotNull null
            }
            val was = if (file.exists()) Json.parseToJsonElement(file.readText()) as JsonArray else JsonArray(emptyList())
            name.takeUnless { was.size == now.size && was.zip(now).all { (a, b) -> same(a, b) } }
        }
        assertEquals("stale oracle/cases files; rerun with -PgzclpUpdateGolden=1", emptyList<String>(), stale)
    }

    private fun same(a: JsonElement, b: JsonElement): Boolean = when {
        a is JsonObject && b is JsonObject -> a.keys == b.keys && a.keys.all { same(a.getValue(it), b.getValue(it)) }
        a is JsonArray && b is JsonArray -> a.size == b.size && a.zip(b).all { (x, y) -> same(x, y) }
        a is JsonPrimitive && b is JsonPrimitive && !a.isString && !b.isString && a.content.toDoubleOrNull() != null && b.content.toDoubleOrNull() != null ->
            abs(a.content.toDouble() - b.content.toDouble()) <= 1e-6
        else -> a == b
    }
}
