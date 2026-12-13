package dev.gzclp.tracker.oracle

import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** `oracle/cases/prefs.json` is what [PrefsCases] writes now, and it reads every [dev.gzclp.tracker.Prefs] getter. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PrefsCasesTest {
    private val cases = PrefsCases(ApplicationProvider.getApplicationContext())

    @Test
    fun everyGetterIsDumped() {
        assertEquals(emptySet<String>(), cases.unread())
    }

    @Test
    fun casesMatchTheCheckedInFile() {
        val stale = cases.files.mapNotNull { (name, all) ->
            val file = File("../oracle/cases/$name.json")
            val now = EngineCasesB.text(all())
            if (System.getProperty("gzclp.updateGolden") != null) {
                file.writeText(now)
                return@mapNotNull null
            }
            name.takeUnless { file.exists() && file.readText() == now }
        }
        assertEquals("stale oracle/cases files; rerun with -PgzclpUpdateGolden=1", emptyList<String>(), stale)
    }
}
