package dev.gzclp.tracker

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.PackageManager.MATCH_DISABLED_COMPONENTS
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class AppIconTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(context.packageName)

    private fun entries(flags: Int = 0) = context.packageManager.queryIntentActivities(launcher, PackageManager.ResolveInfoFlags.of(flags.toLong()))
        .map { it.activityInfo.name.removePrefix("dev.gzclp.tracker.") }

    @Test
    fun `a new install shows Iris, on the entry the first releases had`() = assertEquals(listOf("MainActivity"), entries())

    @Test
    fun `the manifest has the entries the code sets, and no other`() =
        assertEquals(AppIcon.ENTRIES.values.toSet(), entries(MATCH_DISABLED_COMPONENTS).toSet())

    @Test
    fun `each color leaves its own entry and no other`() {
        for (tint in listOf("graphite", "pine", "pine", "iris", "graphite")) {
            AppIcon.set(context, tint)
            assertEquals(listOf(AppIcon.ENTRIES[tint]), entries())
        }
    }
}
