package dev.gzclp.tracker

import android.Manifest
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val permissionReplies = mutableListOf<MethodChannel.Result>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LegacyPrefs.CHANNEL).setMethodCallHandler { call, result ->
            val file = call.arguments as? String
            when {
                call.method != "read" -> result.notImplemented()
                file !in LegacyPrefs.FILES -> result.error("unknown_file", "Not a Kotlin settings file: $file", null)
                else -> result.success(LegacyPrefs.read(applicationContext, file!!))
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, Alarms.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNotifications" -> requestNotifications(result)
                "openNotificationSettings" -> {
                    startActivity(Alarms.settings(this))
                    result.success(null)
                }
                "takeAction" -> {
                    result.success(intent?.action?.takeIf { it in Alarms.ACTIONS })
                    intent?.action = null
                }
                else -> Alarms.handle(applicationContext, call, result)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Alarms.allowed(this) || Build.VERSION.SDK_INT < 33) return result.success(Alarms.allowed(this))
        permissionReplies += result
        if (permissionReplies.size == 1) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATIONS)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATIONS) return
        permissionReplies.forEach { it.success(Alarms.allowed(this)) }
        permissionReplies.clear()
    }

    private companion object {
        const val NOTIFICATIONS = 1
    }
}
