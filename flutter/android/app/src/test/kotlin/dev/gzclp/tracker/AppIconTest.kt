package dev.gzclp.tracker

import android.app.ActivityManager
import android.app.ActivityManager.RecentTaskInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager.MATCH_DISABLED_COMPONENTS
import android.os.Build
import dev.gzclp.tracker.pass.PassActivity
import dev.gzclp.tracker.quicklog.QuickLog
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAppTask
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
        assertEquals(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK, opened.flags)
        assertTrue(icon.isFinishing)
    }

    private fun task(name: Class<*>, id: Int = 7) = ShadowAppTask.newInstance().also {
        shadowOf(it).setTaskInfo(
            RecentTaskInfo().apply {
                baseIntent = Intent(QuickLog.ACTION_FOOD).setClass(context, name)
                taskId = id
            },
        )
    }

    @Test
    fun `the icon brings the open app forward as it is, with a photo picker still over it`() {
        val pass = task(PassActivity::class.java)
        val app = task(AppActivity::class.java)
        shadowOf(context.getSystemService(ActivityManager::class.java)).setAppTasks(listOf(pass, app))
        Alarms.dart = MethodChannel(ReflectionHelpers.createNullProxy(BinaryMessenger::class.java), Alarms.CHANNEL)
        val icon = Robolectric.buildActivity(IconActivity::class.java, Intent(launcher)).create().get()
        assertTrue(shadowOf(app).hasMovedToFront())
        assertFalse(shadowOf(pass).hasMovedToFront())
        assertNull(shadowOf(icon).nextStartedActivity)
        assertTrue(icon.isFinishing)
    }

    @Test
    fun `once Android stopped the app, the icon starts it in place of a photo picker left on its card`() {
        val card = task(AppActivity::class.java)
        shadowOf(context.getSystemService(ActivityManager::class.java)).setAppTasks(listOf(card))
        val icon = Robolectric.buildActivity(IconActivity::class.java, Intent(launcher)).create().get()
        assertFalse(shadowOf(card).hasMovedToFront())
        val opened = shadowOf(icon).nextStartedActivity
        assertEquals(ComponentName(context, AppActivity::class.java), opened.component)
        assertTrue(opened.flags and Intent.FLAG_ACTIVITY_CLEAR_TASK != 0)
        assertTrue(icon.isFinishing)
    }

    @After fun closeTheApp() { Alarms.dart = null }

    @Test
    fun `Android never opens the app a second time`() = assertEquals(
        ActivityInfo.LAUNCH_SINGLE_TASK,
        context.packageManager.getActivityInfo(ComponentName(context, AppActivity::class.java), 0).launchMode,
    )

    @Test
    fun `the app removes its old cards from Recents as it starts, and keeps its own and the gym pass`() {
        val app = Robolectric.buildActivity(AppActivity::class.java)
        val tasks = listOf(task(AppActivity::class.java, app.get().taskId), task(AppActivity::class.java, 8), task(PassActivity::class.java, 9))
        shadowOf(context.getSystemService(ActivityManager::class.java)).setAppTasks(tasks)
        runCatching { app.create() }
        assertEquals(listOf(false, true, false), tasks.map { shadowOf(it).isFinishedAndRemoved })
    }
}
