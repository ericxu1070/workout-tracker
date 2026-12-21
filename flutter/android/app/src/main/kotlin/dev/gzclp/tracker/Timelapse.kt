package dev.gzclp.tracker

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.media.ExifInterface
import android.media.MediaCodec
import android.media.MediaCodecInfo.CodecCapabilities
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File

/**
 * The progress photos' timelapse as an mp4 (ADR 66), made with the phone's own H.264 encoder and [MediaMuxer]: each
 * photo, oldest first, cropped to fill a frame 3 wide by 4 high as the app's camera guide frames it, its date under it, held for a slot and, with a
 * crossfade, fading in over the one before through the first half of it, as the app's slideshow plays (`flutter/lib/account/timelapse.dart`).
 */
object Timelapse {
    const val WIDTH = 720
    const val PHOTO_HEIGHT = 960
    const val DATE_BAND = 96
    const val HEIGHT = PHOTO_HEIGHT + DATE_BAND
    const val FPS = 30

    /** What frame [frame] shows when each of [count] photos holds [slotFrames]: the photo under, the one over it, and the top's opacity. */
    data class Frame(val under: Int, val over: Int, val alpha: Float) {
        /** The photo whose date shows: the one under until the top is half faded in. */
        val dated: Int get() = if (alpha < 0.5f) under else over
    }

    fun frames(count: Int, slotMs: Int): Int = count * slotFrames(slotMs)

    fun slotFrames(slotMs: Int): Int = maxOf(1, Math.round(slotMs * FPS / 1000f))

    fun frame(frame: Int, slotFrames: Int, fade: Boolean): Frame {
        val over = frame / slotFrames
        val into = (frame % slotFrames).toFloat() / slotFrames
        return Frame(maxOf(0, over - 1), over, if (over == 0 || !fade) 1f else minOf(1f, into * 2))
    }

    /** The largest part of a [width] by [height] photo, centered, with the shape of a frame [WIDTH] by [PHOTO_HEIGHT]. */
    fun crop(width: Int, height: Int): Rect {
        val w = minOf(width.toLong(), height.toLong() * WIDTH / PHOTO_HEIGHT).toInt()
        val h = minOf(height.toLong(), width.toLong() * PHOTO_HEIGHT / WIDTH).toInt()
        val left = (width - w) / 2
        val top = (height - h) / 2
        return Rect(left, top, left + w, top + h)
    }

    /** [argb], [width] by [height], as BT.601 limited-range Y, U and V planes, each chroma sample the mean of its 2 by 2 block. */
    fun yuv(argb: IntArray, width: Int, height: Int): Triple<ByteArray, ByteArray, ByteArray> {
        val y = ByteArray(width * height)
        val u = ByteArray(width * height / 4)
        val v = ByteArray(width * height / 4)
        for (i in argb.indices) {
            val c = argb[i]
            y[i] = (((66 * Color.red(c) + 129 * Color.green(c) + 25 * Color.blue(c) + 128) shr 8) + 16).toByte()
        }
        for (row in 0 until height / 2) {
            for (col in 0 until width / 2) {
                var (r, g, b) = Triple(0, 0, 0)
                for ((dx, dy) in listOf(0 to 0, 1 to 0, 0 to 1, 1 to 1)) {
                    val c = argb[(2 * row + dy) * width + 2 * col + dx]
                    r += Color.red(c)
                    g += Color.green(c)
                    b += Color.blue(c)
                }
                r /= 4
                g /= 4
                b /= 4
                val at = row * (width / 2) + col
                u[at] = (((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128).toByte()
                v[at] = (((112 * r - 94 * g - 18 * b + 128) shr 8) + 128).toByte()
            }
        }
        return Triple(y, u, v)
    }

    /** [photo] decoded upright, as its EXIF says, at no more than twice [WIDTH] across. */
    fun decode(photo: File): Bitmap {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(photo.path, bounds)
        var sample = 1
        while (minOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= WIDTH) sample *= 2
        val raw = BitmapFactory.decodeFile(photo.path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: error("Cannot read ${photo.name}")
        val turn = when (ExifInterface(photo.path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> return raw
        }
        return Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, Matrix().apply { postRotate(turn) }, true)
    }

    /**
     * Draws frame [f] onto [canvas]: [photo] gives each photo by its place, [dates] each date, and [aligns] how each photo moves to line up
     * with the reference (ADR 111), as [a, b, dx, dy] in frame widths, or null where it shows as it is; black where a moved photo leaves the frame.
     */
    fun draw(canvas: Canvas, photo: (Int) -> Bitmap, dates: List<String>, f: Frame, aligns: List<List<Float>?>? = null) {
        canvas.drawColor(Color.BLACK)
        val box = Rect(0, 0, WIDTH, PHOTO_HEIGHT)
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        fun put(i: Int) {
            val it = photo(i)
            canvas.save()
            canvas.clipRect(box)
            aligns?.getOrNull(i)?.let { (a, b, dx, dy) -> canvas.concat(Matrix().apply { setValues(floatArrayOf(a, -b, dx * WIDTH, b, a, dy * WIDTH, 0f, 0f, 1f)) }) }
            canvas.drawBitmap(it, crop(it.width, it.height), box, paint)
            canvas.restore()
        }
        if (f.alpha < 1f) put(f.under)
        paint.alpha = Math.round(f.alpha * 255)
        put(f.over)
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 44f
            textAlign = Paint.Align.CENTER
            typeface = Typeface.DEFAULT_BOLD
        }
        canvas.drawText(dates[f.dated], WIDTH / 2f, HEIGHT - DATE_BAND / 2f + 16f, text)
    }

    /** Encodes [photos], oldest first, with [dates], each held [slotMs], crossfading in when [fade] and moved by [aligns] as [draw] moves it, into the mp4 [out]. */
    fun encode(photos: List<File>, dates: List<String>, slotMs: Int, fade: Boolean, out: File, aligns: List<List<Float>?>? = null) {
        require(photos.isNotEmpty() && photos.size == dates.size)
        val held = mutableMapOf<Int, Bitmap>()
        fun photo(i: Int) = held.getOrPut(i) {
            held.keys.filter { it < i - 1 }.forEach { held.remove(it)!!.recycle() }
            decode(photos[i])
        }
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, WIDTH, HEIGHT).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_BIT_RATE, 6_000_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, FPS)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            setInteger(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT601_NTSC)
            setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED)
            setInteger(MediaFormat.KEY_COLOR_TRANSFER, MediaFormat.COLOR_TRANSFER_SDR_VIDEO)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        val muxer = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            val frame = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(frame)
            val pixels = IntArray(WIDTH * HEIGHT)
            val slot = slotFrames(slotMs)
            val total = photos.size * slot
            val info = MediaCodec.BufferInfo()
            var track = -1
            var next = 0
            var done = false
            while (!done) {
                if (next <= total) {
                    val index = codec.dequeueInputBuffer(10_000)
                    if (index >= 0) {
                        val at = next * 1_000_000L / FPS
                        if (next == total) {
                            codec.queueInputBuffer(index, 0, 0, at, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        } else {
                            draw(canvas, ::photo, dates, frame(next, slot, fade), aligns)
                            frame.getPixels(pixels, 0, WIDTH, 0, 0, WIDTH, HEIGHT)
                            val image = codec.getInputImage(index)!!
                            val (y, u, v) = yuv(pixels, WIDTH, HEIGHT)
                            for ((plane, data) in image.planes.zip(listOf(y, u, v))) {
                                val w = if (plane === image.planes[0]) WIDTH else WIDTH / 2
                                val buffer = plane.buffer
                                for (row in 0 until data.size / w) {
                                    for (col in 0 until w) buffer.put(row * plane.rowStride + col * plane.pixelStride, data[row * w + col])
                                }
                            }
                            codec.queueInputBuffer(index, 0, WIDTH * HEIGHT * 3 / 2, at, 0)
                        }
                        next++
                    }
                }
                when (val out = codec.dequeueOutputBuffer(info, 10_000)) {
                    MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        track = muxer.addTrack(codec.outputFormat)
                        muxer.start()
                    }
                    in 0..Int.MAX_VALUE -> {
                        if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 && info.size > 0) {
                            muxer.writeSampleData(track, codec.getOutputBuffer(out)!!, info)
                        }
                        codec.releaseOutputBuffer(out, false)
                        done = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                    }
                }
            }
            muxer.stop()
        } finally {
            codec.release()
            muxer.release()
            held.values.forEach(Bitmap::recycle)
        }
    }
}
