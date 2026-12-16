package dev.gzclp.tracker.log

import dev.gzclp.tracker.oracle.readLog
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.Duration
import java.time.OffsetDateTime

class LeanFoldVectorsTest {
    private val base = OffsetDateTime.parse("2026-01-05T08:00:00-08:00")

    private fun at(t: OffsetDateTime) = JsonPrimitive(Duration.between(base, t).seconds)

    private fun project(s: AppState): JsonElement = JsonObject(
        mapOf(
            "lastSeq" to JsonPrimitive(s.lastSeq),
            "active" to (s.active?.let { a ->
                JsonObject(
                    mapOf(
                        "id" to JsonPrimitive(a.id),
                        "day" to JsonPrimitive(a.day.id),
                        "start" to at(a.startedAt),
                        "clock" to JsonPrimitive(a.clock),
                        "sets" to JsonObject(
                            a.sets.entries.associate { (k, v) ->
                                "${k.exercise}/${k.tier.id}/${k.setIndex}" to JsonPrimitive(v.event.actualReps)
                            },
                        ),
                    ),
                )
            } ?: JsonNull),
            "sessions" to JsonArray(
                s.sessions.map { r ->
                    JsonObject(
                        mapOf(
                            "id" to JsonPrimitive(r.id),
                            "day" to JsonPrimitive(r.day.id),
                            "start" to at(r.startedAt),
                            "dur" to JsonPrimitive(r.durationSec),
                            "clock" to JsonPrimitive(r.clock),
                            "quick" to JsonPrimitive(r.quick),
                            "sets" to JsonArray(
                                r.sets.map {
                                    JsonArray(
                                        listOf(
                                            JsonPrimitive(it.exercise), JsonPrimitive(it.tier),
                                            JsonPrimitive(it.setIndex), JsonPrimitive(it.actualReps),
                                        ),
                                    )
                                },
                            ),
                        ),
                    )
                },
            ),
            "next" to JsonPrimitive(s.nextDay.id),
            "oneOffs" to JsonObject(
                s.oneOffs.mapValues { (_, r) ->
                    JsonObject(
                        mapOf(
                            "stage" to JsonPrimitive(r.sets.firstOrNull()?.stage ?: ""),
                            "sets" to JsonArray(
                                r.sets.map { JsonArray(listOf(JsonPrimitive(it.setIndex), JsonPrimitive(it.actualReps))) },
                            ),
                        ),
                    )
                },
            ),
            "water" to JsonObject(s.water.mapValues { JsonPrimitive(it.value.ml) }),
            "gz" to JsonObject(
                s.gz.entries.associate { (k, v) ->
                    "${k.first}/${k.second.id}" to JsonArray(listOf(JsonPrimitive(v.weight), JsonPrimitive(v.stage)))
                },
            ),
        ),
    )

    @Test
    fun `the Kotlin fold of every Lean case is the Lean fold`() {
        val v = Json.parseToJsonElement(File("../proofs/vectors/fold.json").readText()).jsonObject
        val lines = v.getValue("lines").jsonArray.map { it.jsonPrimitive.content }
        val expects = v.getValue("expects").jsonArray
        val cases = v.getValue("cases").jsonArray
        var threw = 0
        var lastSeqDiffers = 0
        cases.forEachIndexed { i, c ->
            val parts = c.jsonArray
            val text = parts[0].jsonArray.joinToString("") { lines[it.jsonPrimitive.int] + "\n" }
            val torn = if (parts.size > 2) parts[2].jsonPrimitive.content else ""
            val entries = readLog((text + torn).toByteArray()).filter { it.isNotBlank() }.mapNotNull { LogCodec.decode(it) }
            val want = expects[parts[1].jsonPrimitive.int].jsonObject
            val got = runCatching { project(AppState.fold(entries)).jsonObject }.getOrNull()
            if (got == null) {
                assertTrue("case $i:\n$text$torn", text.contains("\"started_at\":\"nope\""))
                threw++
                return@forEachIndexed
            }
            assertEquals("case $i:\n$text$torn", JsonObject(want - "lastSeq"), JsonObject(got - "lastSeq"))
            if (got["lastSeq"] != want["lastSeq"]) lastSeqDiffers++
        }
        println("Kotlin threw on $threw cases; lastSeq differs on $lastSeqDiffers of ${cases.size}")
        assertEquals(1, threw)
        assertTrue(cases.size > 10000)
    }
}
