package dev.gzclp.tracker.food

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import dev.gzclp.tracker.log.FoodEstimate
import java.io.File
import java.time.Duration
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlin.math.max
import kotlin.math.min

/**
 * One meal: its photos, oldest first, all named for the meal's time. [file] is the first photo still there, and keys the meal
 * wherever one name has to stand for it.
 */
data class Meal(val file: File, val at: OffsetDateTime, val photos: List<File> = listOf(file))

/**
 * Meal photos in app-private storage; the file name is the meal's time, so the folder is the log. A meal's first photo is
 * `<time>.jpg` and later ones `<time>_2.jpg`, `<time>_3.jpg`, so a meal is every photo sharing one time.
 * Never mirrored or synced: nothing here touches the event log.
 */
class FoodLog(private val dir: File, private val export: GalleryExport? = null) {
    fun meals(): List<Meal> =
        dir.listFiles().orEmpty().mapNotNull { f -> parse(f.name)?.let { it to f } }
            .groupBy({ it.first }, { it.second })
            .map { (at, files) -> files.sortedBy { index(it.name) }.let { Meal(it.first(), at, it) } }
            .sortedBy { it.at }

    /** Downscales [photo] (from the camera or the photo picker) into the log as a meal at [at], then deletes [photo]. */
    fun add(photo: File, at: OffsetDateTime): Meal = add(listOf(photo), at)

    /**
     * Saves [photos] as one meal at [at], moved a second later while another meal holds that second, so two meals never merge.
     * The sources are deleted once saved.
     */
    fun add(photos: List<File>, at: OffsetDateTime): Meal {
        require(photos.isNotEmpty()) { "A meal needs a photo" }
        dir.mkdirs()
        val taken = meals().mapTo(HashSet()) { it.at.toInstant() }
        var t = at.withNano(0)
        while (t.toInstant() in taken) t = t.plusSeconds(1)
        return photos.foldIndexed(null as Meal?) { i, meal, photo -> save(photo, t, i + 1, meal) }!!
    }

    /** Adds [photo] to [meal] after its last photo, then deletes [photo]. */
    fun addPhoto(meal: Meal, photo: File): Meal {
        val current = meals().firstOrNull { it.at.isEqual(meal.at) }
        val next = (current?.photos?.maxOf { index(it.name) } ?: 0) + 1
        return save(photo, meal.at, next, current)
    }

    private fun save(photo: File, at: OffsetDateTime, index: Int, meal: Meal?): Meal {
        dir.mkdirs()
        val out = File(dir, name(at, index))
        val bmp = downscale(photo) ?: error("Could not read the photo")
        val tmp = File(dir, out.name + ".tmp")
        tmp.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 82, it) }
        check(tmp.renameTo(out)) { "Could not save the photo" }
        photo.delete()
        GalleryExport.ensureExif(out, at)
        // A failed gallery copy never loses the meal: the private file is the source of truth.
        runCatching { export?.export(Meal(out, at)) }
        return if (meal == null) Meal(out, at) else Meal(meal.file, meal.at, meal.photos + out)
    }

    /** Deletes one of a meal's photos and its gallery copy; the meal's other photos stay. */
    fun removePhoto(meal: Meal, photo: File): Boolean {
        runCatching { export?.delete(Meal(photo, meal.at)) }
        return photo.delete()
    }

    /** Deletes every photo of [meal] and every gallery copy. */
    fun delete(meal: Meal): Boolean = meal.photos.map { removePhoto(meal, it) }.all { it }

    companion object {
        /** Short side of a saved photo, in pixels: as wide as the meal sheet shows it on a 1080 px phone, whatever its shape. */
        const val SHORT_SIDE = 1080
        /** No saved or decoded photo runs longer than this, so a panorama's short side never stretches it past what memory holds. */
        private const val LONG_LIMIT = 4096
        private val fmt = DateTimeFormatter.ofPattern("uuuuMMdd'T'HHmmssxx")
        /** How old a picked photo's own time may be and still be trusted as when the meal was eaten. */
        val MAX_AGE: Duration = Duration.ofDays(7)

        /** The [index]th photo of the meal at [at]: the first has no suffix, so an app that predates several photos lists only it. */
        fun name(at: OffsetDateTime, index: Int = 1) = fmt.format(at) + (if (index > 1) "_$index" else "") + ".jpg"
        /** The time of the meal a photo named [name] belongs to, or null when [name] is not a meal photo. */
        fun parse(name: String): OffsetDateTime? {
            if (!name.endsWith(".jpg") || index(name) == 0) return null
            return runCatching { OffsetDateTime.parse(name.removeSuffix(".jpg").substringBefore('_'), fmt) }.getOrNull()
        }
        /** The `food_estimate` name of a food scanned by its barcode at [at]: no file has it, so it lives only in the log. */
        fun scanName(at: OffsetDateTime) = fmt.format(at) + ".scan"

        /** The time of the scan named [name], or null when [name] is not a scan's. */
        fun scanTime(name: String): OffsetDateTime? =
            if (!name.endsWith(".scan")) null else runCatching { OffsetDateTime.parse(name.removeSuffix(".scan"), fmt) }.getOrNull()

        /** The scanned foods among [estimates] still logged (a removed one is unconfirmed), oldest first, each with its time. */
        fun scans(estimates: Collection<FoodEstimate>): List<Pair<OffsetDateTime, FoodEstimate>> =
            estimates.filter { it.confirmed }.mapNotNull { e -> scanTime(e.meal)?.let { it to e } }.sortedBy { it.first }

        /** Which photo of its meal [name] is, from 1; 0 when the suffix is not a number from 2 up. */
        private fun index(name: String): Int {
            val base = name.removeSuffix(".jpg")
            if ('_' !in base) return 1
            val suffix = base.substringAfter('_')
            return suffix.toIntOrNull()?.takeIf { it >= 2 && suffix == "$it" } ?: 0
        }

        /** When [file] was taken, from its EXIF; null when it has no readable capture time. */
        fun takenAt(file: File, zone: ZoneId): OffsetDateTime? = runCatching {
            val exif = ExifInterface(file.path)
            takenAt(exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL), exif.getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL), zone)
        }.getOrNull()

        /** EXIF DateTimeOriginal ("2026:11:10 12:30:05") at its OffsetTimeOriginal ("-08:00"), or in [zone] when that is missing. */
        fun takenAt(dateTime: String?, offset: String?, zone: ZoneId): OffsetDateTime? {
            val local = dateTime?.let { runCatching { LocalDateTime.parse(it.trim(), GalleryExport.exifDateTimeFmt) }.getOrNull() } ?: return null
            val off = offset?.let { runCatching { ZoneOffset.of(it.trim()) }.getOrNull() }
            return if (off != null) local.atOffset(off) else local.atZone(zone).toOffsetDateTime()
        }

        /** A photo time can be the meal's when it is not in the future and at most [MAX_AGE] old. */
        fun feasible(at: OffsetDateTime, now: OffsetDateTime) = !at.isAfter(now) && !at.isBefore(now.minus(MAX_AGE))

        /** Decodes [file] upright (the camera's EXIF rotation applied) with its short side at most [shortSide], never enlarged. */
        fun downscale(file: File, shortSide: Int = SHORT_SIDE): Bitmap? {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            fun fit(w: Int, h: Int) = minOf(1f, shortSide.toFloat() / min(w, h), LONG_LIMIT.toFloat() / max(w, h))
            if (min(bounds.outWidth, bounds.outHeight) <= 0) return null
            // Decodes at the largest power-of-two reduction that still leaves at least the size wanted, then scales the rest.
            val want = fit(bounds.outWidth, bounds.outHeight)
            var sample = 1
            while (sample * 2 * want <= 1f) sample *= 2
            val raw = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
            val scale = fit(raw.width, raw.height)
            val m = Matrix().apply {
                postScale(scale, scale)
                postRotate(rotation(file).toFloat())
            }
            return if (m.isIdentity) raw else Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true)
        }

        private fun rotation(file: File): Int = runCatching {
            when (ExifInterface(file.path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90
                ExifInterface.ORIENTATION_ROTATE_180 -> 180
                ExifInterface.ORIENTATION_ROTATE_270 -> 270
                else -> 0
            }
        }.getOrDefault(0)
    }
}
