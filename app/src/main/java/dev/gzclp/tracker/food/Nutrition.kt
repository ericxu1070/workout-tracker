package dev.gzclp.tracker.food

import android.content.Context
import dev.gzclp.tracker.log.FoodEstimate
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Calorie and nutrition mapping for food classification labels.
 *
 * The ranges in assets/food/calories.json are rough per-serving buckets assigned by food category, not
 * values looked up per label. Its keys are the classifier's 312 labels plus the labels of the model before
 * it, so meals logged with an old label still resolve. Only the two lowest buckets (unsweetened coffee,
 * tea and water; plain vegetables) were checked against USDA FoodData Central: tools/food-eval/calories_plain.py.
 * Calorie estimates are always presented as a low–high serving range, never an exact single number.
 */
object Nutrition {

    data class KcalRange(val low: Int, val high: Int) {
        init {
            // Water and black coffee are 0 kcal (USDA), so a range may start at 0.
            require(low >= 0) { "kcal low must not be negative: $low" }
            require(low < high) { "kcal range must be a range (low < high), got $low..$high" }
        }

        val formatted: String get() = "$low–$high kcal"
        override fun toString(): String = formatted
    }

    /** Labels missing from the table share this bucket, the one most labels fell into. */
    val DEFAULT = KcalRange(400, 650)

    @Volatile
    private var table: Map<String, KcalRange>? = null

    private fun load(context: Context): Map<String, KcalRange> = table ?: synchronized(this) {
        table ?: runCatching {
            val root = Json.parseToJsonElement(context.assets.open("food/calories.json").bufferedReader().use { it.readText() }).jsonObject
            root.mapValues { (_, v) -> v.jsonArray.let { KcalRange(it[0].jsonPrimitive.content.toInt(), it[1].jsonPrimitive.content.toInt()) } }
        }.getOrElse { emptyMap() }.also { table = it }
    }

    /** The bucketed range for a classifier [label]; never a single exact number. */
    fun range(label: String, context: Context): KcalRange = load(context)[label] ?: DEFAULT
}
