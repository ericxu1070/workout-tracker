package dev.gzclp.tracker.food

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.SystemClock
import android.util.Half
import android.util.Log
import dev.gzclp.tracker.log.FoodEstimate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.tensorflow.lite.Interpreter
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

data class Prediction(
    val label: String,
    /** Cosine similarity between the photo and the label's text, about 0.2 to 0.6; only the order means anything. */
    val score: Float,
    val kcalRange: Nutrition.KcalRange,
    /** Why this guess leads, in a few words, when it comes from the foods the user logged ([FoodMemory]) rather than the model. */
    val why: String? = null,
) {
    fun toEstimate(mealFileName: String): FoodEstimate =
        FoodEstimate(
            meal = mealFileName,
            label = label,
            kcalLow = kcalRange.low,
            kcalHigh = kcalRange.high,
            confirmed = true,
        )
}

/**
 * On-device food photo guesses, on LiteRT. The image half of Meta's PE-Core-T16-384 (Apache 2.0,
 * int8 dynamic range) turns the photo into an embedding, and each of the 312 labels in labels.txt is
 * scored by its cosine with that label's precomputed text embedding in text.bin. tools/food-eval
 * makes all three files (ship.py) and measured the model against the one before it.
 *
 * Every guess logs one line, for reading the time on a phone: `adb logcat -s FoodClassifier`.
 */
object Classifier {
    private const val MODEL_PATH = "food/model.tflite"
    private const val LABELS_PATH = "food/labels.txt"
    private const val TEXT_PATH = "food/text.bin"
    private const val TAG = "FoodClassifier"
    const val INPUT_SIZE = 384
    const val DIM = 512

    @Volatile
    private var interpreter: Interpreter? = null
    @Volatile
    private var labels: List<String>? = null
    /** labels.size rows of [DIM] floats, each row L2-normalised. */
    @Volatile
    private var text: FloatArray? = null
    @Volatile
    private var loadMs = -1L
    @Volatile
    private var modelMs = 0L

    /** Synchronously classifies [photo] into the top [topK] candidate predictions. */
    fun classifySync(context: Context, photo: File, topK: Int = 3): List<Prediction> {
        val start = SystemClock.elapsedRealtime()
        val bmp = square(photo, INPUT_SIZE) ?: return emptyList()
        return classifyBitmap(context, bmp, topK, SystemClock.elapsedRealtime() - start)
    }

    /** Asynchronously classifies [photo] off the main thread. */
    suspend fun classify(context: Context, photo: File, topK: Int = 3): List<Prediction> =
        withContext(Dispatchers.IO) {
            classifySync(context, photo, topK)
        }

    /**
     * [photo]'s guesses with the foods the user logged: the one [memory] recalls for photos like it first, then the model's, [topK] in all.
     * Off the main thread.
     */
    suspend fun guesses(context: Context, photo: File, memory: FoodMemory, topK: Int = 3): List<Prediction> =
        withContext(Dispatchers.IO) {
            val start = SystemClock.elapsedRealtime()
            val bmp = square(photo, INPUT_SIZE) ?: return@withContext emptyList()
            val decodeMs = SystemClock.elapsedRealtime() - start
            val emb = embedBitmap(context, bmp) ?: return@withContext emptyList()
            FoodMemory.merge(memory.suggest(emb), scored(context, emb, topK, decodeMs), topK)
        }

    /** [photo]'s embedding, L2-normalised, or null when it cannot be read or the model cannot run. */
    fun embed(context: Context, photo: File): FloatArray? = square(photo, INPUT_SIZE)?.let { embedBitmap(context, it) }

    /** Classifies a decoded [bmp], centre-cropping it to a square first; [decodeMs] only goes into the log line. */
    fun classifyBitmap(context: Context, bmp: Bitmap, topK: Int = 3, decodeMs: Long = 0): List<Prediction> =
        embedBitmap(context, bmp)?.let { scored(context, it, topK, decodeMs) }.orEmpty()

    /** The labels nearest [emb], best first. */
    private fun scored(context: Context, emb: FloatArray, topK: Int, decodeMs: Long): List<Prediction> {
        val classLabels = getLabels(context)
        val table = getText(context, classLabels.size) ?: return emptyList()
        val scores = FloatArray(classLabels.size) { row ->
            var s = 0f
            val o = row * DIM
            for (j in 0 until DIM) s += table[o + j] * emb[j]
            s
        }
        val results = scores.indices.sortedByDescending { scores[it] }.take(topK).map { i ->
            Prediction(classLabels[i], scores[i], Nutrition.range(classLabels[i], context))
        }
        val load = loadMs.also { loadMs = -1L }
        Log.i(TAG, "decode $decodeMs ms, model $modelMs ms" + (if (load >= 0) ", first photo after a $load ms model load" else "") +
            ": " + results.joinToString { "${it.label} %.3f".format(java.util.Locale.US, it.score) })
        return results
    }

    /** The embedding of [bmp], centre-cropped to a square, L2-normalised; null without the model. */
    private fun embedBitmap(context: Context, bmp: Bitmap): FloatArray? {
        val classLabels = getLabels(context)
        val table = getText(context, classLabels.size)
        val interp = getInterpreter(context)

        // No model, no guess: a made-up label would read as the photo's estimate.
        if (interp == null || classLabels.isEmpty() || table == null) return null

        return try {
            val start = SystemClock.elapsedRealtime()
            val sq = centreSquare(bmp, INPUT_SIZE)
            val pixels = IntArray(INPUT_SIZE * INPUT_SIZE)
            sq.getPixels(pixels, 0, INPUT_SIZE, 0, 0, INPUT_SIZE, INPUT_SIZE)
            // RGB as float 0..255; the model does its own mean and std normalisation.
            val input = ByteBuffer.allocateDirect(4 * pixels.size * 3).order(ByteOrder.nativeOrder())
            for (p in pixels) {
                input.putFloat(((p shr 16) and 0xFF).toFloat())
                input.putFloat(((p shr 8) and 0xFF).toFloat())
                input.putFloat((p and 0xFF).toFloat())
            }
            input.rewind()
            val output = Array(1) { FloatArray(DIM) }

            // One shared Interpreter, which is not thread-safe; meals classify concurrently.
            synchronized(interp) { interp.run(input, output) }
            val emb = output[0]
            modelMs = SystemClock.elapsedRealtime() - start
            val norm = kotlin.math.sqrt(emb.sumOf { (it * it).toDouble() }).toFloat()
            // A runtime without the model's int8 kernels returns zeros, and every label would tie.
            if (norm * norm < 0.5f) {
                Log.w(TAG, "model returned an empty embedding; no guesses")
                return null
            }
            FloatArray(DIM) { emb[it] / norm }
        } catch (t: Throwable) {
            Log.w(TAG, "classify failed", t)
            null
        }
    }

    /** [photo] upright (EXIF rotation applied), scaled so its short side is about [size], centre-cropped to a [size] square. */
    fun square(photo: File, size: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(photo.path, bounds)
        val short = min(bounds.outWidth, bounds.outHeight)
        if (short <= 0) return null
        // JPEG subsampling, then one bilinear step under 2x: close to the area filter the evaluation used.
        val upright = FoodLog.downscale(photo, ceil(size.toDouble() * max(bounds.outWidth, bounds.outHeight) / short).toInt()) ?: return null
        return centreSquare(upright, size)
    }

    /** The centre square of [bmp], scaled to [size]: the photo keeps its shape instead of being squashed. */
    fun centreSquare(bmp: Bitmap, size: Int): Bitmap {
        if (bmp.width == size && bmp.height == size) return bmp
        val s = min(bmp.width, bmp.height)
        val crop = Bitmap.createBitmap(bmp, (bmp.width - s) / 2, (bmp.height - s) / 2, s, s)
        return if (s == size) crop else Bitmap.createScaledBitmap(crop, size, size, true)
    }

    private fun getLabels(context: Context): List<String> {
        labels?.let { return it }
        return synchronized(this) {
            labels ?: runCatching {
                context.assets.open(LABELS_PATH).bufferedReader().readLines().filter { it.isNotEmpty() }
            }.getOrElse { emptyList() }.also { labels = it }
        }
    }

    /** text.bin: [rows] x [DIM] float16, little-endian. Null when missing or the wrong size for the labels. */
    private fun getText(context: Context, rows: Int): FloatArray? {
        text?.let { return it }
        return synchronized(this) {
            text ?: runCatching {
                val bytes = context.assets.open(TEXT_PATH).use { it.readBytes() }
                check(bytes.size == rows * DIM * 2) { "text.bin holds ${bytes.size} bytes, not $rows x $DIM float16" }
                val halves = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
                FloatArray(rows * DIM) { Half.toFloat(halves.get(it)) }
            }.onFailure { Log.w(TAG, "no text table", it) }.getOrNull().also { text = it }
        }
    }

    private fun getInterpreter(context: Context): Interpreter? {
        interpreter?.let { return it }
        return synchronized(this) {
            interpreter ?: runCatching {
                val start = SystemClock.elapsedRealtime()
                val buffer = loadModelFile(context) ?: return null
                val options = Interpreter.Options().apply {
                    setNumThreads(4)
                }
                Interpreter(buffer, options).also { loadMs = SystemClock.elapsedRealtime() - start }
            }.getOrNull().also { interpreter = it }
        }
    }

    private fun loadModelFile(context: Context): ByteBuffer? = runCatching {
        try {
            val afd = context.assets.openFd(MODEL_PATH)
            val channel = FileInputStream(afd.fileDescriptor).channel
            channel.map(FileChannel.MapMode.READ_ONLY, afd.startOffset, afd.declaredLength)
        } catch (e: Exception) {
            val bytes = context.assets.open(MODEL_PATH).readBytes()
            ByteBuffer.allocateDirect(bytes.size).apply {
                order(ByteOrder.nativeOrder())
                put(bytes)
                rewind()
            }
        }
    }.getOrNull()
}
