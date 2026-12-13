package dev.gzclp.tracker

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
    }
}
