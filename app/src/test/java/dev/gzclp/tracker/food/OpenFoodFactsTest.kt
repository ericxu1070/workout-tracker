package dev.gzclp.tracker.food

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What a scan shows for each kind of answer Open Food Facts gives, including the broken ones. */
class OpenFoodFactsTest {
    private val code = "3017620422003"

    private fun answer(product: String, status: Int = 1) = """{"code":"$code","status":$status,"product":$product}"""
    private fun found(body: String) = (OpenFoodFacts.parse(body, code) as Lookup.Found).product

    @Test fun aServingCountIsUsedAsItIs() {
        val p = found(answer("""{"product_name":"Hazelnut spread","brands":"Nutella, Ferrero","serving_size":"15 g","serving_quantity":15,"nutriments":{"energy-kcal_100g":539,"energy-kcal_serving":80.9}}"""))
        assertEquals(Product(code, "Hazelnut spread", "Nutella", 81, "15 g"), p)
    }

    @Test fun per100gTimesTheServingWhenTheServingHasNoCount() {
        val p = found(answer("""{"product_name":"Oats","serving_quantity":"40","nutriments":{"energy-kcal_100g":375}}"""))
        assertEquals(150, p.kcal)
        assertEquals("40 g", p.serving)
    }

    @Test fun per100gWithNoServingSizeIsA100gServing() {
        val p = found(answer("""{"product_name":"Rice","nutriments":{"energy-kcal_100g":360}}"""))
        assertEquals(360, p.kcal)
        assertEquals("100 g", p.serving)
    }

    @Test fun kilojoulesBecomeKilocalories() {
        assertEquals(100, found(answer("""{"product_name":"Juice","nutriments":{"energy-kj_100g":418.4}}""")).kcal)
        assertEquals(50, found(answer("""{"product_name":"Juice","nutriments":{"energy_100g":209.2}}""")).kcal)
    }

    @Test fun absurdCountsAreDropped() {
        assertEquals(Lookup.NoCalories, OpenFoodFacts.parse(answer("""{"product_name":"Typo","nutriments":{"energy-kcal_100g":53900}}"""), code))
        assertEquals(Lookup.NoCalories, OpenFoodFacts.parse(answer("""{"product_name":"Typo","nutriments":{"energy-kcal_100g":-5}}"""), code))
    }

    @Test fun aServingCountFarFromWhatItsGramsHoldFallsBackToThe100gCount() {
        val p = found(answer("""{"product_name":"Bar","serving_quantity":50,"nutriments":{"energy-kcal_100g":400,"energy-kcal_serving":2000}}"""))
        assertEquals(200, p.kcal)
    }

    @Test fun missingFieldsSayWhatIsMissing() {
        assertEquals(Lookup.NoCalories, OpenFoodFacts.parse(answer("""{"product_name":"Mystery"}"""), code))
        assertEquals(Lookup.NoCalories, OpenFoodFacts.parse(answer("""{"product_name":"Mystery","nutriments":{}}"""), code))
        assertEquals(Lookup.NotFound, OpenFoodFacts.parse(answer("""{"nutriments":{"energy-kcal_100g":100}}"""), code))
        assertEquals(Lookup.NotFound, OpenFoodFacts.parse("""{"code":"$code","status":0,"status_verbose":"product not found"}""", code))
        assertEquals("Crisps", found(answer("""{"brands":"Crisps","nutriments":{"energy-kcal_100g":530}}""")).name)
    }

    @Test fun anAnswerThatIsNotJsonFails() {
        assertEquals(Lookup.Failed, OpenFoodFacts.parse("<html>Bad gateway</html>", code))
        assertEquals(Lookup.Failed, OpenFoodFacts.parse("", code))
        assertEquals(Lookup.Failed, OpenFoodFacts.parse("[1,2]", code))
    }

    @Test fun onlyRetailBarcodesAreLookedUp() {
        assertTrue(OpenFoodFacts.valid("12345670"))
        assertTrue(OpenFoodFacts.valid(code))
        assertFalse(OpenFoodFacts.valid("https://example.com"))
        assertFalse(OpenFoodFacts.valid("1234"))
        assertEquals(Lookup.NotFound, OpenFoodFacts.lookup("../../users", "test"))
    }

    @Test fun aUpcECodeIsLookedUpAsItsUpcA() {
        assertEquals("042100005264", Scanner.digits("04252614", upcE = true))
        assertEquals("012300000456", Scanner.upcA("01234536"))
        assertEquals("012340000056", Scanner.upcA("01234546"))
        assertEquals("012345000096", Scanner.upcA("01234596"))
        assertEquals("04252614", Scanner.digits("04252614", upcE = false))
    }

    /** An answer past 1 MB is not a product: it is cut off unread and the scan says the lookup failed. */
    @Test fun anAnswerPastOneMegabyteFails() {
        val ok = answer("""{"product_name":"Rice","nutriments":{"energy-kcal_100g":360}}""")
        assertEquals(360, (OpenFoodFacts.answer(200, ok.byteInputStream(), code) as Lookup.Found).product.kcal)
        var read = 0L
        val endless = object : java.io.InputStream() {
            override fun read(): Int = 'x'.code.also { read++ }
        }
        assertEquals(Lookup.Failed, OpenFoodFacts.answer(200, endless, code))
        assertTrue("stopped soon past the cap, read $read", read <= OpenFoodFacts.MAX_BODY + 8192)
        assertEquals(Lookup.NotFound, OpenFoodFacts.answer(404, null, code))
    }
}
