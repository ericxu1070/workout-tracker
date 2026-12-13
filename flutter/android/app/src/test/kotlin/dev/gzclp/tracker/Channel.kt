package dev.gzclp.tracker

import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Sends one alarms-channel call the way `flutter/lib/platform/alarms.dart` does, and returns its reply. */
fun Context.alarms(method: String, vararg args: Pair<String, Any?>): Any? {
    var reply: Any? = null
    Alarms.handle(
        this, MethodCall(method, mapOf(*args)),
        object : MethodChannel.Result {
            override fun success(result: Any?) { reply = result }
            override fun error(code: String, message: String?, details: Any?) = throw AssertionError("$code: $message")
            override fun notImplemented() = throw AssertionError("not implemented: $method")
        },
    )
    return reply
}
