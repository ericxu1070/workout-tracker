package dev.gzclp.tracker

import android.view.Window
import android.view.WindowManager.LayoutParams
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The screen held for the app (`flutter/lib/platform/screen.dart`): `bright` true sets full brightness and keeps the screen on for the gym pass, and
 * `keepOn` true keeps it on for a timer under way. The screen stays on while either holds it, so neither letting go clears the other.
 */
object Screen {
    const val CHANNEL = "dev.gzclp.tracker/screen"

    private var bright = false
    private var kept = false

    fun handle(window: Window, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "bright" -> bright(window, call.arguments == true)
            "keepOn" -> keepOn(window, call.arguments == true)
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    fun bright(window: Window, on: Boolean) {
        bright = on
        window.attributes = window.attributes.apply {
            screenBrightness = if (on) LayoutParams.BRIGHTNESS_OVERRIDE_FULL else LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
        hold(window)
    }

    fun keepOn(window: Window, on: Boolean) {
        kept = on
        hold(window)
    }

    private fun hold(window: Window) {
        if (bright || kept) window.addFlags(LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}
