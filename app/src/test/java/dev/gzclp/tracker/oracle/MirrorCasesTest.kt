package dev.gzclp.tracker.oracle

import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** `oracle/cases/mirror.json` is what [MirrorCases] writes now, byte for byte; `-PgzclpUpdateGolden=1` rewrites it. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class MirrorCasesTest {
    @get:Rule val tmp = TemporaryFolder()

    @Test
    fun casesMatchTheCheckedInFile() {
        val file = File("../oracle/cases/mirror.json")
        val now = EngineCasesB.text(MirrorCases(ApplicationProvider.getApplicationContext(), tmp.root).cases())
        if (System.getProperty("gzclp.updateGolden") != null) file.writeText(now)
        assertEquals("stale oracle/cases/mirror.json; rerun with -PgzclpUpdateGolden=1", true, file.exists() && file.readText() == now)
    }
}
