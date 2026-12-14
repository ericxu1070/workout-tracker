package dev.gzclp.tracker

import android.view.Window
import android.view.WindowManager.LayoutParams
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** The gym pass held up to a scanner (`flutter/lib/platform/screen.dart`): `bright` true sets full brightness and keeps the screen on, false gives both back. */
object Screen {
    const val CHANNEL = "dev.gzclp.tracker/screen"

    fun handle(window: Window, call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "bright") return result.notImplemented()
        bright(window, call.arguments == true)
        result.success(null)
    }

    fun bright(window: Window, on: Boolean) {
        window.attributes = window.attributes.apply {
            screenBrightness = if (on) LayoutParams.BRIGHTNESS_OVERRIDE_FULL else LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
        if (on) window.addFlags(LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}
