package dev.gzclp.tracker.food

import android.util.Log
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File

/**
 * The foods the user confirmed, by what their photos look like: each confirmed photo's L2-normalised embedding with the label and kcal
 * confirmed for it, in one app-private file that is never mirrored, backed up or exported. A new photo whose nearest stored photos
 * agree on a food gets that food first ([suggest]). The rule's numbers come from tools/food-eval/memory.py.
 *
 * Holds at most [cap] photos; at the cap, confirming another drops the photo confirmed longest ago.
 */
class FoodMemory(private val file: File, private val cap: Int = CAP) {
    class Entry(val photo: String, val label: String, val kcalLow: Int, val kcalHigh: Int, val embedding: FloatArray)

    private var entries: MutableList<Entry>? = null

    /** The stored photos, oldest confirmed first. */
    @Synchronized
    fun entries(): List<Entry> = load().toList()

    @Synchronized
    fun has(photo: String) = load().any { it.photo == photo }

    /** Stores [embedding] as [photo]'s look with the food confirmed for it, replacing what [photo] had. */
    @Synchronized
    fun remember(photo: String, label: String, kcalLow: Int, kcalHigh: Int, embedding: FloatArray) {
        require(embedding.size == Classifier.DIM) { "embedding has ${embedding.size} floats, not ${Classifier.DIM}" }
        val list = load()
        list.removeAll { it.photo == photo }
        list += Entry(photo, label, kcalLow, kcalHigh, embedding)
        while (list.size > cap) list.removeAt(0)
        save(list)
    }

    /** Drops [photos], such as a deleted meal's. */
    @Synchronized
    fun forget(photos: Collection<String>) {
        val list = load()
        if (list.removeAll { it.photo in photos }) save(list)
    }

    /**
     * The food [embedding]'s nearest stored photos agree on: of the [NEIGHBOURS] nearest at cosine [THRESHOLD] or more, at least
     * [AGREE] share a label (case aside). Its kcal and spelling are the nearest such photo's; null when they do not agree.
     */
    fun suggest(embedding: FloatArray): Prediction? {
        val list = entries()
        val near = list.map { it to dot(it.embedding, embedding) }.filter { it.second >= THRESHOLD }.sortedByDescending { it.second }.take(NEIGHBOURS)
        val (key, votes) = near.groupingBy { it.first.label.lowercase() }.eachCount().maxByOrNull { it.value } ?: return null
        if (votes < AGREE) return null
        val (best, score) = near.first { it.first.label.lowercase() == key }
        val times = list.count { it.label.lowercase() == key }
        val kcal = Nutrition.KcalRange(best.kcalLow, best.kcalHigh.coerceAtLeast(best.kcalLow + 1))
        return Prediction(best.label, score, kcal, why = "Logged $times ${if (times == 1) "time" else "times"}")
    }

    /** The stored photos; a file that cannot be read is set aside as `<name>.old`, as the log's is, so the next save starts a new one beside it. */
    private fun load(): MutableList<Entry> = entries ?: runCatching { read() }.getOrElse {
        Log.w(TAG, "food memory unreadable; set aside as ${file.name}.old", it)
        file.renameTo(File(file.parentFile, file.name + ".old"))
        mutableListOf()
    }.also { entries = it }

    private fun read(): MutableList<Entry> {
        if (!file.exists()) return mutableListOf()
        DataInputStream(file.inputStream().buffered()).use { inp ->
            check(inp.readInt() == VERSION) { "unknown food memory version" }
            return MutableList(inp.readInt()) {
                Entry(inp.readUTF(), inp.readUTF(), inp.readInt(), inp.readInt(), FloatArray(Classifier.DIM) { inp.readFloat() })
            }
        }
    }

    private fun save(list: List<Entry>) {
        file.parentFile?.mkdirs()
        val tmp = File(file.path + ".tmp")
        DataOutputStream(tmp.outputStream().buffered()).use { out ->
            out.writeInt(VERSION)
            out.writeInt(list.size)
            for (e in list) {
                out.writeUTF(e.photo)
                out.writeUTF(e.label)
                out.writeInt(e.kcalLow)
                out.writeInt(e.kcalHigh)
                e.embedding.forEach(out::writeFloat)
            }
        }
        check(tmp.renameTo(file)) { "Could not save the food memory" }
    }

    companion object {
        /** About 2 MB: 1000 photos of 512 floats. */
        const val CAP = 1000
        /** All three nearest photos at cosine 0.7 or more must agree: tools/food-eval/memory.py measured the best top-1 with the fewest right guesses pushed out. */
        const val THRESHOLD = 0.7f
        const val NEIGHBOURS = 3
        const val AGREE = 3
        private const val VERSION = 1
        private const val TAG = "FoodMemory"

        private fun dot(a: FloatArray, b: FloatArray): Float {
            var s = 0f
            for (i in a.indices) s += a[i] * b[i]
            return s
        }

        /** [remembered] first, then the classifier's [guesses] without it, [k] in all. */
        fun merge(remembered: Prediction?, guesses: List<Prediction>, k: Int = 3): List<Prediction> =
            if (remembered == null) guesses.take(k)
            else (listOf(remembered) + guesses.filterNot { it.label.equals(remembered.label, ignoreCase = true) }).take(k)
    }
}
