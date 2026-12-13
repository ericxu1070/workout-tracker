package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.food.Classifier
import dev.gzclp.tracker.food.FoodMemory
import dev.gzclp.tracker.food.Nutrition
import dev.gzclp.tracker.food.Prediction
import kotlinx.serialization.json.JsonElement
import java.io.File
import java.nio.file.Files
import java.util.Base64
import java.util.Random
import kotlin.math.cos
import kotlin.math.sin

/**
 * `food-memory.bin` as [FoodMemory] writes and reads it, and its suggestions, for the Flutter carry-over. An embedding is written
 * sparse: `{index: float bits}`, every other float 0.
 */
object FoodMemoryCases {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf("food_memory" to { writes() + reads() + suggestions() })

    private fun dir(): File = Files.createTempDirectory("memory").toFile()

    private fun emb(vararg pairs: Pair<Int, Float>): FloatArray = FloatArray(Classifier.DIM).also { v -> pairs.forEach { (i, x) -> v[i] = x } }

    private fun sparse(v: FloatArray): Map<String, Int> = v.withIndex().filter { it.value.toRawBits() != 0 }.associate { "${it.index}" to it.value.toRawBits() }

    private fun entries(m: FoodMemory) = m.entries().map { mapOf("photo" to it.photo, "label" to it.label, "low" to it.kcalLow, "high" to it.kcalHigh, "embedding" to sparse(it.embedding)) }

    private fun remember(photo: String, label: String, low: Int, high: Int, v: FloatArray) =
        mapOf("op" to "remember", "photo" to photo, "label" to label, "low" to low, "high" to high, "embedding" to sparse(v))

    private fun writes(): List<JsonElement> {
        val odd = emb(0 to Float.NaN, 1 to -0f, 2 to Float.POSITIVE_INFINITY, 3 to Float.NEGATIVE_INFINITY, 4 to Float.MIN_VALUE, 5 to Float.MAX_VALUE, 511 to 0.1f)
        val runs = listOf(
            1000 to listOf(remember("20261110T123005-0800.jpg", "Pho", 400, 600, emb(0 to 1f))),
            1000 to listOf(
                remember("a.jpg", "Mom's fried rice", 500, 700, emb(0 to 0.6f, 1 to 0.8f)),
                remember("b.jpg", "Crème brûlée", 300, 450, odd),
                remember("c.jpg", "\u0000nul and 🍜 ramen", -5, Int.MAX_VALUE, emb(7 to -1f)),
                remember("d.jpg", "", 0, 0, emb()),
                remember("\uDC00lone.jpg", "\uD800", Int.MIN_VALUE, 1, emb(2 to 0.5f)),
            ),
            1000 to listOf(
                remember("a.jpg", "Pho", 400, 600, emb(0 to 1f)),
                remember("b.jpg", "Pho", 400, 600, emb(1 to 1f)),
                remember("a.jpg", "Ramen", 500, 700, emb(2 to 1f)),
                mapOf("op" to "forget", "photos" to listOf("b.jpg", "zzz.jpg")),
                mapOf("op" to "forget", "photos" to listOf("zzz.jpg")),
            ),
            3 to (0 until 5).map { remember("$it.jpg", "Food $it", 100, 200, emb(it to 1f)) },
            1000 to listOf(remember("long.jpg", "x".repeat(65536), 1, 2, emb(0 to 1f))),
        )
        return runs.map { (cap, ops) ->
            val file = File(dir(), "food-memory.bin")
            val m = FoodMemory(file, cap)
            val out = runCatching {
                ops.forEach { op ->
                    @Suppress("UNCHECKED_CAST")
                    when (op["op"]) {
                        "remember" -> m.remember(op["photo"] as String, op["label"] as String, op["low"] as Int, op["high"] as Int, dense(op["embedding"] as Map<String, Int>))
                        else -> m.forget(op["photos"] as List<String>)
                    }
                }
                mapOf("file" to Base64.getEncoder().encodeToString(file.readBytes()), "entries" to entries(FoodMemory(file)))
            }.getOrElse { "throws" }
            EngineCasesB.j(mapOf("in" to mapOf("kind" to "write", "cap" to cap, "ops" to ops), "out" to out))
        }
    }

    private fun dense(s: Map<String, Int>): FloatArray = FloatArray(Classifier.DIM).also { v -> s.forEach { (i, bits) -> v[i.toInt()] = Float.fromBits(bits) } }

    private fun reads(): List<JsonElement> {
        val good = File(dir(), "food-memory.bin").also {
            FoodMemory(it).apply {
                remember("a.jpg", "Pho", 400, 600, emb(0 to 1f))
                remember("b.jpg", "Bún bò", 450, 650, emb(1 to 1f))
            }
        }.readBytes()
        val header = good.copyOfRange(0, 8)
        fun withName(vararg name: Int) = header + byteArrayOf(0, name.size.toByte()) + name.map { it.toByte() }.toByteArray() + good.copyOfRange(15, good.size)
        val files = listOf(
            good, good + byteArrayOf(1, 2, 3), byteArrayOf(), byteArrayOf(0, 0, 0, 2, 0, 0, 0, 0), byteArrayOf(0, 0, 0, 1, 0, 0, 0, 0),
            byteArrayOf(0, 0, 0, 1, -1, -1, -1, -1), good.copyOfRange(0, good.size - 1), byteArrayOf(0, 0, 0, 1, 0, 0, 0, 1),
            withName(0x61, 0x2e, 0x6a, 0x70, 0x67), withName(0xc0, 0x80, 0x2e, 0x6a, 0x70), withName(0xed, 0xa0, 0x80, 0x6a, 0x70),
            withName(0xe0, 0x80, 0x80, 0x6a, 0x70), withName(0x61, 0x80, 0x2e, 0x6a, 0x70), withName(0x61, 0xf0, 0x2e, 0x6a, 0x70),
            withName(0x61, 0x2e, 0x6a, 0x70, 0xc3), withName(0x61, 0x2e, 0x6a, 0xe2, 0x82), withName(0x61, 0xc3, 0x28, 0x6a, 0x70),
            withName(0x61, 0xe2, 0x82, 0x28, 0x70), withName(0x61, 0xb0, 0x2e, 0x6a, 0x70),
        )
        return files.map { bytes ->
            val file = File(dir(), "food-memory.bin").apply { writeBytes(bytes) }
            val list = FoodMemory(file).entries()
            val old = File(file.path + ".old")
            EngineCasesB.j(
                mapOf(
                    "in" to mapOf("kind" to "read", "file" to Base64.getEncoder().encodeToString(bytes)),
                    "out" to mapOf("entries" to list.map { mapOf("photo" to it.photo, "label" to it.label, "low" to it.kcalLow, "high" to it.kcalHigh, "embedding" to sparse(it.embedding)) }, "setAside" to old.exists(), "fileLeft" to file.exists()),
                ),
            )
        }
    }

    private val model = listOf(
        Prediction("Chicken rice bowl", 0.4f, Nutrition.KcalRange(550, 750)),
        Prediction("Burrito bowl", 0.3f, Nutrition.KcalRange(650, 900)),
        Prediction("Poke bowl", 0.2f, Nutrition.KcalRange(450, 650)),
    )

    private fun suggestions(): List<JsonElement> {
        val r = Random(5)
        val labels = listOf("Pho", "pho", "PHO", "Burrito bowl", "burrito BOWL", "Ramen", "İskender", "i̇skender", "Straße", "STRASSE", "Mom's fried rice")
        val cases = mutableListOf<Pair<List<Map<String, Any?>>, FloatArray>>()
        repeat(60) {
            val n = 1 + r.nextInt(7)
            val pool = List(2) { labels[r.nextInt(labels.size)] }
            val query = FloatArray(Classifier.DIM).also { v -> repeat(4) { v[it] = r.nextGaussian().toFloat() } }.let(::unit)
            val list = List(n) { i ->
                val near = FloatArray(Classifier.DIM) { j -> if (j < 4) query[j] + (r.nextGaussian() * 0.35 * r.nextDouble()).toFloat() else 0f }.let(::unit)
                remember("$i.jpg", pool[r.nextInt(pool.size)], r.nextInt(900), r.nextInt(900), near)
            }
            cases += list to query
        }
        for (ulps in -2..2) {
            var c = 0.7f
            repeat(kotlin.math.abs(ulps)) { c = Math.nextAfter(c, if (ulps < 0) -1.0 else 1.0) }
            val list = List(3) { i -> remember("$i.jpg", "Edge", 100, 200, emb(0 to c, i + 1 to sin(kotlin.math.acos(c.toDouble())).toFloat())) }
            cases += list to emb(0 to 1f)
        }
        cases += List(3) { i -> remember("$i.jpg", "Tie ${i % 2}", 100, 100, emb(0 to cos(0.1 * i).toFloat(), 1 to sin(0.1 * i).toFloat())) } to emb(0 to 1f)
        cases += List(3) { i -> remember("$i.jpg", "Same", 100, 100, emb(0 to 1f)) } to emb(0 to 1f)
        cases += List(3) { i -> remember("$i.jpg", "Bad", -1, 5, emb(0 to 1f)) } to emb(0 to 1f)
        cases += List(4) { i -> remember("$i.jpg", "Burrito Bowl", Int.MAX_VALUE, 0, emb(0 to 1f)) } to emb(0 to 1f)
        cases += List(3) { i -> remember("$i.jpg", "burrito BOWL", 650, 900, emb(0 to 1f)) } to emb(0 to 1f)
        return cases.map { (list, query) ->
            val m = FoodMemory(File(dir(), "food-memory.bin"))
            @Suppress("UNCHECKED_CAST")
            list.forEach { m.remember(it["photo"] as String, it["label"] as String, it["low"] as Int, it["high"] as Int, dense(it["embedding"] as Map<String, Int>)) }
            val out = runCatching {
                val s = m.suggest(query)
                mapOf(
                    "suggest" to s?.let { mapOf("label" to it.label, "score" to it.score, "low" to it.kcalRange.low, "high" to it.kcalRange.high, "why" to it.why) },
                    "merged" to FoodMemory.merge(s, model).map { it.label },
                    "merged1" to FoodMemory.merge(s, model, 1).map { it.label },
                )
            }.getOrElse { "throws" }
            EngineCasesB.j(mapOf("in" to mapOf("kind" to "suggest", "entries" to list, "query" to sparse(query)), "out" to out))
        }
    }

    private fun unit(v: FloatArray): FloatArray {
        val norm = kotlin.math.sqrt(v.sumOf { (it * it).toDouble() }).toFloat()
        return FloatArray(v.size) { v[it] / norm }
    }
}
