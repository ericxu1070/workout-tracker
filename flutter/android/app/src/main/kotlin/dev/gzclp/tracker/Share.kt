package dev.gzclp.tracker

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

object Share {
    const val CHANNEL = "dev.gzclp.tracker/share"
    private const val KEEP_MS = 24 * 60 * 60 * 1000L

    fun intent(text: String): Intent =
        Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null)

    private fun dir(context: Context) = File(context.cacheDir, "share")

    /** Deletes copies older than a day, by when they were made. */
    fun sweep(context: Context) {
        dir(context).listFiles()?.filter { it.lastModified() < System.currentTimeMillis() - KEEP_MS }?.forEach(File::deleteRecursively)
    }

    /** Sends a copy of [file] from the cache folder other apps may be let into, so none ever sees where the photos are. */
    fun intent(context: Context, file: File): Intent {
        sweep(context)
        val copy = File(dir(context), "${System.currentTimeMillis()}/${file.name}").apply { parentFile!!.mkdirs() }
        file.inputStream().use { from -> copy.outputStream().use { from.copyTo(it) } }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.share", copy)
        val type = when (file.extension.lowercase()) {
            "mp4" -> "video/mp4"
            "png" -> "image/png"
            else -> "image/jpeg"
        }
        val send = Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(null, uri)
        return Intent.createChooser(send, null)
    }

    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result) {
        val intent = when (call.method) {
            "text" -> intent(call.arguments as String)
            "file" -> {
                val file = File(call.argument<String>("path")!!)
                try {
                    intent(activity, file)
                } catch (e: Exception) {
                    return result.error(e.javaClass.simpleName, e.message, null)
                } finally {
                    if (call.argument<Boolean>("made") == true) file.delete()
                }
            }
            else -> return result.notImplemented()
        }
        activity.startActivity(intent)
        result.success(null)
    }
}
