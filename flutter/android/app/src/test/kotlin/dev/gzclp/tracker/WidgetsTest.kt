package dev.gzclp.tracker

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.os.Bundle
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import dev.gzclp.tracker.pass.PassActivity
import dev.gzclp.tracker.pass.PassBarcodeWidget
import dev.gzclp.tracker.pass.PassWidget
import dev.gzclp.tracker.pass.PassWidgets
import dev.gzclp.tracker.quicklog.QuickLog
import dev.gzclp.tracker.quicklog.QuickLogWidget
import dev.gzclp.tracker.remind.Reminders
import dev.gzclp.tracker.remind.WeighInReceiver
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.xmlpull.v1.XmlPullParser
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** A Code 128 pass's modules, as Dart draws them for NB-0420-1337-9001. */
val CODE128 = PassWidgets.Modules(211, 1, 0, "1101000010010111000110100010110001001101110010111011110100100011001100100111011101011110100110111001011101111010011011100100011010001110101111010011011100101110111101101111011011001101100111011010001100011101011")

/** The home-screen widgets and the Quick log notification (ADR 56): each only opens the app, on the sheet it names. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class WidgetsTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val PASS = "PassActivity"
    private val nm get() = context.getSystemService(NotificationManager::class.java)
    private val widgets get() = shadowOf(AppWidgetManager.getInstance(context))
    private val code128 = CODE128
    private val pdf417 = PassWidgets.Modules(103, 13, 2, "1111111101010100011110101001111000101011000110000001100110100010000011110101011110000111111101000101001111111110101010001111101010001100010000111010111110111110001110110101111110101001110011111110100010100111111111010101000111010101111110001010000010111100010101110001111110110101000111110001111111010001010011111111101010100011111010111111010111000110110111001010001100000110010101111001111000111111101000101001111111110101010001101011100001000011110010111001110110111001111100101110101110001100011111110100010100111111111010101000111101011110100001101010111110000011111101001101000111101011110000101111111010001010011111111101010100011010011100111100111000010010011101110101001110000011010011101111000111111101000101001111111110101010001111010010100000011101011001000000111101011100111001010111111001110011111110100010100111111111010101000110100110111111001000110110011110011111101001101000101001100011111001111111010001010011111111101010100010100011101110000110001110110010001100000100001011011010001100011100111111101000101001111111110101010001101001110001000010011111011011110111111011010001101110100111001100011111110100010100111111111010101000101000100011110001110111110001011010110000011011110101000110111110001111111010001010011111111101010100010100000101000000111000111001000101110100011001111010100001100000110111111101000101001")
    private val qr = PassWidgets.Modules(29, 29, 1, "1111111011000010000110111111110000010000000101000001000001101110101001110010110010111011011101011010100110000101110110111010111100010111001011101100000100100110001010010000011111111010101010101010111111100000000010100101110100000000111100101000000111011100111011110110101000010011110111000110101111100000101010000000110010101010001111100101011100010000001111010001111100000110000010100001101110111101000111100011100000101000011101001111000100010001100001011001001001101010111100001001110111010000011001100110110101001011101011111110111001100010001010000111101010010010101010110100010101111011110001001111111000000000010001110000010001111111111110011111001001101011010100000100110000010001000110101011101001001011111011111010010111010100110110111000011001101110101001010000010001001011000001010110011101010111101011111110100010110001101000010")

    private fun savePass(gym: String, number: String, format: String) =
        context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit()
            .putString("gym", gym).putString("number", number).putString("format", format).commit()

    private fun send(vararg grids: Map<String, Any?>) {
        var got: Any? = "none"
        PassWidgets.handle(
            context, MethodCall("passes", grids.toList()),
            object : MethodChannel.Result {
                override fun success(result: Any?) { got = result }
                override fun error(code: String, message: String?, details: Any?) = throw AssertionError(message)
                override fun notImplemented() = throw AssertionError("not implemented")
            },
        )
        assertNull(got)
    }

    private fun savePasses(vararg passes: PassWidgets.Pass) =
        context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit().putString(
            "passes",
            JSONArray(passes.map { JSONObject(mapOf("id" to it.id, "gym" to it.gym, "number" to it.number, "format" to it.format)) }).toString(),
        ).commit()

    private fun openedPass(view: View): String? {
        view.findViewById<View>(android.R.id.background).performClick()
        val intent = shadowOf(RuntimeEnvironment.getApplication()).nextStartedActivity!!
        assertEquals(PassActivity::class.java.name, intent.component!!.className)
        return intent.getStringExtra(PassActivity.EXTRA_PASS)
    }

    private fun modules(number: String, format: String, m: PassWidgets.Modules) =
        mapOf("number" to number, "format" to format, "cols" to m.cols, "rows" to m.rows, "cell" to m.cell, "bits" to m.bits)

    private fun opened(view: View): String? {
        view.findViewById<View>(android.R.id.background).performClick()
        return shadowOf(RuntimeEnvironment.getApplication()).nextStartedActivity?.let {
            if (it.component!!.className == PassActivity::class.java.name) return PASS
            assertEquals(MainActivity::class.java.name, it.component!!.className)
            Alarms.take(Intent(it))
        }
    }

    private fun text(view: View, id: Int) = view.findViewById<TextView>(id).let { if (it.visibility == View.VISIBLE) it.text.toString() else null }

    @Test fun withoutAPassBothPassWidgetsSayAddYourGymPassAndOpenThePass() {
        val small = widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        val wide = widgets.createWidget(PassBarcodeWidget::class.java, R.layout.widget_pass_wide)
        for (id in listOf(small, wide)) {
            val view = widgets.getViewFor(id)
            assertEquals("Add your gym pass", text(view, R.id.title))
            assertEquals(PassWidgets.ACTION_OPEN, opened(view))
        }
    }

    @Test fun thePassWidgetsFollowThePassAsDartChangesIt() {
        val small = widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        val wide = widgets.createWidget(PassBarcodeWidget::class.java, R.layout.widget_pass_wide)
        savePass("Northside Barbell Club", "NB-0420-1337-9001", "code128")
        send(modules("NB-0420-1337-9001", "code128", code128))
        assertEquals("Northside Barbell Club", text(widgets.getViewFor(small), R.id.title))
        assertEquals("Northside Barbell Club gym pass", widgets.getViewFor(small).contentDescription)
        val view = widgets.getViewFor(wide)
        assertEquals("Northside Barbell Club", text(view, R.id.gym))
        assertEquals("Northside Barbell Club barcode", view.findViewById<ImageView>(R.id.bars).contentDescription)
        assertEquals(PASS, opened(view))
        assertEquals(PASS, opened(widgets.getViewFor(small)))

        context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit().clear().commit()
        send()
        assertEquals("Add your gym pass", text(widgets.getViewFor(small), R.id.title))
        assertEquals("Add your gym pass", text(widgets.getViewFor(wide), R.id.title))
        assertEquals("[]", File(context.filesDir, "pass_modules.json").readText())
    }

    @Test fun eachWidgetShowsThePassPickedForItThroughRenamesAndMovesAndOpensThatPassAndWidgetsWithoutAPickShowTheFirst() {
        val (a, b, c) = Triple(
            PassWidgets.Pass("a", "Northside Barbell Club", "NB-0420-1337-9001", "code128"),
            PassWidgets.Pass("b", "Harbor Pool", "https://example.com/pass/0420-1337-9001", "qr"),
            PassWidgets.Pass("c", "Granite Climbing Hall", "GC-7731", "code39"),
        )
        val old = widgets.createWidget(PassBarcodeWidget::class.java, R.layout.widget_pass_wide)
        val small = widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        val wide = widgets.createWidget(PassBarcodeWidget::class.java, R.layout.widget_pass_wide)
        savePasses(a, b, c)
        PassWidgets.pick(context, small, c)
        PassWidgets.pick(context, wide, b)
        send(modules(a.number, a.format, code128), modules(b.number, b.format, qr))
        assertEquals("Northside Barbell Club", text(widgets.getViewFor(old), R.id.gym))
        assertEquals("Granite Climbing Hall", text(widgets.getViewFor(small), R.id.title))
        assertEquals("Harbor Pool", text(widgets.getViewFor(wide), R.id.gym))
        assertEquals(listOf("a", "c", "b"), listOf(old, small, wide).map { openedPass(widgets.getViewFor(it)) })

        savePasses(c.copy(gym = "Granite Hall"), b, a)
        send(modules(a.number, a.format, code128), modules(b.number, b.format, qr))
        assertEquals("Granite Hall", text(widgets.getViewFor(old), R.id.title))
        assertEquals("Granite Hall", text(widgets.getViewFor(small), R.id.title))
        assertEquals("Harbor Pool", text(widgets.getViewFor(wide), R.id.gym))

        savePasses(c, a)
        send(modules(a.number, a.format, code128))
        assertEquals("Granite Climbing Hall", text(widgets.getViewFor(wide), R.id.title))
        assertEquals("c", openedPass(widgets.getViewFor(wide)))

        PassBarcodeWidget().onDeleted(context, intArrayOf(wide))
        assertNull(context.getSharedPreferences(PassWidgets.PICKS, Context.MODE_PRIVATE).getString("$wide", null))
        assertEquals("c", context.getSharedPreferences(PassWidgets.PICKS, Context.MODE_PRIVATE).getString("$small", null))
    }

    @Test fun theSinglePassSavedBeforeThereCouldBeSeveralIsStillReadUntilDartWritesTheList() {
        val wide = widgets.createWidget(PassBarcodeWidget::class.java, R.layout.widget_pass_wide)
        savePass("Northside Barbell Club", "NB-0420-1337-9001", "code128")
        File(context.filesDir, "pass_modules.json").writeText(JSONObject(modules("NB-0420-1337-9001", "code128", code128)).toString())
        PassWidgets.update(context)
        assertEquals(listOf(PassWidgets.Pass("0", "Northside Barbell Club", "NB-0420-1337-9001", "code128")), PassWidgets.passes(context))
        assertEquals("Northside Barbell Club", text(widgets.getViewFor(wide), R.id.gym))
        assertEquals("0", openedPass(widgets.getViewFor(wide)))

        context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit().putString("passes", "[]").commit()
        assertEquals(emptyList<PassWidgets.Pass>(), PassWidgets.passes(context))
        assertNull(PassWidgets.pass(context))
    }

    @Test fun modulesDrawnForAnotherNumberOrAnUnknownFormatAreNotShown() {
        val wide = widgets.createWidget(PassBarcodeWidget::class.java, R.layout.widget_pass_wide)
        savePass("Northside", "NB-0420-1337-9001", "code128")
        send(modules("NB-0420-1337-9000", "code128", code128))
        assertEquals("Northside", text(widgets.getViewFor(wide), R.id.title))
        savePass("Northside", "NB-0420-1337-9001", "aztec")
        send(modules("NB-0420-1337-9001", "aztec", code128))
        assertEquals("Add your gym pass", text(widgets.getViewFor(wide), R.id.title))
    }

    @Test fun barsArePaintedAtTheLargestWholePixelModuleWithTheirQuietZone() {
        for ((m, width, height) in listOf(Triple(code128, 800, 200), Triple(code128, 1000, 600), Triple(qr, 700, 300), Triple(pdf417, 800, 300))) {
            val bars = PassWidgets.paint(m, width, height)!!
            val quiet = if (m.cell == 0) 10 else 4
            val px = bars.width / (m.cols + 2 * quiet)
            val down = m.rows * m.cell + 2 * quiet
            assertEquals(minOf(width / (m.cols + 2 * quiet), if (m.cell == 0) width else height / down), px)
            assertTrue(bars.width <= width && bars.height <= height)
            for (y in 0 until bars.height) {
                for (x in 0 until bars.width) {
                    val c = (x / px) - quiet
                    val dy = (y / px) - quiet
                    val r = if (m.cell == 0) 0 else if (dy < 0) -1 else dy / m.cell
                    val inside = c in 0 until m.cols && r in 0 until m.rows
                    val black = inside && m.bits[r * m.cols + c] == '1'
                    assertEquals("pixel $x, $y", if (black) 0xFF000000.toInt() else 0xFFFFFFFF.toInt(), bars.getPixel(x, y))
                }
            }
        }
        assertNull(PassWidgets.paint(code128, (code128.cols + 20) * 2 - 1, 200))
    }

    @Test fun aWideWidgetTooSmallForTheBarsFallsBackToTheGymName() {
        savePass("Northside", "NB-0420-1337-9001", "code128")
        send(modules("NB-0420-1337-9001", "code128", code128))
        val tiny = Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 120)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
        }
        val view = PassWidgets.views(context, true, tiny).apply(context, FrameLayout(context))
        assertEquals("Northside", text(view, R.id.title))
    }

    @Test fun theQuickLogWidgetOpensLogWeightLogFoodAndACupOfWater() {
        val id = widgets.createWidget(QuickLogWidget::class.java, R.layout.widget_quick_log)
        val view = widgets.getViewFor(id)
        val app = shadowOf(RuntimeEnvironment.getApplication())
        view.findViewById<View>(R.id.log_weight).performClick()
        assertEquals(Reminders.ACTION_LOG, Alarms.take(Intent(app.nextStartedActivity)))
        view.findViewById<View>(R.id.log_food).performClick()
        assertEquals(QuickLog.ACTION_FOOD, Alarms.take(Intent(app.nextStartedActivity)))
        val water = view.findViewById<View>(R.id.log_water)
        assertEquals("Log a cup of water", water.contentDescription)
        water.performClick()
        assertEquals(QuickLog.ACTION_WATER, Alarms.take(Intent(app.nextStartedActivity)))
    }

    private fun tap(flags: Int = 0) = Intent(shadowOf(Alarms.openApp(context, 23, QuickLog.ACTION_WATER)).savedIntent).addFlags(flags)

    @Test fun anotherAppCanNotLogACup() {
        val forged = Intent(context, MainActivity::class.java).setAction(QuickLog.ACTION_WATER)
        Alarms.tapped(context, forged)
        assertNull(Alarms.next())
        Alarms.tapped(context, tap())
        assertEquals(QuickLog.ACTION_WATER, Alarms.next())
    }

    @Test fun eachTapIsHandedOverOnceAndNoneIsLostToTheNext() {
        assertNull(Alarms.next())
        val first = tap()
        Alarms.tapped(context, first)
        Alarms.tapped(context, first)
        Alarms.tapped(context, tap())
        Alarms.tapped(context, Intent(Intent.ACTION_MAIN))
        assertEquals(listOf(QuickLog.ACTION_WATER, QuickLog.ACTION_WATER, null), List(3) { Alarms.next() })
    }

    @Test fun recentsAndARecreatedActivityBringNoOldTapBack() {
        fun started(intent: Intent, saved: Bundle?): String? {
            Robolectric.buildActivity(MainActivity::class.java, intent).also { runCatching { it.create(saved) } }
            return Alarms.next()
        }
        assertEquals(QuickLog.ACTION_WATER, started(tap(), null))
        assertNull(started(tap(), Bundle()))
        assertNull(started(tap(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY), null))
    }

    @Test fun quickLogIsAQuietOngoingNotificationAmongTheAlertingOnesOnTheLockScreenWithThreeActions() {
        context.alarms("syncQuickLog", "on" to true)
        val n = shadowOf(nm).activeNotifications.single()
        assertEquals(Notice.QUICK_LOG.id, n.id)
        assertTrue(n.isOngoing)
        assertEquals("Quick log", n.notification.extras.getString(Notification.EXTRA_TITLE))
        assertNull(n.notification.extras.getCharSequence(Notification.EXTRA_TEXT))
        assertEquals(Notification.VISIBILITY_PUBLIC, n.notification.visibility)
        val channel = nm.getNotificationChannel(QuickLog.CHANNEL)
        assertEquals(NotificationManager.IMPORTANCE_DEFAULT, channel.importance)
        assertEquals(Notification.VISIBILITY_PUBLIC, channel.lockscreenVisibility)
        assertNull(channel.sound)
        assertFalse(channel.shouldVibrate())
        assertFalse(channel.canShowBadge())
        assertTrue(n.notification.flags and Notification.FLAG_ONLY_ALERT_ONCE != 0)
        assertNull(n.notification.group)
        assertEquals(MainActivity::class.java.name, shadowOf(n.notification.contentIntent).savedIntent.component!!.className)
        val actions = n.notification.actions.map { it.title.toString() to shadowOf(it.actionIntent).savedIntent }
        assertEquals(listOf("Log weight", "Log food", "+ cup"), actions.map { it.first })
        assertEquals(listOf(Reminders.ACTION_LOG, QuickLog.ACTION_FOOD, QuickLog.ACTION_WATER), actions.map { Alarms.take(it.second) })
        actions.forEach { assertEquals(MainActivity::class.java.name, it.second.component!!.className) }
    }

    @Test fun withAPassQuickLogsBodyOpensOnlyThePass() {
        savePass("Northside Barbell Club", "NB-0420-1337-9001", "code128")
        context.alarms("syncQuickLog", "on" to true)
        val n = shadowOf(nm).activeNotifications.single().notification
        assertEquals("Tap for your gym pass", n.extras.getCharSequence(Notification.EXTRA_TEXT).toString())
        val body = shadowOf(n.contentIntent)
        assertTrue(body.isActivityIntent)
        assertEquals(PassActivity::class.java.name, body.savedIntent.component!!.className)
        assertNull(body.savedIntent.action)
        assertEquals(listOf("Log weight", "Log food", "+ cup"), n.actions.map { it.title.toString() })
    }

    @Test fun savingOrRemovingThePassRedrawsQuickLog() {
        fun body() = shadowOf(nm).activeNotifications.single().notification.extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
        context.alarms("syncQuickLog", "on" to true)
        savePass("Northside", "NB-0420-1337-9001", "code128")
        send(modules("NB-0420-1337-9001", "code128", code128))
        assertEquals("Tap for your gym pass", body())
        context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit().clear().commit()
        send()
        assertNull(body())
    }

    @Test fun theOldMinimumAndLowImportanceChannelsAreReplaced() {
        nm.createNotificationChannel(NotificationChannel("quick_log", "Quick log", NotificationManager.IMPORTANCE_MIN))
        nm.createNotificationChannel(NotificationChannel("quick_log_low", "Quick log", NotificationManager.IMPORTANCE_LOW))
        context.alarms("syncQuickLog", "on" to true)
        assertNull(nm.getNotificationChannel("quick_log"))
        assertNull(nm.getNotificationChannel("quick_log_low"))
        assertEquals(listOf(QuickLog.CHANNEL), nm.notificationChannels.map { it.id })
        assertEquals(QuickLog.CHANNEL, shadowOf(nm).activeNotifications.single().notification.channelId)
    }

    @Test fun thePassWidgetsCanGoOnTheLockScreenAndTheBarcodeOneShrinksToTwoByTwo() {
        fun attrs(id: Int): Map<String, String> {
            val xml = context.resources.getXml(id)
            while (xml.next() != XmlPullParser.START_TAG) continue
            return (0 until xml.attributeCount).associate { xml.getAttributeName(it) to xml.getAttributeValue(it) }
        }
        for (id in listOf(R.xml.widget_pass, R.xml.widget_pass_wide)) {
            val category = attrs(id).getValue("widgetCategory").removePrefix("0x").toInt(16)
            assertEquals(AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN or AppWidgetProviderInfo.WIDGET_CATEGORY_KEYGUARD, category)
        }
        assertEquals("110.0dip", attrs(R.xml.widget_pass_wide).getValue("minResizeWidth"))
        for (id in listOf(R.xml.widget_pass, R.xml.widget_pass_wide)) {
            assertEquals("dev.gzclp.tracker.pass.PassPickActivity", attrs(id).getValue("configure"))
            assertEquals(AppWidgetProviderInfo.WIDGET_FEATURE_RECONFIGURABLE, attrs(id).getValue("widgetFeatures").removePrefix("0x").toInt(16))
        }
    }

    @Test fun theBarcodeWidgetDrawsAQrCodeAtTwoByTwoAndAFourByTwoBarcode() {
        fun size(w: Int, h: Int) = Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, w)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, h)
        }
        savePass("Northside", "https://example.com/pass/0420-1337-9001", "qr")
        send(modules("https://example.com/pass/0420-1337-9001", "qr", qr))
        val square = PassWidgets.views(context, true, size(130, 130)).apply(context, FrameLayout(context))
        assertEquals("Northside", text(square, R.id.gym))
        savePass("Northside", "NB-0420-1337-9001", "code128")
        send(modules("NB-0420-1337-9001", "code128", code128))
        val wide = PassWidgets.views(context, true, size(280, 130)).apply(context, FrameLayout(context))
        assertEquals("Northside", text(wide, R.id.gym))
        val bars = (wide.findViewById<ImageView>(R.id.bars).drawable as BitmapDrawable).bitmap
        assertTrue(bars.width >= (code128.cols + 20) * 2)
    }

    @Test fun quickLogComesBackAfterARebootAndGoesWhenTurnedOff() {
        context.alarms("syncQuickLog", "on" to true)
        nm.cancelAll()
        WeighInReceiver().onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals(listOf(Notice.QUICK_LOG.id), shadowOf(nm).activeNotifications.map { it.id })
        context.alarms("syncQuickLog", "on" to false)
        assertEquals(0, shadowOf(nm).activeNotifications.size)
        WeighInReceiver().onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals(0, shadowOf(nm).activeNotifications.size)
    }

    @Test fun quickLogPostsNothingWhileNotificationsAreOff() {
        shadowOf(nm).setNotificationsEnabled(false)
        context.alarms("syncQuickLog", "on" to true)
        assertEquals(0, shadowOf(nm).activeNotifications.size)
    }

    @Test fun stills() = shots("light")

    @Test @Config(qualifiers = "night-xxhdpi")
    fun stillsAtNight() = shots("night")

    private fun shots(mode: String) {
        val dir = System.getenv("WIDGET_SHOTS")?.let { File(it, mode) } ?: return
        dir.mkdirs()
        fun shot(name: String, views: android.widget.RemoteViews, wDp: Int, hDp: Int) {
            val d = context.resources.displayMetrics.density
            val view = views.apply(context, FrameLayout(context))
            val (w, h) = (wDp * d).toInt() to (hDp * d).toInt()
            view.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
            view.layout(0, 0, w, h)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            bitmap.eraseColor(0xFF808890.toInt())
            view.draw(Canvas(bitmap))
            File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        fun size(w: Int, h: Int) = Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, w)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, h)
        }
        shot("pass-small-none", PassWidgets.views(context, false, null), 160, 72)
        shot("pass-wide-none", PassWidgets.views(context, true, size(320, 160)), 320, 160)
        shot("quick-log", QuickLog.buttons(context, false), 320, 72)
        shot("quick-log-wide", QuickLog.buttons(context, false), 380, 72)
        savePass("Northside Barbell Club", "NB-0420-1337-9001", "code128")
        send(modules("NB-0420-1337-9001", "code128", code128))
        shot("pass-small", PassWidgets.views(context, false, null), 160, 72)
        shot("pass-wide-code128", PassWidgets.views(context, true, size(320, 160)), 320, 160)
        savePass("Northside Barbell Club", "https://example.com/pass/0420-1337-9001", "qr")
        send(modules("https://example.com/pass/0420-1337-9001", "qr", qr))
        shot("pass-wide-qr", PassWidgets.views(context, true, size(320, 160)), 320, 160)
        shot("pass-wide-qr-2x2", PassWidgets.views(context, true, size(130, 130)), 130, 130)
        savePass("Northside Barbell Club", "NB|0420|1337|9001|2030-12-31", "pdf417")
        send(modules("NB|0420|1337|9001|2030-12-31", "pdf417", pdf417))
        shot("pass-wide-pdf417", PassWidgets.views(context, true, size(320, 160)), 320, 160)
        shot("pass-wide-pdf417-min", PassWidgets.views(context, true, size(250, 110)), 250, 110)
        shot("pass-small-min", PassWidgets.views(context, false, null), 110, 40)
        shot("quick-log-min", QuickLog.buttons(context, true), 250, 40)
        for (scale in listOf(1.3f, 2f)) {
            RuntimeEnvironment.setFontScale(scale)
            val tag = "text-${(scale * 100).toInt()}"
            shot("pass-small-$tag", PassWidgets.views(context, false, null), 160, 72)
            shot("pass-wide-pdf417-$tag", PassWidgets.views(context, true, size(320, 160)), 320, 160)
            shot("quick-log-$tag", QuickLog.buttons(context, false), 320, 72)
            shot("quick-log-min-$tag", QuickLog.buttons(context, true), 250, 40)
        }
        RuntimeEnvironment.setFontScale(1f)
    }
}
