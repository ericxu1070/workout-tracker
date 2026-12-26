package dev.gzclp.tracker

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
import android.content.pm.PackageManager.DONT_KILL_APP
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

    /** Enables the new entry before it disables the others, so the app always has one. */
    fun set(context: Context, tint: String) {
        for ((id, name) in ENTRIES.toList().sortedByDescending { it.first == tint }) {
            context.packageManager.setComponentEnabledSetting(
                ComponentName(context.packageName, "dev.gzclp.tracker.$name"),
                if (id == tint) COMPONENT_ENABLED_STATE_ENABLED else COMPONENT_ENABLED_STATE_DISABLED,
                DONT_KILL_APP,
            )
        }
    }
}

/** What a tap on the icon starts. Android closes the task an entry started when that entry is disabled, so the app runs in a task of its own. */
class IconActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(Intent(intent).setClass(this, AppActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }
}
