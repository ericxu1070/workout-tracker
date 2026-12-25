package dev.gzclp.tracker

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.TextView
import dev.gzclp.tracker.pass.PassActivity
import dev.gzclp.tracker.pass.PassBarcodeWidget
import dev.gzclp.tracker.pass.PassPickActivity
import dev.gzclp.tracker.pass.PassWidget
import dev.gzclp.tracker.pass.PassWidgets
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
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
import java.io.File

/** Picking the pass a gym pass widget shows (ADR 72): placed or reconfigured, each widget keeps its own pass. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PassPickActivityTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val widgets get() = shadowOf(AppWidgetManager.getInstance(context))
    private val passes = listOf(
        PassWidgets.Pass("a", "Northside Barbell Club", "NB-0420-1337-9001", "code128"),
        PassWidgets.Pass("b", "Harbor Pool", "HP-7731", "code128"),
        PassWidgets.Pass("c", "Granite Climbing Hall", "GC-1337", "code39"),
    )

    private fun save(vararg passes: PassWidgets.Pass) = context.getSharedPreferences("repsilon_pass", Context.MODE_PRIVATE).edit()
        .putString("passes", JSONArray(passes.map { JSONObject(mapOf("id" to it.id, "gym" to it.gym, "number" to it.number, "format" to it.format)) }).toString())
        .commit()

    private fun pick(widget: Int?) = Robolectric.buildActivity(
        PassPickActivity::class.java,
        Intent(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE).apply { if (widget != null) putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget) },
    ).setup().get()

    private fun rows(activity: Activity): List<View> =
        activity.findViewById<LinearLayout>(R.id.list).let { list -> (0 until list.childCount).map { list.getChildAt(it) } }

    private fun result(activity: Activity) = shadowOf(activity).let {
        it.resultCode to it.resultIntent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
    }

    private fun shows(widget: Int) = widgets.getViewFor(widget).let { view ->
        listOf(R.id.gym, R.id.title).firstNotNullOfOrNull { id -> view.findViewById<TextView>(id)?.takeIf { it.visibility == View.VISIBLE }?.text?.toString() }
    }

    @Test fun placingAWidgetListsEveryPassAndThePickedOneIsTheOneItShowsAndOpens() {
        save(*passes.toTypedArray())
        val widget = widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        val activity = pick(widget)
        assertEquals(Activity.RESULT_CANCELED to widget, result(activity))
        assertEquals(passes.map { it.gym }, rows(activity).map { it.findViewById<TextView>(R.id.gym).text.toString() })
        assertEquals(listOf(View.VISIBLE, View.GONE, View.GONE), rows(activity).map { it.findViewById<View>(R.id.now).visibility })
        assertTrue(rows(activity).all { it.isClickable })

        rows(activity)[2].performClick()
        assertTrue(activity.isFinishing)
        assertEquals(Activity.RESULT_OK to widget, result(activity))
        assertEquals("Granite Climbing Hall", shows(widget))
        widgets.getViewFor(widget).findViewById<View>(android.R.id.background).performClick()
        val opened = shadowOf(RuntimeEnvironment.getApplication()).nextStartedActivity
        assertEquals(PassActivity::class.java.name, opened.component!!.className)
        assertEquals("c", opened.getStringExtra(PassActivity.EXTRA_PASS))
    }

    @Test fun reconfiguringMarksThePassShownNowAndChangesOnlyThatWidget() {
        save(*passes.toTypedArray())
        val (one, two) = widgets.createWidget(PassBarcodeWidget::class.java, R.layout.widget_pass_wide) to
            widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        PassWidgets.pick(context, one, passes[1])
        PassWidgets.pick(context, two, passes[1])
        PassWidgets.update(context)
        val activity = pick(one)
        assertEquals(listOf(View.GONE, View.VISIBLE, View.GONE), rows(activity).map { it.findViewById<View>(R.id.now).visibility })
        rows(activity)[0].performClick()
        assertEquals("Northside Barbell Club", shows(one))
        assertEquals("Harbor Pool", shows(two))
    }

    @Test fun withOnePassOrNoneThereIsNothingToPickAndTheWidgetIsPlacedAtOnce() {
        val none = widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        val empty = pick(none)
        assertTrue(empty.isFinishing)
        assertEquals(Activity.RESULT_OK to none, result(empty))
        assertEquals("Add your gym pass", shows(none))

        save(passes[1])
        val widget = widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        val one = pick(widget)
        assertTrue(one.isFinishing)
        assertEquals(Activity.RESULT_OK to widget, result(one))
        save(passes[0], passes[1])
        PassWidgets.update(context)
        assertEquals("Harbor Pool", shows(widget))
        assertEquals("Northside Barbell Club", shows(none))
    }

    @Test fun withoutAWidgetIdItCancels() {
        save(*passes.toTypedArray())
        val activity = pick(null)
        assertTrue(activity.isFinishing)
        assertEquals(Activity.RESULT_CANCELED, shadowOf(activity).resultCode)
        assertNull(context.getSharedPreferences(PassWidgets.PICKS, Context.MODE_PRIVATE).all.values.firstOrNull())
    }

    @Test fun stills() = shots("light")

    @Test @Config(qualifiers = "night-xxhdpi")
    fun stillsAtNight() = shots("night")

    private fun shots(mode: String) {
        val dir = System.getenv("WIDGET_SHOTS")?.let { File(it, mode) } ?: return
        dir.mkdirs()
        save(*passes.toTypedArray())
        val widget = widgets.createWidget(PassWidget::class.java, R.layout.widget_pass)
        for ((name, w, scale) in listOf(Triple("pass-pick-360", 360, 1f), Triple("pass-pick-320-200", 320, 2f))) {
            RuntimeEnvironment.setFontScale(scale)
            val d = context.resources.displayMetrics.density
            val root = pick(widget).window.decorView
            val (pw, ph) = (w * d).toInt() to (2 * w * d).toInt()
            root.measure(View.MeasureSpec.makeMeasureSpec(pw, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(ph, View.MeasureSpec.EXACTLY))
            root.layout(0, 0, pw, ph)
            val bitmap = Bitmap.createBitmap(pw, ph, Bitmap.Config.ARGB_8888)
            root.draw(Canvas(bitmap))
            File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        RuntimeEnvironment.setFontScale(1f)
    }
}
