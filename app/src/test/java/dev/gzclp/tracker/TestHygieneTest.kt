package dev.gzclp.tracker

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/**
 * The mistakes a test can make that let it pass for the wrong reason or hand state to the next class, refused in every test file.
 * Each finding names the file, the line, and what to use instead.
 */
class TestHygieneTest {
    private val sources = listOf("src/test", "src/testDebug").map(::File).flatMap { it.walk().filter { f -> f.extension == "kt" }.toList() }

    private fun found(rule: Regex, except: Set<String> = emptySet()): List<String> = sources.filter { it.name !in except }.flatMap { f ->
        f.readLines().mapIndexedNotNull { i, line -> "${f.path}:${i + 1}".takeIf { rule.containsMatchIn(line) } }
    }

    @Test fun theSweepReadsTheTestSources() {
        assertEquals(true, sources.size > 100 && sources.any { it.name == "TestHygieneTest.kt" })
    }

    @Test fun noTestChangesTheDefaultZoneOrLocaleButThroughInZone() {
        assertEquals(
            "set the zone with inZone or the InZone rule (Zone.kt), which put it back",
            emptyList<String>(),
            found(Regex("""(TimeZone|Locale)\.setDefault\("""), except = setOf("Zone.kt", "TestHygieneTest.kt")),
        )
    }

    /** A poll's short sleep inside a loop with a deadline is fine; a sleep that waits for something to have happened is not. */
    @Test fun noSleepStandsInForAWait() {
        assertEquals(
            "wait for the thing itself (AccountModel.settle, the model's io thread, a latch, Thread.join), not for time",
            emptyList<String>(),
            found(Regex("""Thread\.sleep\((\d[\d_]{2,}|[3-9]\d)\b""")),
        )
    }

    /** A skipped test says why in its report: an assumption carries its reason as the first argument, an ignore its message. */
    @Test fun everySkipSaysWhy() {
        assertEquals(
            "give the reason: assumeTrue(\"why\", condition), @Ignore(\"why\"); assumeNotNull takes no reason, so use assumeTrue",
            emptyList<String>(),
            found(Regex("""assume(True|False)\((?!\s*(\"|$))|assumeNotNull\(|assumeThat\(|@Ignore(?!\(\")"""), except = setOf("TestHygieneTest.kt")),
        )
    }

    /** A loop that stops at its deadline carries on as if the wait had ended; a check inside the loop fails the test instead. */
    @Test fun aDeadlineFailsTheTestInsteadOfEndingTheWait() {
        assertEquals(
            "put the deadline in a check() inside the loop, not in the loop's condition",
            emptyList<String>(),
            found(Regex("""while \(.*(currentTimeMillis|nanoTime)\(""")),
        )
    }
}
