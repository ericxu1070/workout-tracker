package dev.gzclp.tracker.pass

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.R
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

/**
 * The gym pass on the home screen (ADR 56). The gym, the number and the format are read from the pass file Dart writes
 * (ADR 55); the barcode's modules are the grid Dart hands over for that number (`PassFormat.modules`), painted here at the
 * largest whole number of pixels per module the widget holds, black on white, so no bar is resampled.
 */
object PassWidgets {
    const val CHANNEL = "dev.gzclp.tracker/widgets"
    const val ACTION_OPEN = "dev.gzclp.tracker.OPEN_PASS"
    const val FILE = "repsilon_pass"
    private val FORMATS = setOf("code128", "code39", "ean13", "qr", "pdf417")
    private const val MIN_MODULE_PX = 2

    data class Pass(val gym: String, val number: String, val format: String)

    /** A barcode's modules: `1` for black, row after row; a block's module is [cell] modules high, 0 for a row of bars. */
    data class Modules(val cols: Int, val rows: Int, val cell: Int, val bits: String)

    fun pass(context: Context): Pass? {
        val prefs = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        val gym = prefs.getString("gym", null) ?: return null
        val number = prefs.getString("number", null) ?: return null
        val format = prefs.getString("format", null)?.takeIf { it in FORMATS } ?: return null
        return Pass(gym, number, format)
    }

    private fun file(context: Context) = File(context.filesDir, "pass_modules.json")

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "pass") return result.notImplemented()
        val args = call.arguments as? Map<*, *>
        if (args == null) {
            file(context).delete()
        } else {
            val tmp = File(context.filesDir, "pass_modules.json.tmp")
            tmp.writeText(JSONObject(args).toString())
            tmp.renameTo(file(context))
        }
        update(context)
        result.success(null)
    }

    /** The modules Dart drew for [pass]'s number and format, or null when it has not yet. */
    fun modules(context: Context, pass: Pass): Modules? {
        val json = runCatching { JSONObject(file(context).readText()) }.getOrNull() ?: return null
        if (json.optString("number") != pass.number || json.optString("format") != pass.format) return null
        return runCatching { Modules(json.getInt("cols"), json.getInt("rows"), json.getInt("cell"), json.getString("bits")) }
            .getOrNull()
            ?.takeIf { it.cols > 0 && it.rows > 0 && it.bits.length == it.cols * it.rows }
    }

    fun update(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for ((provider, wide) in listOf(PassWidget::class.java to false, PassBarcodeWidget::class.java to true)) {
            for (id in manager.getAppWidgetIds(ComponentName(context, provider))) {
                manager.updateAppWidget(id, views(context, wide, manager.getAppWidgetOptions(id)))
            }
        }
    }

    fun views(context: Context, wide: Boolean, options: Bundle?): RemoteViews {
        val pass = pass(context)
        val open = Alarms.openApp(context, 20, ACTION_OPEN)
        if (wide && pass != null) {
            val (width, height) = barsArea(context, options)
            val bars = modules(context, pass)?.let { paint(it, width, height) }
            if (bars != null) {
                return RemoteViews(context.packageName, R.layout.widget_pass_wide).apply {
                    setTextViewText(R.id.gym, pass.gym)
                    setImageViewBitmap(R.id.bars, bars)
                    setContentDescription(R.id.bars, "${pass.gym} barcode")
                    setOnClickPendingIntent(android.R.id.background, open)
                }
            }
        }
        return RemoteViews(context.packageName, R.layout.widget_pass).apply {
            if (pass == null) {
                setTextViewText(R.id.title, "Add your gym pass")
                setViewVisibility(R.id.subtitle, View.GONE)
            } else {
                setTextViewText(R.id.title, pass.gym)
                setTextViewText(R.id.subtitle, "Gym pass")
                setViewVisibility(R.id.subtitle, View.VISIBLE)
            }
            setOnClickPendingIntent(android.R.id.background, open)
        }
    }

    /**
     * The pixels `widget_pass_wide` leaves for the bars at the widget's smallest size: its padding, the gym's line and
     * the gap under it taken off, and 8 dp more each way for a launcher that pads the widget.
     */
    fun barsArea(context: Context, options: Bundle?): Pair<Int, Int> {
        val metrics = context.resources.displayMetrics
        fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, metrics)
        val width = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)?.takeIf { it > 0 } ?: 250
        val height = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)?.takeIf { it > 0 } ?: 110
        val line = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 15f, metrics) * 1.4f
        return (dp(width - 2 * 16f - 8f)).toInt() to (dp(height - 2 * 16f - 8f - 8f) - line).toInt()
    }

    /**
     * [modules] at the largest whole number of pixels per module that fits [width] by [height] with its quiet zone (10
     * modules each side of a row of bars, 4 round a block), or null when that is under [MIN_MODULE_PX].
     */
    fun paint(modules: Modules, width: Int, height: Int): Bitmap? {
        val bars = modules.cell == 0
        val quiet = if (bars) 10 else 4
        val across = modules.cols + 2 * quiet
        val down = modules.rows * modules.cell + 2 * quiet
        val px = minOf(width / across, if (bars) Int.MAX_VALUE else height / down)
        if (px < MIN_MODULE_PX || height < MIN_MODULE_PX) return null
        val w = across * px
        val h = if (bars) minOf(height, w / 2) else down * px
        val pixels = IntArray(w * h) { Color.WHITE }
        for (r in 0 until modules.rows) {
            val top = if (bars) 0 else (quiet + r * modules.cell) * px
            val bottom = if (bars) h else top + modules.cell * px
            for (c in 0 until modules.cols) {
                if (modules.bits[r * modules.cols + c] != '1') continue
                val left = (quiet + c) * px
                for (y in top until bottom) pixels.fill(Color.BLACK, y * w + left, y * w + left + px)
            }
        }
        return Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888).copy(Bitmap.Config.RGB_565, false)
    }
}

/** The small gym pass widget: the gym's name; a tap opens the pass full screen, or Add gym pass without one. */
class PassWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        ids.forEach { manager.updateAppWidget(it, PassWidgets.views(context, false, manager.getAppWidgetOptions(it))) }
}

/** The wide gym pass widget: the gym's name over its barcode, drawn for the widget's size. */
class PassBarcodeWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        ids.forEach { manager.updateAppWidget(it, PassWidgets.views(context, true, manager.getAppWidgetOptions(it))) }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        manager.updateAppWidget(id, PassWidgets.views(context, true, options))
}
