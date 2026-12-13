package dev.gzclp.tracker.oracle

import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** `oracle/cases/classifier*.json` are what [ClassifierCases] gives now for the checked-in photos in `oracle/cases/classifier/`, which only an update paints again. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class ClassifierCasesTest {
    @Test
    fun casesMatchTheCheckedInFiles() {
        val update = System.getProperty("gzclp.updateGolden") != null
        val photos = File("../oracle/cases/classifier")
        val stale = ClassifierCases(ApplicationProvider.getApplicationContext(), paint = update).files.mapNotNull { (name, cases) ->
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
