package dev.gzclp.tracker.oracle

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/** The checked-in `oracle/cases` files are what [EngineCasesA] writes now, byte for byte; `-PgzclpUpdateGolden=1` rewrites them. */
class EngineCasesATest {
    @Test
    fun casesMatchTheCheckedInFiles() {
        val stale = EngineCasesA.files.mapNotNull { (name, cases) ->
            val file = File("../oracle/cases/$name.json")
            val now = EngineCasesB.text(cases())
            if (System.getProperty("gzclp.updateGolden") != null) {
                file.writeText(now)
                return@mapNotNull null
            }
            name.takeUnless { file.exists() && file.readText() == now }
        }
        assertEquals("stale oracle/cases files; rerun with -PgzclpUpdateGolden=1", emptyList<String>(), stale)
    }
}
