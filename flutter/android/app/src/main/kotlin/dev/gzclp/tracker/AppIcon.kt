package dev.gzclp.tracker

import android.app.Activity
import android.app.ActivityManager
import android.app.ActivityManager.TaskDescription
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
import android.content.pm.PackageManager.ComponentEnabledSetting
import android.content.pm.PackageManager.DONT_KILL_APP
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.Bundle
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** The launcher icon for each theme color (`flutter/lib/platform/app_icon.dart`): one `activity-alias` each, and only one of them enabled. */
object AppIcon {
    const val CHANNEL = "dev.gzclp.tracker/app_icon"

    /** Phones remember these names, so they can never change. `.MainActivity` was the launcher entry before there was a choice. */
    val ENTRIES = mapOf("iris" to "MainActivity", "graphite" to "IconBlue", "pine" to "IconTeal")

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "set" || call.arguments !in ENTRIES) return result.notImplemented()
        try {
            set(context, call.arguments as String)
            result.success(null)
        } catch (e: Exception) {
            result.error(e.javaClass.simpleName, e.message, null)
        }
    }

    /** The entry that is enabled now. */
    fun shown(context: Context) =
        ENTRIES.values.firstOrNull { context.packageManager.getComponentEnabledSetting(component(context, it)) == COMPONENT_ENABLED_STATE_ENABLED }

    /** [now] with the icon of [entry], which Recents does not find by itself: it shows the one of [AppActivity]. */
    @Suppress("DEPRECATION")
    fun recents(context: Context, entry: String?, now: TaskDescription): TaskDescription {
        val (icon, page) = when (entry) {
            "IconBlue" -> R.mipmap.ic_launcher_blue to R.color.launcher_bg_blue
            "IconTeal" -> R.mipmap.ic_launcher_teal to R.color.launcher_bg_teal
            else -> return now
        }
        val size = context.getSystemService(ActivityManager::class.java).launcherLargeIconSize
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        // Recents sets a bitmap into an icon shape of its own, so this fills the square and draws the epsilon larger.
        context.getDrawable(icon)!!.apply { setBounds(-size / 4, -size / 4, size + size / 4, size + size / 4) }.draw(Canvas(bitmap))
        return TaskDescription(now.label, bitmap, context.getColor(page))
    }

    /** The app's cards in Recents, open or not, the one used last first. */
    fun tasks(context: Context): List<ActivityManager.AppTask> = context.getSystemService(ActivityManager::class.java).appTasks
        .filter { it.taskInfo.baseIntent.component == ComponentName(context, AppActivity::class.java) }

    private fun component(context: Context, name: String) = ComponentName(context.packageName, "dev.gzclp.tracker.$name")

    /** Enables the new entry before it disables the others, so the app always has one. From Android 13 on it is one change, which launchers see as one. */
    fun set(context: Context, tint: String) {
        val states = ENTRIES.toList().sortedByDescending { it.first == tint }
            .map { (id, name) -> component(context, name) to if (id == tint) COMPONENT_ENABLED_STATE_ENABLED else COMPONENT_ENABLED_STATE_DISABLED }
        val packages = context.packageManager
        if (Build.VERSION.SDK_INT >= 33) {
            packages.setComponentEnabledSettings(states.map { (entry, state) -> ComponentEnabledSetting(entry, state, DONT_KILL_APP) })
        } else {
            for ((entry, state) in states) packages.setComponentEnabledSetting(entry, state, DONT_KILL_APP)
        }
    }
}

/** What a tap on the icon starts. Android closes the task an entry started when that entry is disabled, so the app runs in a task of its own. */
class IconActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Once Android stopped the app, its card can still hold a photo picker, with nobody left to hand the photo to.
        val open = if (Alarms.dart == null) null else AppIcon.tasks(this).firstOrNull()
        // Starting [AppActivity] again closes what is open over it, such as a photo picker.
        if (open != null) open.moveToFront()
        // Android put its own flags on [intent], one of which would keep the app out of Recents.
        else startActivity(Intent(intent).setClass(this, AppActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
        finish()
    }
}
