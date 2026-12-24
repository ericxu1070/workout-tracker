package dev.gzclp.tracker

import android.Manifest
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import dev.gzclp.tracker.pass.PassWidgets
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    private val permissionReplies = mutableListOf<MethodChannel.Result>()
    private val folderReplies = mutableListOf<MethodChannel.Result>()
    private val galleryReplies = mutableListOf<MethodChannel.Result>()
    private val photoReplies = mutableListOf<MethodChannel.Result>()
    private var consent: Pair<MethodChannel.Result, () -> Boolean>? = null
    private var network: ConnectivityManager.NetworkCallback? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState != null) Alarms.take(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BarcodeScanner.register(this, flutterEngine.dartExecutor.binaryMessenger)
        GoogleSignIn.register(this, flutterEngine.dartExecutor.binaryMessenger)
        network = Network.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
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
                "takeAction" -> result.success(Alarms.take(intent))
                else -> Alarms.handle(applicationContext, call, result)
            }
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, Share.CHANNEL).setMethodCallHandler { call, result -> Share.handle(this, call, result) }
        MethodChannel(messenger, Links.CHANNEL).setMethodCallHandler { call, result -> Links.handle(this, call, result) }
        MethodChannel(messenger, PassWidgets.CHANNEL).setMethodCallHandler { call, result -> PassWidgets.handle(applicationContext, call, result) }
        MethodChannel(messenger, Screen.CHANNEL).setMethodCallHandler { call, result -> Screen.handle(window, call, result) }
        MethodChannel(messenger, Landmarks.CHANNEL, StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue())
            .setMethodCallHandler { call, result -> Landmarks.handle(applicationContext, call, result) }
        MethodChannel(messenger, Files.CHANNEL, StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickFolder" -> runOnUiThread { pickFolder(result) }
                "askGalleryAccess" -> runOnUiThread { askGallery(result) }
                "pickPhotos" -> runOnUiThread { pickPhotos(result) }
                "galleryDelete", "galleryMove" -> changeGallery(call.argument<List<String>>("uris")!!.map(Uri::parse), call.argument<String>("folder"), result)
                else -> Files.handle(applicationContext, call, result)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        network?.let { Network.unregister(applicationContext, it) }
        network = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun pickFolder(result: MethodChannel.Result) {
        folderReplies += result
        if (folderReplies.size == 1) startActivityForResult(Files.pickIntent(), Files.PICK)
    }

    private fun pickPhotos(result: MethodChannel.Result) {
        photoReplies += result
        if (photoReplies.size == 1) startActivityForResult(Gallery.pickIntent(), PICK_PHOTOS)
    }

    private fun askGallery(result: MethodChannel.Result) {
        galleryReplies += result
        if (galleryReplies.size == 1) requestPermissions(Gallery.wanted(), GALLERY_READ)
    }

    /**
     * Deletes [uris], or with a [folder] moves them there, then replies true when every one is done. Those an earlier install wrote
     * wait for the user's consent in the system's own sheet; while one sheet is open another change fails.
     */
    private fun changeGallery(uris: List<Uri>, folder: String?, result: MethodChannel.Result) {
        fun run() = if (folder == null) Gallery.delete(applicationContext, uris) else Gallery.move(applicationContext, uris, folder)
        val left = try {
            run()
        } catch (e: Exception) {
            return result.error(e.javaClass.simpleName, e.message, null)
        }
        if (left.isEmpty()) return result.success(true)
        runOnUiThread {
            if (consent != null) return@runOnUiThread result.success(false)
            consent = result to { folder == null || Gallery.move(applicationContext, left, folder).isEmpty() }
            try {
                startIntentSenderForResult(Gallery.consent(applicationContext, left, folder != null).intentSender, GALLERY_CONSENT, null, 0, 0, 0)
            } catch (e: Exception) {
                consent = null
                result.error(e.javaClass.simpleName, e.message, null)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == GALLERY_CONSENT) {
            val (reply, then) = consent ?: return
            consent = null
            if (resultCode != RESULT_OK) return reply.success(false)
            Thread { runCatching(then).let { done -> runOnUiThread { reply.success(done.getOrDefault(false)) } } }.start()
            return
        }
        if (requestCode == PICK_PHOTOS) {
            val uris = Gallery.picked(resultCode, data)
            photoReplies.forEach { it.success(uris) }
            photoReplies.clear()
            return
        }
        if (requestCode != Files.PICK) return
        val uri = Files.picked(this, resultCode, data)
        folderReplies.forEach { it.success(uri) }
        folderReplies.clear()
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
        if (requestCode == GALLERY_READ) {
            galleryReplies.forEach { it.success(Gallery.access(this)) }
            galleryReplies.clear()
            return
        }
        if (requestCode != NOTIFICATIONS) return
        permissionReplies.forEach { it.success(Alarms.allowed(this)) }
        permissionReplies.clear()
    }

    private companion object {
        const val NOTIFICATIONS = 1
        const val GALLERY_READ = 3
        const val GALLERY_CONSENT = 4
        const val PICK_PHOTOS = 5
    }
}
