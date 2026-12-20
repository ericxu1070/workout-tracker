package dev.gzclp.tracker

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

object Share {
    const val CHANNEL = "dev.gzclp.tracker/share"

    fun intent(text: String): Intent =
        Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null)

    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result) {
        val text = call.arguments as? String
        if (call.method != "text" || text == null) return result.notImplemented()
        activity.startActivity(intent(text))
        result.success(null)
    }
}
