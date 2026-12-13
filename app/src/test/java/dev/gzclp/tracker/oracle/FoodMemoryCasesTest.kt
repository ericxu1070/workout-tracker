package dev.gzclp.tracker.oracle

import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** `oracle/cases/food_memory.json` is what [FoodMemoryCases] writes now. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class FoodMemoryCasesTest {
    @Test
    fun casesMatchTheCheckedInFile() {
        val stale = FoodMemoryCases.files.mapNotNull { (name, cases) ->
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
