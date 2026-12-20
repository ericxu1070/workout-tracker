package dev.gzclp.tracker

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager.LayoutParams
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.ImageView
import android.widget.TextView
import dev.gzclp.tracker.pass.PassActivity
import dev.gzclp.tracker.pass.PassWidgets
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
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** The gym pass over the lock screen (ADR 66): only the pass shows, nothing on it can be tapped, and leaving it opens nothing. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PassActivityTest {
    private val context: Context = RuntimeEnvironment.getApplication()

    private companion object {
        const val SHOW_FOR_ALL_USERS = 0x400
        const val SHOW_WHEN_LOCKED = 0x800000
        const val TURN_SCREEN_ON = 0x1000000
    }
    private val qr = PassWidgets.Modules(21, 21, 1, (0 until 441).joinToString("") { if (it % 3 == 0) "1" else "0" })

    private fun info(activity: Class<*>): ActivityInfo =
        context.packageManager.getActivityInfo(ComponentName(context, activity), PackageManager.GET_META_DATA)

    private fun savePass(number: String, format: String) =
        context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit()
            .putString("gym", "Northside Barbell Club").putString("number", number).putString("format", format).commit()

    private fun sendModules(number: String, format: String, m: PassWidgets.Modules) = PassWidgets.handle(
        context,
        MethodCall("passes", listOf(mapOf("number" to number, "format" to format, "cols" to m.cols, "rows" to m.rows, "cell" to m.cell, "bits" to m.bits))),
        object : MethodChannel.Result {
            override fun success(result: Any?) {}
            override fun error(code: String, message: String?, details: Any?) = throw AssertionError(message)
            override fun notImplemented() = throw AssertionError("not implemented")
        },
    )

    private val passes = listOf(
        PassWidgets.Pass("a", "Northside Barbell Club", "https://example.com/pass/0420", "qr"),
        PassWidgets.Pass("b", "Harbor Pool", "HP-7731", "code128"),
        PassWidgets.Pass("c", "Granite Climbing Hall", "GC-1337", "code39"),
    )

    private fun savePasses(last: String?, passes: List<PassWidgets.Pass> = this.passes) = context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit()
        .putString("passes", JSONArray(passes.map { JSONObject(mapOf("id" to it.id, "gym" to it.gym, "number" to it.number, "format" to it.format)) }).toString())
        .putString("last", last)
        .commit()

    private fun swipe(activity: PassActivity, dx: Float) {
        val t = SystemClock.uptimeMillis()
        val (x, y) = 540f to 1200f
        val events = listOf(
            MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, x, y, 0),
            MotionEvent.obtain(t, t + 16, MotionEvent.ACTION_MOVE, x + dx / 3, y, 0),
            MotionEvent.obtain(t, t + 32, MotionEvent.ACTION_MOVE, x + 2 * dx / 3, y, 0),
            MotionEvent.obtain(t, t + 48, MotionEvent.ACTION_UP, x + dx, y, 0),
        )
        for (e in events) activity.dispatchTouchEvent(e)
    }

    private fun showing(activity: PassActivity) =
        activity.findViewById<TextView>(R.id.gym).text.toString() to activity.findViewById<TextView>(R.id.count).text.toString()

    private fun views(root: View): List<View> =
        listOf(root) + if (root is ViewGroup) (0 until root.childCount).flatMap { views(root.getChildAt(it)) } else emptyList()

    @Test fun onlyThePassActivityShowsOverTheLockScreenAndNoOtherAppCanStartIt() {
        val pass = info(PassActivity::class.java)
        assertTrue(pass.flags and SHOW_WHEN_LOCKED != 0)
        assertTrue(pass.flags and TURN_SCREEN_ON != 0)
        assertTrue(pass.flags and ActivityInfo.FLAG_NO_HISTORY != 0)
        assertTrue(pass.flags and ActivityInfo.FLAG_EXCLUDE_FROM_RECENTS != 0)
        assertFalse(pass.exported)
        assertTrue(pass.taskAffinity != info(MainActivity::class.java).taskAffinity)
        val activities = context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_ACTIVITIES).activities!!
        assertTrue(activities.any { it.name == MainActivity::class.java.name })
        assertEquals(
            listOf(PassActivity::class.java.name),
            activities.filter { it.flags and (SHOW_WHEN_LOCKED or SHOW_FOR_ALL_USERS) != 0 }.map { it.name },
        )
    }

    @Test fun itShowsTheGymTheBarcodeAndTheNumberBrightWithNothingToTap() {
        savePass("https://example.com/pass/0420", "qr")
        sendModules("https://example.com/pass/0420", "qr", qr)
        val controller = Robolectric.buildActivity(PassActivity::class.java).setup()
        val activity = controller.get()
        val root = activity.window.decorView
        assertEquals("Northside Barbell Club", activity.findViewById<TextView>(R.id.gym).text.toString())
        assertEquals("https://example.com/pass/0420", activity.findViewById<TextView>(R.id.number).text.toString())
        assertEquals(View.GONE, activity.findViewById<View>(R.id.count).visibility)
        val bars = activity.findViewById<ImageView>(R.id.bars)
        assertEquals(View.VISIBLE, bars.visibility)
        assertTrue(bars.drawable.intrinsicWidth >= (21 + 8) * 2)
        assertEquals(LayoutParams.BRIGHTNESS_OVERRIDE_FULL, activity.window.attributes.screenBrightness)
        assertTrue(activity.window.attributes.flags and LayoutParams.FLAG_KEEP_SCREEN_ON != 0)
        assertTrue(views(root).none { it.isClickable || it.isLongClickable || it.hasOnClickListeners() })
        for (v in views(root)) v.performClick()
        assertNull(shadowOf(activity).nextStartedActivity)

        @Suppress("DEPRECATION") activity.onBackPressed()
        assertTrue(activity.isFinishing)
        assertNull(shadowOf(activity).nextStartedActivity)
        assertNull(shadowOf(RuntimeEnvironment.getApplication()).nextStartedActivity)
    }

    @Test fun withSeveralPassesItShowsOnlyThemOpeningOnTheLastShownSwipesBetweenThemAndStillOffersNothingToTap() {
        savePasses(last = "b")
        sendModules("https://example.com/pass/0420", "qr", qr)
        val activity = Robolectric.buildActivity(PassActivity::class.java).setup().get()
        val prefs = context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE)
        assertEquals("Harbor Pool" to "2 of 3", showing(activity))
        assertEquals(View.GONE, activity.findViewById<ImageView>(R.id.bars).visibility)

        swipe(activity, -600f)
        assertEquals("Granite Climbing Hall" to "3 of 3", showing(activity))
        assertEquals("c", prefs.getString("last", null))
        swipe(activity, -600f)
        assertEquals("Granite Climbing Hall" to "3 of 3", showing(activity))
        swipe(activity, 600f)
        swipe(activity, 600f)
        assertEquals("Northside Barbell Club" to "1 of 3", showing(activity))
        assertEquals(View.VISIBLE, activity.findViewById<ImageView>(R.id.bars).visibility)
        assertEquals("a", prefs.getString("last", null))
        swipe(activity, 600f)
        assertEquals("Northside Barbell Club" to "1 of 3", showing(activity))

        val page = activity.findViewById<View>(R.id.page)
        val info = AccessibilityNodeInfo.obtain().also { page.onInitializeAccessibilityNodeInfo(it) }
        assertTrue(info.actionList.contains(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD))
        assertFalse(info.actionList.contains(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD))
        assertTrue(page.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD, null))
        assertEquals("Harbor Pool" to "2 of 3", showing(activity))

        val root = activity.window.decorView
        assertTrue(views(root).none { it.isClickable || it.isLongClickable || it.hasOnClickListeners() })
        for (v in views(root)) v.performClick()
        assertNull(shadowOf(activity).nextStartedActivity)
        assertNull(shadowOf(RuntimeEnvironment.getApplication()).nextStartedActivity)
        @Suppress("DEPRECATION") activity.onBackPressed()
        assertTrue(activity.isFinishing)
        assertNull(shadowOf(activity).nextStartedActivity)
    }

    @Test fun aWidgetOpensItOnItsOwnPassAndALaterWidgetTapTurnsToThatPass() {
        savePasses(last = "a")
        val intent = Intent(context, PassActivity::class.java).putExtra(PassActivity.EXTRA_PASS, "c")
        val controller = Robolectric.buildActivity(PassActivity::class.java, intent).setup()
        assertEquals("Granite Climbing Hall" to "3 of 3", showing(controller.get()))
        controller.newIntent(Intent(context, PassActivity::class.java).putExtra(PassActivity.EXTRA_PASS, "b"))
        assertEquals("Harbor Pool" to "2 of 3", showing(controller.get()))
        controller.newIntent(Intent(context, PassActivity::class.java).putExtra(PassActivity.EXTRA_PASS, "gone"))
        assertEquals("Northside Barbell Club" to "1 of 3", showing(controller.get()))
        val one = PassActivity.open(context, 23, passes[0])
        val two = PassActivity.open(context, 23, passes[1])
        assertFalse(shadowOf(one).savedIntent.filterEquals(shadowOf(two).savedIntent))
    }

    @Test fun withoutAPassItSaysSoAndStillOpensNothing() {
        val activity = Robolectric.buildActivity(PassActivity::class.java).setup().get()
        assertTrue(activity.findViewById<TextView>(R.id.gym).text.startsWith("No gym pass yet"))
        assertEquals(View.GONE, activity.findViewById<View>(R.id.plate).visibility)
        assertTrue(views(activity.window.decorView).none { it.isClickable })
        assertNull(shadowOf(activity).nextStartedActivity)
    }

    @Test fun withoutTheBarcodeGridItShowsTheNumberAlone() {
        savePass("NB-0420-1337-9001", "code128")
        val activity = Robolectric.buildActivity(PassActivity::class.java).setup().get()
        assertEquals(View.GONE, activity.findViewById<ImageView>(R.id.bars).visibility)
        assertEquals("NB-0420-1337-9001", activity.findViewById<TextView>(R.id.number).text.toString())
    }

    @Test fun stills() = shots("light")

    @Test @Config(qualifiers = "night-xxhdpi")
    fun stillsAtNight() = shots("night")

    private fun shots(mode: String) {
        val dir = System.getenv("WIDGET_SHOTS")?.let { File(it, mode) } ?: return
        dir.mkdirs()
        savePass("NB-0420-1337-9001", "code128")
        sendModules("NB-0420-1337-9001", "code128", CODE128)
        for ((name, w, scale) in listOf(Triple("pass-lock-360", 360, 1f), Triple("pass-lock-320-200", 320, 2f), Triple("pass-lock-several-360", 360, 1f), Triple("pass-lock-several-320-200", 320, 2f))) {
            if (name == "pass-lock-several-360") {
                savePasses(last = "a", listOf(passes[0].copy(number = "NB-0420-1337-9001", format = "code128")) + passes.drop(1))
                sendModules("NB-0420-1337-9001", "code128", CODE128)
            }
            val h = 2 * w
            RuntimeEnvironment.setFontScale(scale)
            val d = context.resources.displayMetrics.density
            val root = Robolectric.buildActivity(PassActivity::class.java).setup().get().window.decorView
            val (pw, ph) = (w * d).toInt() to (h * d).toInt()
            root.measure(View.MeasureSpec.makeMeasureSpec(pw, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(ph, View.MeasureSpec.EXACTLY))
            root.layout(0, 0, pw, ph)
            val bitmap = Bitmap.createBitmap(pw, ph, Bitmap.Config.ARGB_8888)
            root.draw(Canvas(bitmap))
            File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        RuntimeEnvironment.setFontScale(1f)
    }
}
