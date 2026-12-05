package dev.gzclp.tracker.food

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.roundToInt

/** A packaged food found by its barcode: calories for one serving of [serving] (such as "30 g", or "100 g" when no serving is given). */
data class Product(val barcode: String, val name: String, val brand: String?, val kcal: Int, val serving: String)

/** What looking a barcode up came to. */
sealed interface Lookup {
    data class Found(val product: Product) : Lookup
    /** Open Food Facts knows no product with this barcode. */
    data object NotFound : Lookup
    /** The product has no calorie count that makes sense. */
    data object NoCalories : Lookup
    /** No network, or it timed out. */
    data object Offline : Lookup
    /** Any other answer: a server error, or something that is not the JSON asked for. */
    data object Failed : Lookup
}

/**
 * Looks barcodes up on Open Food Facts (ODbL; see NOTICE). Only the barcode's digits leave the phone, under a generic User-Agent.
 * Every field of the answer is checked here, so the rest of the app only sees a [Product] whose numbers make sense.
 */
object OpenFoodFacts {
    private const val FIELDS = "product_name,generic_name,brands,nutriments,serving_size,serving_quantity"
    private const val TIMEOUT_MS = 10_000
    /** No food holds more than about 900 kcal per 100 g (pure fat); more is a typo in the database. */
    private const val MAX_PER_100G = 950.0
    private const val MAX_PER_SERVING = 3000.0
    private const val KJ_PER_KCAL = 4.184
    /** A product's answer is a few kB; one past 1 MB is not what was asked for, and is never read whole. */
    const val MAX_BODY = 1 shl 20

    private val json = Json { ignoreUnknownKeys = true }

    /** A barcode the scanner can read as a product: 8 to 14 digits (EAN-8, UPC-A, EAN-13, GTIN-14). */
    fun valid(barcode: String) = barcode.length in 8..14 && barcode.all { it in '0'..'9' }

    /** Looks [barcode] up, blocking: call it off the main thread. [version] goes into the User-Agent. */
    fun lookup(barcode: String, version: String): Lookup {
        if (!valid(barcode)) return Lookup.NotFound
        return try {
            val c = URL("https://world.openfoodfacts.org/api/v2/product/$barcode.json?fields=$FIELDS").openConnection() as HttpURLConnection
            c.connectTimeout = TIMEOUT_MS
            c.readTimeout = TIMEOUT_MS
            c.setRequestProperty("User-Agent", "Repsilon/$version (Android)")
            c.setRequestProperty("Accept", "application/json")
            try {
                val code = c.responseCode
                answer(code, if (code < 400) c.inputStream else c.errorStream, barcode)
            } finally {
                c.disconnect()
            }
        } catch (e: IOException) {
            Lookup.Offline
        }
    }

    /** What an answer of HTTP [code] with [body] says about [barcode]: a body past [MAX_BODY] bytes is not a product, so it is [Lookup.Failed]. */
    fun answer(code: Int, body: java.io.InputStream?, barcode: String): Lookup {
        val bytes = java.io.ByteArrayOutputStream().also { out ->
            body?.use { s ->
                val buf = ByteArray(8192)
                while (out.size() <= MAX_BODY) out.write(buf, 0, s.read(buf).takeIf { it >= 0 } ?: break)
            }
        }.toByteArray()
        return when {
            code == 404 -> Lookup.NotFound
            code != 200 || bytes.size > MAX_BODY -> Lookup.Failed
            else -> parse(bytes.decodeToString(), barcode)
        }
    }

    /**
     * Reads an Open Food Facts v2 product answer for [barcode]: kcal per serving, else per 100 g times the serving's grams, else per
     * 100 g with "100 g" as the serving; kJ converted. A serving count that disagrees with the 100 g count by over half is dropped as
     * a typo, and so is any count past [MAX_PER_100G] or [MAX_PER_SERVING].
     */
    fun parse(body: String, barcode: String): Lookup {
        val root = runCatching { json.parseToJsonElement(body).jsonObject }.getOrNull() ?: return Lookup.Failed
        if (root.int("status") != 1) return Lookup.NotFound
        val product = root["product"] as? JsonObject ?: return Lookup.NotFound
        val brand = product.text("brands")?.substringBefore(',')?.trim()?.takeIf { it.isNotEmpty() }
        val name = product.text("product_name") ?: product.text("generic_name") ?: brand ?: return Lookup.NotFound
        val n = product["nutriments"] as? JsonObject ?: return Lookup.NoCalories
        val per100 = n.kcal("_100g")?.takeIf { it in 0.0..MAX_PER_100G }
        val grams = product.number("serving_quantity")?.takeIf { it > 0 && it <= 2000 }
        val perServing = n.kcal("_serving")?.takeIf { it in 0.0..MAX_PER_SERVING }
            ?.takeIf { s -> per100 == null || grams == null || kotlin.math.abs(s - per100 * grams / 100) <= maxOf(20.0, s / 2) }
        val serving = product.text("serving_size")
        return when {
            perServing != null -> Lookup.Found(Product(barcode, name, brand, perServing.roundToInt(), serving ?: grams?.let { "${fmt(it)} g" } ?: "1 serving"))
            per100 != null && grams != null && per100 * grams / 100 <= MAX_PER_SERVING ->
                Lookup.Found(Product(barcode, name, brand, (per100 * grams / 100).roundToInt(), serving ?: "${fmt(grams)} g"))
            per100 != null -> Lookup.Found(Product(barcode, name, brand, per100.roundToInt(), "100 g"))
            else -> Lookup.NoCalories
        }
    }

    private fun fmt(g: Double) = if (g == g.roundToInt().toDouble()) "${g.roundToInt()}" else "%.1f".format(java.util.Locale.US, g)

    private fun JsonObject.text(key: String) = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content?.trim()?.takeIf { it.isNotEmpty() }?.take(80)

    private fun JsonObject.number(key: String) = (this[key] as? JsonPrimitive)?.let { it.doubleOrNull ?: it.content.toDoubleOrNull() }?.takeIf { it.isFinite() }

    private fun JsonObject.int(key: String) = (this[key] as? JsonPrimitive)?.intOrNull

    /** kcal from `energy-kcal<suffix>`, else from kJ (`energy-kj<suffix>`, or `energy<suffix>`, which Open Food Facts keeps in kJ). */
    private fun JsonObject.kcal(suffix: String): Double? =
        number("energy-kcal$suffix") ?: (number("energy-kj$suffix") ?: number("energy$suffix"))?.div(KJ_PER_KCAL)
}
