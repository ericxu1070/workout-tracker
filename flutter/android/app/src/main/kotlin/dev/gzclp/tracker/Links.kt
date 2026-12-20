package dev.gzclp.tracker

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Opens a web link in the phone's browser (`flutter/lib/platform/links.dart`); answers false when no app can. */
object Links {
    const val CHANNEL = "dev.gzclp.tracker/links"

    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result) {
        val url = call.arguments as? String
        if (call.method != "open" || url == null || !url.startsWith("https://")) return result.notImplemented()
        val opened = try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
        result.success(opened)
    }
}
