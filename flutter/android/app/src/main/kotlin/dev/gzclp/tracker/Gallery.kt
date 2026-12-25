package dev.gzclp.tracker

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import android.provider.MediaStore.Images
import android.provider.MediaStore.MediaColumns
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream

/**
 * Meal and progress photos in the phone's gallery: MediaStore images under [ROOT], each a folder of JPEGs named for their
 * time, as `flutter/lib/food/gallery.dart` lists, writes, moves and deletes them. A photo this install wrote needs no permission;
 * one from an earlier install needs [wanted], and moving or deleting it needs the user's consent ([consent]).
 */
object Gallery {
    const val ROOT = "Pictures/Repsilon"

    private val images: Uri get() = Images.Media.EXTERNAL_CONTENT_URI

    private val columns = arrayOf(
        MediaColumns._ID, MediaColumns.DISPLAY_NAME, MediaColumns.RELATIVE_PATH, MediaColumns.SIZE, MediaColumns.DATA,
        MediaColumns.OWNER_PACKAGE_NAME,
    )

    /** The photos right in [folder], or with [deep] in the folders under it, as [item]s. */
    fun list(context: Context, folder: String, deep: Boolean): List<Map<String, Any?>> {
        val (where, arg) = if (deep) "${MediaColumns.RELATIVE_PATH} LIKE ?" to "$folder/%" else "${MediaColumns.RELATIVE_PATH} = ?" to "$folder/"
        return context.contentResolver.query(images, columns, where, arrayOf(arg), null)?.use { c ->
            buildList { while (c.moveToNext()) add(item(context, c)) }
        } ?: emptyList()
    }

    /** One photo as Dart reads it: its URI, name, folder without the trailing slash, size, file path, and whether this app wrote it. */
    private fun item(context: Context, c: Cursor): Map<String, Any?> = mapOf(
        "uri" to ContentUris.withAppendedId(images, c.getLong(0)).toString(),
        "name" to c.getString(1),
        "folder" to c.getString(2).orEmpty().removeSuffix("/"),
        "size" to c.getLong(3),
        "path" to c.getString(4),
        "owned" to (c.getString(5) == context.packageName),
    )

    private fun read(context: Context, uri: Uri): Map<String, Any?>? =
        context.contentResolver.query(uri, columns, null, null, null)?.use { if (it.moveToFirst()) item(context, it) else null }

    /**
     * A copy of [source] in [folder] as [name], taken at [takenMs], read back: an insert the gallery renamed, moved or cut short is
     * deleted and fails, so the caller keeps [source].
     */
    fun insert(context: Context, source: File, name: String, folder: String, takenMs: Long): Map<String, Any?> {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaColumns.DISPLAY_NAME, name)
            put(MediaColumns.MIME_TYPE, "image/jpeg")
            put(MediaColumns.RELATIVE_PATH, "$folder/")
            put(MediaColumns.IS_PENDING, 1)
            put(Images.Media.DATE_TAKEN, takenMs)
        }
        val uri = resolver.insert(images, values) ?: error("Could not save to the gallery")
        try {
            resolver.openFileDescriptor(uri, "w")?.use { fd ->
                FileOutputStream(fd.fileDescriptor).use { out ->
                    source.inputStream().use { it.copyTo(out) }
                    out.fd.sync()
                }
            } ?: error("Could not save to the gallery")
            resolver.update(uri, ContentValues().apply { put(MediaColumns.IS_PENDING, 0) }, null, null)
            val back = read(context, uri) ?: error("The gallery lost $name")
            check(back["name"] == name && back["folder"] == folder && back["size"] == source.length()) { "The gallery changed $name" }
            return back
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    /**
     * Those of [uris] still in the gallery when this app did not write every one of them, else none: the user is asked once, about
     * all of them, before any changes.
     */
    fun toAsk(context: Context, uris: List<Uri>): List<Uri> {
        val there = uris.mapNotNull { uri -> read(context, uri)?.let { uri to (it["owned"] == true) } }
        return if (there.all { it.second }) emptyList() else there.map { it.first }
    }

    /** Moves [uris] into [folder], true when every one moved or is gone from the gallery. */
    fun move(context: Context, uris: List<Uri>, folder: String): Boolean = uris.map { uri ->
        changed(context, uri) {
            context.contentResolver.update(uri, ContentValues().apply { put(MediaColumns.RELATIVE_PATH, "$folder/") }, null, null)
        }
    }.all { it }

    /** Deletes [uris], true when every one is gone from the gallery. */
    fun delete(context: Context, uris: List<Uri>): Boolean = uris.map { uri ->
        changed(context, uri) { context.contentResolver.delete(uri, null, null) }
    }.all { it }

    /** Runs [change] on [uri]: false when the app may not, true when done or the photo is already gone from the gallery. */
    private fun changed(context: Context, uri: Uri, change: () -> Unit) = try {
        change()
        true
    } catch (e: SecurityException) {
        read(context, uri) == null
    }

    /** The system's request to the user to let this app delete, or with [write] change, [uris] it did not write. */
    fun consent(context: Context, uris: List<Uri>, write: Boolean) =
        if (write) MediaStore.createWriteRequest(context.contentResolver, uris) else MediaStore.createDeleteRequest(context.contentResolver, uris)

    /** The system Photo Picker for any number of images, or on a phone without it the document picker. */
    fun pickIntent(): Intent =
        if (Build.VERSION.SDK_INT >= 33 || SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2) {
            Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*").putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, MediaStore.getPickImagesMaxLimit())
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }

    /** The content URIs [pickIntent] returned, none when the picker was closed. */
    fun picked(resultCode: Int, data: Intent?): List<String> {
        if (resultCode != Activity.RESULT_OK || data == null) return emptyList()
        val clip = data.clipData ?: return listOfNotNull(data.data?.toString())
        return (0 until clip.itemCount).map { clip.getItemAt(it).uri.toString() }
    }

    /**
     * Whether [uri] still opens: false once its photo is gone from the phone or the app may no longer read it. The file is opened too,
     * as the picker's index still lists a photo for a while after it is deleted.
     */
    fun open(context: Context, uri: Uri): Boolean {
        val resolver = context.contentResolver
        return try {
            if (resolver.query(uri, null, null, null, null)?.use { it.moveToFirst() } != true) return false
            resolver.openFileDescriptor(uri, "r")?.close() ?: return false
            true
        } catch (e: SecurityException) {
            false
        } catch (e: FileNotFoundException) {
            false
        }
    }

    /** [out] becomes a copy of [uri] shrunk by [Files.shrinkPhoto], written beside it first so a killed write leaves no cut-off [out]. */
    fun copy(context: Context, uri: Uri, out: File): String {
        val raw = File("${out.path}.raw")
        val part = File("${out.path}.part")
        try {
            context.contentResolver.openInputStream(uri)?.use { i -> raw.outputStream().use { i.copyTo(it) } } ?: error("Cannot read $uri")
            Files.shrinkPhoto(raw, part)
            if (!part.renameTo(out)) error("Cannot write ${out.name}")
        } finally {
            raw.delete()
            part.delete()
        }
        return out.path
    }

    /** Keeps the app's read access to [uri] past this run; true when Android granted it. */
    fun hold(context: Context, uri: Uri) = try {
        context.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        true
    } catch (e: SecurityException) {
        false
    }

    /** Gives back the access [hold] kept. */
    fun release(context: Context, uri: Uri) = try {
        context.contentResolver.releasePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
    } catch (e: SecurityException) {
        Unit
    }

    /** The permissions that show photos from an earlier install: all of them, or on Android 14 those the user picks. */
    fun wanted(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES)
        else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    /** "full" when every photo shows, "partial" when only those the user picked do, else "none": only this install's own. */
    fun access(context: Context): String {
        fun has(p: String) = context.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED
        val all = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_IMAGES else Manifest.permission.READ_EXTERNAL_STORAGE
        return when {
            has(all) -> "full"
            Build.VERSION.SDK_INT >= 34 && has(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) -> "partial"
            else -> "none"
        }
    }
}
