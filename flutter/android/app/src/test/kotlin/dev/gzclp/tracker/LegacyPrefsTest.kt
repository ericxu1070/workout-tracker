package dev.gzclp.tracker

import android.content.Context
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class LegacyPrefsTest {
    private val context: Context = RuntimeEnvironment.getApplication()

    private fun file(name: String) = File(context.dataDir, "shared_prefs/$name.xml")

    @Test
    fun readsEachFileWithItsKotlinTypes() {
        context.getSharedPreferences("gzclp", Context.MODE_PRIVATE).edit()
            .putString("mode", "Light").putBoolean("warmups", false).putInt("rest_t1", 240).putLong("last_sync", 1_900_000_000_123L)
            .putFloat("scale", 1.5f).putStringSet("tags", setOf("b", "a")).commit()
        context.getSharedPreferences("account", Context.MODE_PRIVATE).edit()
            .putString("session", "{\"access\":\"a\"}").putLong("backupSeq", 42L).putBoolean("autoBackup", false).commit()
        context.getSharedPreferences("celebrations", Context.MODE_PRIVATE).edit().putString("milestone", "2030-01-14:14").commit()

        assertEquals(
            mapOf(
                "mode" to listOf("String", "Light"), "warmups" to listOf("Boolean", false), "rest_t1" to listOf("Int", 240),
                "last_sync" to listOf("Long", 1_900_000_000_123L), "scale" to listOf("Float", 1.5), "tags" to listOf("StringSet", listOf("a", "b")),
            ),
            LegacyPrefs.read(context, "gzclp"),
        )
        assertEquals(
            mapOf("session" to listOf("String", "{\"access\":\"a\"}"), "backupSeq" to listOf("Long", 42L), "autoBackup" to listOf("Boolean", false)),
            LegacyPrefs.read(context, "account"),
        )
        assertEquals(mapOf("milestone" to listOf("String", "2030-01-14:14")), LegacyPrefs.read(context, "celebrations"))
    }

    @Test
    fun aMissingFileIsNullAndStaysMissing() {
        assertNull(LegacyPrefs.read(context, "account"))
        assertEquals(false, file("account").exists())
    }

    @Test
    fun readingLeavesTheFileAsItWas() {
        context.getSharedPreferences("gzclp", Context.MODE_PRIVATE).edit().putString("theme", "glass").putInt("water_goal_ml", 2500).commit()
        val before = file("gzclp").readBytes()
        val modified = file("gzclp").lastModified()
        LegacyPrefs.read(context, "gzclp")
        assertEquals(before.toList(), file("gzclp").readBytes().toList())
        assertEquals(modified, file("gzclp").lastModified())
    }
}
