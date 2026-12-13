package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.LogCodec
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.OffsetDateTime

/**
 * The corpus holds what oracle/README.md says it holds, on two logs per hazard: every hazard, every event type, every optional
 * field both present and absent, lines that decode and lines that do not, no date on or after [Corpus.TODAY], a fold that throws only where the hazard is `fold_throws`,
 * and the same bytes from the same seed. Log 500 runs past 20,000 lines.
 */
class CorpusCoverageTest {
    private companion object {
        val count = Corpus.HAZARDS.size * 2
        val logs: List<GeneratedLog> by lazy { (0 until count).toList().parallelStream().map { Corpus.log(7, it) }.toList() }
        val lines by lazy { logs.flatMap { readLog(it.bytes) }.filter { it.isNotBlank() } }
        val objects by lazy { lines.filter { LogCodec.decode(it) != null }.map { Json.parseToJsonElement(it).jsonObject } }
    }

    @Test fun theSameSeedGivesTheSameBytes() {
        listOf(0, 1, count - 1).forEach { assertArrayEquals(logs[it].bytes, Corpus.log(7, it).bytes) }
    }

    @Test fun everyHazardIsThere() {
        assertEquals(emptyList<String>(), Corpus.HAZARDS - logs.flatMap { it.hazards }.toSet())
    }

    @Test fun everyTypeAndOptionalFieldIsPresentAndAbsent() {
        val d = Event.serializer().descriptor.getElementDescriptor(1)
        val missing = (0 until d.elementsCount).flatMap { i ->
            val sub = d.getElementDescriptor(i)
            val of = objects.filter { it["type"]?.toString() == "\"${sub.serialName}\"" }
            val optional = (0 until sub.elementsCount).filter(sub::isElementOptional).map { sub.getElementName(it).replace(Regex("[A-Z]")) { m -> "_" + m.value.lowercase() } }
            listOfNotNull(sub.serialName.takeIf { of.isEmpty() }) +
                optional.filter { k -> of.none { k in it } }.map { "${sub.serialName}.$it present" } +
                optional.filter { k -> of.all { k in it } }.map { "${sub.serialName}.$it absent" }
        }
        assertEquals(emptyList<String>(), missing)
    }

    @Test fun linesDecodeAndFailToDecode() {
        assertEquals(true, objects.isNotEmpty() && objects.size < lines.size)
    }

    @Test fun nothingIsDatedOnOrAfterToday() {
        val late = lines.mapNotNull { LogCodec.decode(it) }.flatMap { e ->
            val o = Json.parseToJsonElement(LogCodec.encode(e)).jsonObject
            listOfNotNull(e.ts) + listOf("at", "started_at").mapNotNull { k -> o[k]?.toString()?.trim('"')?.let { runCatching { OffsetDateTime.parse(it, LogCodec.TS) }.getOrNull() } }
        }.filter { !it.toLocalDate().isBefore(Corpus.TODAY) }
        assertEquals(emptyList<OffsetDateTime>(), late)
    }

    @Test fun log500RunsPastTwentyThousandLines() {
        assertEquals(true, readLog(Corpus.log(7, 500).bytes).size > 20_000)
    }

    @Test fun onlyTheFoldThrowsLogsThrow() {
        val threw = logs.indices.toList().parallelStream().filter { digest(readLog(logs[it].bytes), Corpus.TODAY).endsWith("\nthrew\n") }.toList()
        assertEquals(logs.indices.filter { "fold_throws" in logs[it].hazards }, threw)
    }
}
