package dev.gzclp.tracker

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.MediaStore.Images
import android.provider.MediaStore.MediaColumns
import java.io.File

/**
 * Meal and progress photos in the phone's gallery (ADR 75): MediaStore images under [ROOT], each a folder of JPEGs named for their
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
        }
        val uri = resolver.insert(images, values) ?: error("Could not save to the gallery")
        try {
            resolver.openOutputStream(uri)?.use { out -> source.inputStream().use { it.copyTo(out) } } ?: error("Could not save to the gallery")
            resolver.update(uri, ContentValues().apply { put(MediaColumns.IS_PENDING, 0) }, null, null)
            resolver.update(uri, ContentValues().apply { put(Images.Media.DATE_TAKEN, takenMs) }, null, null)
            val back = read(context, uri) ?: error("The gallery lost $name")
            check(back["name"] == name && back["folder"] == folder && back["size"] == source.length()) { "The gallery changed $name" }
            return back
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    /** Moves [uris] into [folder] and returns those it may not move without the user's consent. */
    fun move(context: Context, uris: List<Uri>, folder: String): List<Uri> = uris.filter { uri ->
        needsConsent(context, uri) {
            context.contentResolver.update(uri, ContentValues().apply { put(MediaColumns.RELATIVE_PATH, "$folder/") }, null, null)
        }
    }

    /** Deletes [uris] and returns those it may not delete without the user's consent. */
    fun delete(context: Context, uris: List<Uri>): List<Uri> = uris.filter { uri ->
        needsConsent(context, uri) { context.contentResolver.delete(uri, null, null) }
    }

    /** Runs [change] on [uri]: true when it needs the user's consent, false when done or the photo is already gone from the gallery. */
    private fun needsConsent(context: Context, uri: Uri, change: () -> Unit) = try {
        change()
        false
    } catch (e: SecurityException) {
        val id = arrayOf("${ContentUris.parseId(uri)}")
        context.contentResolver.query(Images.Media.EXTERNAL_CONTENT_URI, arrayOf(MediaColumns._ID), "${MediaColumns._ID} = ?", id, null)?.use { it.moveToFirst() } == true
    }

    /** The system's request to the user to let this app delete, or with [write] change, [uris] it did not write. */
    fun consent(context: Context, uris: List<Uri>, write: Boolean) =
        if (write) MediaStore.createWriteRequest(context.contentResolver, uris) else MediaStore.createDeleteRequest(context.contentResolver, uris)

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
