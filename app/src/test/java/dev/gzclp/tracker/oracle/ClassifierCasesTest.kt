package dev.gzclp.tracker.oracle

import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.nio.file.Files

/** `oracle/cases/classifier*.json` and the photos in `oracle/cases/classifier/` are what [ClassifierCases] writes now. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class ClassifierCasesTest {
    @Test
    fun casesMatchTheCheckedInFiles() {
        val update = System.getProperty("gzclp.updateGolden") != null
        val photos = if (update) File("../oracle/cases/classifier") else Files.createTempDirectory("classifier").toFile()
        val stale = ClassifierCases(ApplicationProvider.getApplicationContext()).files.mapNotNull { (name, cases) ->
            val file = File("../oracle/cases/$name.json")
            val now = EngineCasesB.text(cases(photos))
            if (update) {
                file.writeText(now)
                return@mapNotNull null
            }
            name.takeUnless { file.exists() && file.readText() == now }
        }
        assertEquals("stale oracle/cases files; rerun with -PgzclpUpdateGolden=1", emptyList<String>(), stale)
    }
}
