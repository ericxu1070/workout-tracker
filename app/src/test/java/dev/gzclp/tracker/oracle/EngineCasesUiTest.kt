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
import kotlin.math.max

/**
 * The checked-in `oracle/cases` files are what [EngineCasesUi] writes now; `-PgzclpUpdateGolden=1` rewrites them.
 * Doubles match to 1e-12 relative, because `Math.log` and `Math.exp` may differ in the last bit between JVMs.
 */
class EngineCasesUiTest {
    @Test
    fun casesMatchTheCheckedInFiles() {
        val stale = EngineCasesUi.files.mapNotNull { (name, cases) ->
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
        a is JsonPrimitive && b is JsonPrimitive && !a.isString && !b.isString && a.content.contains('.') && b.content.contains('.') -> {
            val x = a.content.toDouble()
            val y = b.content.toDouble()
            abs(x - y) <= 1e-12 * max(abs(x), abs(y))
        }
        else -> a == b
    }
}
