package dev.gzclp.tracker

import android.Manifest
import android.app.ActivityManager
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

class AppActivity : FlutterActivity() {
    private val permissionReplies = mutableListOf<MethodChannel.Result>()
    private val folderReplies = mutableListOf<MethodChannel.Result>()
    private val galleryReplies = mutableListOf<MethodChannel.Result>()
    private val photoReplies = mutableListOf<MethodChannel.Result>()
    private var consent: Pair<MethodChannel.Result, () -> Boolean>? = null
    private var alarms: MethodChannel? = null
    private var network: ConnectivityManager.NetworkCallback? = null
    private var icon: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState != null) Alarms.take(intent) else Alarms.tapped(this, intent)
        icon = savedInstanceState?.getString("icon") ?: AppIcon.shown(this)
        // After a restart Recents can hold an old card of the app, and a tap on it opens the app beside the one that runs.
        AppIcon.tasks(this).filter { it.taskInfo.taskId != taskId }.forEach { it.finishAndRemoveTask() }
        super.onCreate(savedInstanceState)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("icon", icon)
    }

    /** Back at the app's first screen keeps the app open behind the home screen. Android does so itself only for what the home screen started, and [IconActivity] started this. After a force stop an old photo picker can lie under this, so it need not be the first of its task. */
    override fun finishAfterTransition() {
        if (!moveTaskToBack(true)) super.finishAfterTransition()
    }

    /** Recents keeps one picture for as long as this activity lives, so [icon] stays what it was when the app opened. */
    override fun setTaskDescription(description: ActivityManager.TaskDescription) =
        super.setTaskDescription(AppIcon.recents(this, icon, description))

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
        alarms = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, Alarms.CHANNEL)
        Alarms.dart = alarms
        alarms!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNotifications" -> requestNotifications(result)
                "openNotificationSettings" -> {
                    startActivity(Alarms.settings(this))
                    result.success(null)
                }
                "takeAction" -> result.success(Alarms.next())
                else -> Alarms.handle(applicationContext, call, result)
            }
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        Share.sweep(applicationContext)
        MethodChannel(messenger, Share.CHANNEL).setMethodCallHandler { call, result -> Share.handle(this, call, result) }
        MethodChannel(messenger, Links.CHANNEL).setMethodCallHandler { call, result -> Links.handle(this, call, result) }
        MethodChannel(messenger, PassWidgets.CHANNEL).setMethodCallHandler { call, result -> PassWidgets.handle(applicationContext, call, result) }
        MethodChannel(messenger, AppIcon.CHANNEL).setMethodCallHandler { call, result -> AppIcon.handle(this, call, result) }
        MethodChannel(messenger, Screen.CHANNEL).setMethodCallHandler { call, result -> Screen.handle(window, call, result) }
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
        if (Alarms.dart === alarms) Alarms.dart = null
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
     * Deletes [uris], or with a [folder] moves them there, then replies true when every one is done. When an earlier install wrote
     * any of them, nothing changes before the user agrees in the system's own sheet; while one sheet is open another change fails.
     */
    private fun changeGallery(uris: List<Uri>, folder: String?, result: MethodChannel.Result) {
        fun run() = if (folder == null) Gallery.delete(applicationContext, uris) else Gallery.move(applicationContext, uris, folder)
        val ask = try {
            Gallery.toAsk(applicationContext, uris).ifEmpty { return result.success(run()) }
        } catch (e: Exception) {
            return result.error(e.javaClass.simpleName, e.message, null)
        }
        runOnUiThread {
            if (consent != null) return@runOnUiThread result.success(false)
            consent = result to ::run
            try {
                startIntentSenderForResult(Gallery.consent(applicationContext, ask, folder != null).intentSender, GALLERY_CONSENT, null, 0, 0, 0)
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
        GoogleSignIn.closed()
        Alarms.tapped(this, intent)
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
