package dev.gzclp.tracker.pass

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import dev.gzclp.tracker.R
import dev.gzclp.tracker.Screen

/**
 * The gym pass alone, over the lock screen too (ADR 66): the gym, the barcode Dart drew for the pass (ADR 56) and the
 * number, at full brightness. It has nothing to tap and starts nothing, so Back, Home or the screen going off leaves it
 * for the lock screen, or for wherever the phone was, and never for the app.
 */
class PassActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Screen.bright(window, true)
        setContentView(R.layout.activity_pass)
        val pass = PassWidgets.pass(this)
        findViewById<TextView>(R.id.gym).text = pass?.gym ?: "No gym pass yet. Add it in the app's Account tab."
        val plate = findViewById<View>(R.id.plate)
        if (pass == null) return run { plate.visibility = View.GONE }
        val metrics = resources.displayMetrics
        val width = metrics.widthPixels - (2 * (24 + 16) * metrics.density).toInt()
        findViewById<TextView>(R.id.number).apply {
            text = pass.number
            while (textSize > 10 * metrics.density && paint.measureText(pass.number) > width) {
                setTextSize(TypedValue.COMPLEX_UNIT_PX, textSize - metrics.density)
            }
        }
        val bars = PassWidgets.modules(this, pass)?.let { PassWidgets.paint(it, width, metrics.heightPixels / 2) }
        findViewById<ImageView>(R.id.bars).apply {
            if (bars == null) visibility = View.GONE else setImageBitmap(bars)
        }
        plate.contentDescription = "${pass.gym} barcode, ${pass.number}"
    }

    companion object {
        fun open(context: Context, code: Int): PendingIntent = PendingIntent.getActivity(
            context, code, Intent(context, PassActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
