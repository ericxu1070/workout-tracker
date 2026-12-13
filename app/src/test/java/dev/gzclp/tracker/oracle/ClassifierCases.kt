package dev.gzclp.tracker.oracle

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Shader
import android.media.ExifInterface
import android.util.Half
import dev.gzclp.tracker.food.Classifier
import dev.gzclp.tracker.food.FoodLog
import dev.gzclp.tracker.food.Prediction
import kotlinx.serialization.json.JsonElement
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Random
import kotlin.math.ceil

/**
 * The food classifier's steps around the model, for the Flutter port. Robolectric cannot load LiteRT's native library, so the
 * model never runs here. `classifier` cases name a synthetic JPEG in `oracle/cases/classifier/` and give the
 * FNV-1a digest of the float tensor Kotlin feeds the model for it. `classifier_scores` cases give an embedding and the labels `Classifier` ranks for it.
 */
class ClassifierCases(private val context: Context, private val paint: Boolean) {
    val files: Map<String, (File) -> List<JsonElement>> = linkedMapOf("classifier" to ::photos, "classifier_scores" to { _ -> scores() })

    private class Shot(val w: Int, val h: Int, val orientation: Int, val draw: Canvas.(Int, Int, Random) -> Unit)

    private fun paint(color: Int) = Paint().apply { this.color = color; isAntiAlias = true }

    private val painters: List<Canvas.(Int, Int, Random) -> Unit> = listOf(
        { _, _, r -> drawColor(Color.rgb(r.nextInt(256), r.nextInt(256), r.nextInt(256))) },
        { w, h, r ->
            drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, w.toFloat(), r.nextInt(h).toFloat(), Color.rgb(r.nextInt(256), 40, 20), Color.rgb(250, r.nextInt(256), 90), Shader.TileMode.CLAMP) })
        },
        { w, h, r ->
            drawPaint(Paint().apply { shader = RadialGradient(w / 2f, h / 2f, maxOf(w, h) / 2f, Color.rgb(255, 230, r.nextInt(256)), Color.rgb(r.nextInt(120), 60, 30), Shader.TileMode.CLAMP) })
        },
        { w, h, r ->
            drawColor(Color.rgb(120 + r.nextInt(60), 80, 40))
            drawCircle(w / 2f, h / 2f, minOf(w, h) * 0.42f, paint(Color.WHITE))
            repeat(12) { drawCircle(w * (0.3f + 0.4f * r.nextFloat()), h * (0.3f + 0.4f * r.nextFloat()), minOf(w, h) * 0.05f, paint(Color.rgb(r.nextInt(256), r.nextInt(256), r.nextInt(256)))) }
        },
        { w, h, r ->
            val stripe = 4 + r.nextInt(40)
            val a = Color.rgb(r.nextInt(256), r.nextInt(256), r.nextInt(256))
            val b = Color.rgb(r.nextInt(256), r.nextInt(256), r.nextInt(256))
            var x = 0
            while (x < w) {
                drawRect(x.toFloat(), 0f, (x + stripe).toFloat(), h.toFloat(), paint(if (x / stripe % 2 == 0) a else b))
                x += stripe
            }
        },
        { w, h, r ->
            val cell = 8 + r.nextInt(56)
            for (y in 0 until h step cell) for (x in 0 until w step cell) {
                drawRect(x.toFloat(), y.toFloat(), (x + cell).toFloat(), (y + cell).toFloat(), paint(if ((x / cell + y / cell) % 2 == 0) Color.rgb(230, 220, 200) else Color.rgb(60, 90, r.nextInt(256))))
            }
        },
        { w, h, r ->
            drawColor(Color.rgb(r.nextInt(80), r.nextInt(80), r.nextInt(80)))
            for (i in 9 downTo 1) drawCircle(w / 2f, h / 2f, minOf(w, h) * i / 18f, paint(Color.rgb(25 * i, 255 - 20 * i, r.nextInt(256))))
        },
        { w, h, r ->
            drawColor(Color.rgb(245, 240, 230))
            val path = Path().apply {
                moveTo(w * r.nextFloat(), 0f)
                lineTo(w.toFloat(), h * r.nextFloat())
                lineTo(w * r.nextFloat(), h.toFloat())
                lineTo(0f, h * r.nextFloat())
                close()
            }
            drawPath(path, paint(Color.rgb(200, 120 + r.nextInt(100), 30)))
        },
        { w, h, r ->
            val px = IntArray(w * h) { i -> val x = i % w; val y = i / w; Color.rgb((x * 7 + y * 3) and 0xFF, (x xor y) and 0xFF, (x * y / 31 + r.nextInt(8)) and 0xFF) }
            val bmp = Bitmap.createBitmap(px, w, h, Bitmap.Config.ARGB_8888)
            drawBitmap(bmp, 0f, 0f, null)
        },
        { w, h, r ->
            drawColor(Color.rgb(30, 110, 40))
            repeat(60) { drawOval(w * r.nextFloat(), h * r.nextFloat(), w * r.nextFloat(), h * r.nextFloat(), paint(Color.argb(160, r.nextInt(256), 200, r.nextInt(120)))) }
        },
    )

    private val sizes = listOf(
        Triple(512, 384, ExifInterface.ORIENTATION_NORMAL), Triple(384, 512, ExifInterface.ORIENTATION_NORMAL),
        Triple(640, 480, ExifInterface.ORIENTATION_NORMAL), Triple(300, 200, ExifInterface.ORIENTATION_NORMAL),
        Triple(200, 200, ExifInterface.ORIENTATION_NORMAL), Triple(768, 768, ExifInterface.ORIENTATION_NORMAL),
        Triple(800, 800, ExifInterface.ORIENTATION_NORMAL), Triple(1080, 1440, ExifInterface.ORIENTATION_NORMAL),
        Triple(1440, 1080, ExifInterface.ORIENTATION_NORMAL), Triple(1080, 1920, ExifInterface.ORIENTATION_NORMAL),
        Triple(1081, 1443, ExifInterface.ORIENTATION_NORMAL), Triple(1080, 1080, ExifInterface.ORIENTATION_NORMAL),
        Triple(4096, 512, ExifInterface.ORIENTATION_NORMAL), Triple(1000, 750, ExifInterface.ORIENTATION_NORMAL),
        Triple(640, 480, ExifInterface.ORIENTATION_ROTATE_90), Triple(640, 480, ExifInterface.ORIENTATION_ROTATE_180),
        Triple(640, 480, ExifInterface.ORIENTATION_ROTATE_270), Triple(1440, 1080, ExifInterface.ORIENTATION_ROTATE_90),
        Triple(384, 384, ExifInterface.ORIENTATION_ROTATE_90), Triple(500, 400, ExifInterface.ORIENTATION_FLIP_HORIZONTAL),
    )

    private val shots: List<Shot> =
        List(30) { i -> Shot(384, 384, ExifInterface.ORIENTATION_NORMAL, painters[i % painters.size]) } +
            sizes.mapIndexed { i, (w, h, o) -> Shot(w, h, o, painters[(i * 3 + 1) % 8]) }

    private fun jpeg(shot: Shot, seed: Int, file: File) {
        val bmp = Bitmap.createBitmap(shot.w, shot.h, Bitmap.Config.ARGB_8888)
        Canvas(bmp).apply { drawColor(Color.BLACK) }.let { shot.draw(it, shot.w, shot.h, Random(seed.toLong())) }
        file.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 82, it) }
        if (shot.orientation != ExifInterface.ORIENTATION_NORMAL) {
            ExifInterface(file.path).apply { setAttribute(ExifInterface.TAG_ORIENTATION, "${shot.orientation}"); saveAttributes() }
        }
    }

    /** The tensor `Classifier` builds from the [Classifier.square] of [file]: R, G, B floats per pixel, row by row, little-endian. */
    private fun tensor(file: File): ByteArray? {
        val sq = Classifier.square(file, Classifier.INPUT_SIZE) ?: return null
        val pixels = IntArray(Classifier.INPUT_SIZE * Classifier.INPUT_SIZE)
        sq.getPixels(pixels, 0, Classifier.INPUT_SIZE, 0, 0, Classifier.INPUT_SIZE, Classifier.INPUT_SIZE)
        val input = ByteBuffer.allocate(4 * pixels.size * 3).order(ByteOrder.LITTLE_ENDIAN)
        for (p in pixels) {
            input.putFloat(((p shr 16) and 0xFF).toFloat())
            input.putFloat(((p shr 8) and 0xFF).toFloat())
            input.putFloat((p and 0xFF).toFloat())
        }
        return input.array()
    }

    /** FNV-1a, 64 bits: a digest both sides compute in a few lines. */
    private fun fnv(bytes: ByteArray): String {
        var h = -0x340d631b7bdddcdbL
        for (b in bytes) h = (h xor (b.toLong() and 0xff)) * 0x100000001b3L
        return "%016x".format(h)
    }

    /** Gives each shot's case from `NN.jpg` in [dir], painting it there first when [paint]; the raw tensors go to `build/classifier-tensors` to compare by hand. */
    private fun photos(dir: File): List<JsonElement> {
        dir.mkdirs()
        val dump = File("build/classifier-tensors").apply { mkdirs() }
        return shots.mapIndexed { i, shot ->
            val name = "%02d.jpg".format(i)
            val file = File(dir, name)
            if (paint) jpeg(shot, i, file)
            val b = BitmapFactory.Options().apply { inJustDecodeBounds = true }.also { BitmapFactory.decodeFile(file.path, it) }
            val long = ceil(Classifier.INPUT_SIZE.toDouble() * maxOf(b.outWidth, b.outHeight) / minOf(b.outWidth, b.outHeight)).toInt()
            val upright = FoodLog.downscale(file, long)?.let { listOf(it.width, it.height) }
            val t = tensor(file)
            t?.let { File(dump, "$name.f32").writeBytes(it) }
            EngineCasesB.j(
                mapOf(
                    "in" to mapOf("file" to "classifier/$name", "jpegFnv" to fnv(file.readBytes()), "w" to shot.w, "h" to shot.h, "orientation" to shot.orientation),
                    "out" to mapOf("tensorFnv" to t?.let(::fnv), "upright" to upright),
                ),
            )
        }
    }

    private fun textRows(): List<FloatArray> {
        val bytes = context.assets.open("food/text.bin").use { it.readBytes() }
        val halves = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        return List(bytes.size / 2 / Classifier.DIM) { row -> FloatArray(Classifier.DIM) { Half.toFloat(halves.get(row * Classifier.DIM + it)) } }
    }

    private fun unit(v: FloatArray): FloatArray {
        val norm = kotlin.math.sqrt(v.sumOf { (it * it).toDouble() }).toFloat()
        return FloatArray(v.size) { v[it] / norm }
    }

    @Suppress("UNCHECKED_CAST")
    private fun scored(emb: FloatArray, k: Int): List<Prediction> =
        Classifier::class.java.getDeclaredMethod("scored", Context::class.java, FloatArray::class.java, Int::class.javaPrimitiveType, Long::class.javaPrimitiveType)
            .apply { isAccessible = true }.invoke(Classifier, context, emb, k, 0L) as List<Prediction>

    private fun scores(): List<JsonElement> {
        val rows = textRows()
        val r = Random(11)
        val embeddings = buildList {
            repeat(12) { add(unit(FloatArray(Classifier.DIM) { r.nextGaussian().toFloat() })) }
            repeat(8) { val i = r.nextInt(rows.size); add(rows[i]) }
            repeat(12) {
                val a = rows[r.nextInt(rows.size)]
                val b = rows[r.nextInt(rows.size)]
                val t = 0.45f + 0.1f * r.nextFloat()
                add(unit(FloatArray(Classifier.DIM) { a[it] * t + b[it] * (1 - t) }))
            }
            add(FloatArray(Classifier.DIM))
            add(FloatArray(Classifier.DIM) { if (it == 7) 1f else 0f })
        }
        return embeddings.map { emb ->
            EngineCasesB.j(
                mapOf(
                    "in" to mapOf("k" to 5, "embedding" to emb.toList()),
                    "out" to scored(emb, 5).map { mapOf("label" to it.label, "score" to it.score, "low" to it.kcalRange.low, "high" to it.kcalRange.high) },
                ),
            )
        }
    }
}
