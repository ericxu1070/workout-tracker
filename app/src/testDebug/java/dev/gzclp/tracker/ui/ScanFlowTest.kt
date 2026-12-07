package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.food.FoodLog
import dev.gzclp.tracker.food.Lookup
import dev.gzclp.tracker.food.Product
import dev.gzclp.tracker.food.ScanResult
import dev.gzclp.tracker.sync.Mirror
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Scan barcode on the Food tab, from the scanner's answer to the day's list, with the scanner and the lookup faked. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ScanFlowTest {
    private val yogurt = Product("0012345678905", "Greek yogurt", "Plain Dairy", 150, "170 g")
    private var scans = 0
    private var next: ScanResult = ScanResult.Code(yogurt.barcode)
    private var answer: () -> Lookup = { Lookup.Found(yogurt) }
    private lateinit var model: AppModel

    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            val app = ApplicationProvider.getApplicationContext<Application>()
            Demo.build(File(app.filesDir, Mirror.NAME))
            AppModel.reset()
            model = AppModel.get(app)
            model.scanner = { _, done -> scans++; done(next) }
            model.lookup = { answer() }
        }

        override fun after() = AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun tap(text: String, last: Boolean = false) =
        rule.onAllNodesWithText(text).let { if (last) it.onLast() else it.onFirst() }.performClick().also { rule.waitForIdle() }
    private fun count(text: String, substring: Boolean = false) = rule.onAllNodesWithText(text, substring).fetchSemanticsNodes().size
    private fun waitFor(text: String, substring: Boolean = false) = rule.waitUntil(5_000) { count(text, substring) > 0 }
    private fun scanned() = FoodLog.scans(model.store.state.value.foodEstimates.values)

    /** Opens the scanner from the Food tab, past the one-time notice. */
    private fun scan() {
        tap("Food")
        tap("Scan barcode")
        tap("Scan barcode", last = true)
    }

    @Test fun aFoundProductIsAddedWithItsServingsAndCanBeRemoved() {
        tap("Food")
        tap("Scan barcode")
        assertEquals("the notice comes before the scanner", 0, scans)
        assertEquals(1, count("nothing else, to Open Food Facts", substring = true))
        tap("Scan barcode", last = true)
        waitFor("Add 150 kcal")
        assertEquals(1, count("Plain Dairy · Open Food Facts"))
        assertEquals(1, count("150 kcal per 170 g"))
        rule.onAllNodes(androidx.compose.ui.test.hasContentDescription("Increase servings")).onFirst().performClick()
        assertEquals(1, rule.onAllNodes(androidx.compose.ui.test.hasContentDescription("Decrease servings")).fetchSemanticsNodes().size)
        rule.waitForIdle()
        tap("Add 225 kcal")

        val (_, est) = scanned().single()
        assertEquals(listOf("Greek yogurt", 225, 225, true, yogurt.barcode, 1.5), listOf(est.label, est.kcalLow, est.kcalHigh, est.confirmed, est.barcode, est.servings))
        assertEquals(1, count("Greek yogurt"))
        assertEquals(1, count("Plain Dairy · 225 kcal", substring = true))

        tap("Greek yogurt")
        tap("Remove food")
        tap("Remove food", last = true)
        assertEquals(0, count("Greek yogurt"))
        assertTrue(scanned().isEmpty())
    }

    @Test fun theNoticeShowsOnlyTheFirstTime() {
        scan()
        waitFor("Add 150 kcal")
        tap("Add 150 kcal")
        tap("Scan barcode")
        assertEquals("straight to the scanner", 2, scans)
        assertEquals(0, count("Before you scan"))
    }

    @Test fun anUnknownBarcodeSaysSoAndOffersAPhotoOrAnotherScan() {
        answer = { Lookup.NotFound }
        scan()
        waitFor("Product not found")
        assertEquals(1, count("Open Food Facts does not know this barcode, so take a photo of the food instead."))
        assertEquals(1, count("Scan again"))
        next = ScanResult.Cancelled
        tap("Scan again")
        assertEquals("a cancelled scan closes the sheet and says nothing", 0, count("Product not found"))
        assertTrue(scanned().isEmpty())
    }

    @Test fun noNetworkAndAScannerThatCannotStartEachSayOneSentence() {
        answer = { Lookup.Offline }
        scan()
        waitFor("No connection")
        assertEquals(1, count("The barcode could not be looked up offline, so scan it again once you are online."))
        next = ScanResult.CannotStart
        tap("Scan again")
        assertEquals(1, count("Scanner unavailable"))
    }

    @Test fun aLookupThatEndsAfterItsSheetClosedIsDropped() {
        val release = CountDownLatch(1)
        val asked = CountDownLatch(1)
        var lookup: Thread? = null
        answer = { lookup = Thread.currentThread(); asked.countDown(); release.await(); Lookup.Found(yogurt) }
        scan()
        waitFor("Looking up barcode")
        tap("Cancel")
        assertTrue(asked.await(5, TimeUnit.SECONDS))
        release.countDown()
        lookup!!.join(5_000)
        assertFalse("the lookup is still running", lookup!!.isAlive)
        rule.waitForIdle()
        assertEquals(0, count("Add 150 kcal"))
    }

    @Test fun twoScansInOneSecondAreTwoEntries() {
        val at = model.now()
        rule.runOnUiThread {
            model.addScanned(yogurt, 1.0, at)
            model.addScanned(yogurt, 2.0, at)
        }
        assertEquals(listOf(150, 300), scanned().map { it.second.kcalLow })
        assertEquals(at.plusSeconds(1), scanned()[1].first)
    }
}
