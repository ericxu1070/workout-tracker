package dev.gzclp.tracker.oracle

import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** The checked-in `oracle/cases` files are what [EngineCasesC] writes now, byte for byte; `-PgzclpUpdateGolden=1` rewrites them. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class EngineCasesCTest {
    @Test
    fun casesMatchTheCheckedInFiles() {
        val stale = EngineCasesC(ApplicationProvider.getApplicationContext()).files.mapNotNull { (name, cases) ->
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
