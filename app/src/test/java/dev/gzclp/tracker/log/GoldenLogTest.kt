package dev.gzclp.tracker.log

import dev.gzclp.tracker.oracle.digest
import dev.gzclp.tracker.oracle.readLog
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate

class GoldenLogTest {
    private val today: LocalDate = LocalDate.parse("2030-03-15")
    private val lines = readLog(javaClass.getResource("/fixtures/golden-log.jsonl")!!.readBytes()).filter { it.isNotBlank() }

    @Test
    fun foldsToTheGoldenDigest() {
        val digest = digest(lines, today)
        if (System.getProperty("gzclp.updateGolden") != null) {
            File("src/test/resources/fixtures/golden-log.digest.txt").writeText(digest)
            return
        }
        assertEquals(javaClass.getResource("/fixtures/golden-log.digest.txt")!!.readText(), digest)
    }

    @Test
    fun coversEveryEventType() {
        val all = Event.serializer().descriptor.getElementDescriptor(1).let { d -> (0 until d.elementsCount).map(d::getElementName) }.toSet()
        val seen = lines.mapNotNull { Regex("\"type\":\"([a-z_]+)\"").find(it)?.groupValues?.get(1) }.toSet()
        assertTrue("event types missing from the golden log: ${all - seen}", seen.containsAll(all))
    }
}
