package dev.gzclp.tracker

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager.MATCH_DISABLED_COMPONENTS
import android.os.Build
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.util.ReflectionHelpers

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AppIconTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(context.packageName)

    @Suppress("DEPRECATION")
    private fun entries(flags: Int = 0) = context.packageManager.queryIntentActivities(launcher, flags)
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
            assertEquals(AppIcon.ENTRIES[tint], AppIcon.shown(context))
        }
    }

    @Test
    fun `it does so before Android 13 too`() {
        val now = Build.VERSION.SDK_INT
        ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", 32)
        try {
            `each color leaves its own entry and no other`()
        } finally {
            ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", now)
        }
    }

    @Test
    fun `the icon opens the app in a task that no entry started, and that Recents shows`() {
        val tapped = Intent(launcher).setClassName(context, "dev.gzclp.tracker.IconBlue")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS)
        val icon = Robolectric.buildActivity(IconActivity::class.java, tapped).create().get()
        val opened = shadowOf(icon).nextStartedActivity
        assertEquals(ComponentName(context, AppActivity::class.java), opened.component)
        assertEquals(Intent.FLAG_ACTIVITY_NEW_TASK, opened.flags)
        assertTrue(icon.isFinishing)
    }
}
