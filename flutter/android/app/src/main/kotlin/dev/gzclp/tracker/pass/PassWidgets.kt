package dev.gzclp.tracker.pass

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.os.Bundle
import android.util.TypedValue
import android.widget.RemoteViews
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.R
import dev.gzclp.tracker.quicklog.QuickLog
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * The gym passes on the home screen (ADR 56, ADR 72). The passes are read from the pass file Dart writes (ADR 55, ADR 72);
 * each widget shows the pass picked for it in [PassPickActivity], else the first. A barcode's modules are the grid Dart
 * hands over for its number (`PassFormat.modules`), painted here at the largest whole number of pixels per module the
 * widget holds, black on white, so no bar is resampled.
 */
object PassWidgets {
    const val CHANNEL = "dev.gzclp.tracker/widgets"
    const val ACTION_OPEN = "dev.gzclp.tracker.OPEN_PASS"
    const val FILE = "repsilon_pass"
    const val PICKS = "repsilon_pass_widgets"
    private val FORMATS = setOf("code128", "code39", "ean13", "qr", "pdf417")
    private const val MIN_MODULE_PX = 2

    data class Pass(val id: String, val gym: String, val number: String, val format: String)

    /** A barcode's modules: `1` for black, row after row; a block's module is [cell] modules high, 0 for a row of bars. */
    data class Modules(val cols: Int, val rows: Int, val cell: Int, val bits: String)

    private fun prefs(context: Context) = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    private fun read(o: JSONObject?): Pass? {
        val format = o?.optString("format")?.takeIf { it in FORMATS } ?: return null
        val strings = listOf("id", "gym", "number").map { o.opt(it) as? String ?: return null }
        return Pass(strings[0], strings[1], strings[2], format)
    }

    /**
     * The passes in the user's order: the JSON list `passes`, or, before Dart first writes it, the one pass the strings
     * `gym`, `number` and `format` held, under id `0` as Dart reads it (ADR 72).
     */
    fun passes(context: Context): List<Pass> {
        val prefs = prefs(context)
        val list = prefs.getString("passes", null)
            ?: return listOfNotNull(read(JSONObject().apply {
                put("id", "0")
                for (k in listOf("gym", "number", "format")) put(k, prefs.getString(k, null))
            }))
        val array = runCatching { JSONArray(list) }.getOrNull() ?: return emptyList()
        return (0 until array.length()).mapNotNull { read(array.optJSONObject(it)) }
    }

    /** The pass with [id], else the first; null when there is none. */
    fun pass(context: Context, id: String? = null): Pass? = passes(context).let { all -> all.find { it.id == id } ?: all.firstOrNull() }

    /** The pass shown last, on the lock screen or in the app, else the first. */
    fun last(context: Context): Pass? = pass(context, prefs(context).getString("last", null))

    fun shown(context: Context, pass: Pass) = prefs(context).edit().putString("last", pass.id).apply()

    private fun picks(context: Context) = context.getSharedPreferences(PICKS, Context.MODE_PRIVATE)

    /** The pass widget [widget] shows: the one picked for it, else the first. */
    fun shownOn(context: Context, widget: Int): Pass? = pass(context, picks(context).getString("$widget", null))

    fun pick(context: Context, widget: Int, pass: Pass) = picks(context).edit().putString("$widget", pass.id).commit()

    fun forget(context: Context, widgets: IntArray) =
        picks(context).edit().apply { widgets.forEach { remove("$it") } }.apply()

    private fun file(context: Context) = File(context.filesDir, "pass_modules.json")

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "passes") return result.notImplemented()
        val tmp = File(context.filesDir, "pass_modules.json.tmp")
        tmp.writeText(JSONArray(call.arguments as? List<*> ?: emptyList<Any>()).toString())
        tmp.renameTo(file(context))
        update(context)
        QuickLog.show(context)
        result.success(null)
    }

    /** The modules Dart drew for [pass]'s number and format, or null when it has not yet. */
    fun modules(context: Context, pass: Pass): Modules? {
        val text = runCatching { file(context).readText() }.getOrNull() ?: return null
        val grids = runCatching { if (text.startsWith("[")) JSONArray(text) else JSONArray().put(JSONObject(text)) }.getOrNull()
            ?: return null
        val json = (0 until grids.length()).mapNotNull { grids.optJSONObject(it) }
            .find { it.optString("number") == pass.number && it.optString("format") == pass.format } ?: return null
        return runCatching { Modules(json.getInt("cols"), json.getInt("rows"), json.getInt("cell"), json.getString("bits")) }
            .getOrNull()
            ?.takeIf { it.cols > 0 && it.rows > 0 && it.bits.length == it.cols * it.rows }
    }

    fun update(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for ((provider, wide) in listOf(PassWidget::class.java to false, PassBarcodeWidget::class.java to true)) {
            for (id in manager.getAppWidgetIds(ComponentName(context, provider))) {
                manager.updateAppWidget(id, views(context, wide, manager.getAppWidgetOptions(id), id))
            }
        }
    }

    fun views(context: Context, wide: Boolean, options: Bundle?, widget: Int = AppWidgetManager.INVALID_APPWIDGET_ID): RemoteViews {
        val pass = shownOn(context, widget)
        val open = if (pass != null) PassActivity.open(context, 23, pass) else Alarms.openApp(context, 20, ACTION_OPEN)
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
            setTextViewText(R.id.title, pass?.gym ?: "Add your gym pass")
            setContentDescription(android.R.id.background, pass?.let { "${it.gym} gym pass" } ?: "Add your gym pass")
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

/** The small gym pass widget: its pass's name by a barcode mark; a tap opens that pass full screen, or Add gym pass without one. */
class PassWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        ids.forEach { manager.updateAppWidget(it, PassWidgets.views(context, false, manager.getAppWidgetOptions(it), it)) }

    override fun onDeleted(context: Context, ids: IntArray) = PassWidgets.forget(context, ids)
}

/** The wide gym pass widget: its pass's name over its barcode, drawn for the widget's size. */
class PassBarcodeWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        ids.forEach { manager.updateAppWidget(it, PassWidgets.views(context, true, manager.getAppWidgetOptions(it), it)) }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        manager.updateAppWidget(id, PassWidgets.views(context, true, options, id))

    override fun onDeleted(context: Context, ids: IntArray) = PassWidgets.forget(context, ids)
}
