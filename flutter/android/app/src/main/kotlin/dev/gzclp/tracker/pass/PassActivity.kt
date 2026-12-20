package dev.gzclp.tracker.pass

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.TypedValue
import android.view.GestureDetector
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction
import android.widget.ImageView
import android.widget.TextView
import dev.gzclp.tracker.R
import dev.gzclp.tracker.Screen
import kotlin.math.abs

/**
 * The gym passes alone, over the lock screen too (ADR 66, ADR 72): a pass's name, the barcode Dart drew for it (ADR 56)
 * and its number, at full brightness, opening on the pass it was sent for, else the one shown last, and swiped to the
 * others. It has nothing to tap and starts nothing, so Back, Home or the screen going off leaves it for the lock screen,
 * or for wherever the phone was, and never for the app.
 */
class PassActivity : Activity() {
    private var passes = emptyList<PassWidgets.Pass>()
    private var at = 0

    private val swipes by lazy {
        GestureDetector(this, object : GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent) = true

            override fun onFling(e1: MotionEvent?, e2: MotionEvent, vx: Float, vy: Float): Boolean {
                if (abs(vx) <= abs(vy)) return false
                return turn(if (vx < 0) 1 else -1)
            }
        })
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Screen.bright(window, true)
        setContentView(R.layout.activity_pass)
        findViewById<View>(R.id.page).accessibilityDelegate = object : View.AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                if (at < passes.size - 1) info.addAction(AccessibilityAction.ACTION_SCROLL_FORWARD)
                if (at > 0) info.addAction(AccessibilityAction.ACTION_SCROLL_BACKWARD)
            }

            override fun performAccessibilityAction(host: View, action: Int, args: Bundle?) = when (action) {
                AccessibilityNodeInfo.ACTION_SCROLL_FORWARD -> turn(1)
                AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD -> turn(-1)
                else -> super.performAccessibilityAction(host, action, args)
            }
        }
        open(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        open(intent)
    }

    override fun onTouchEvent(event: MotionEvent) = swipes.onTouchEvent(event) || super.onTouchEvent(event)

    private fun open(intent: Intent) {
        passes = PassWidgets.passes(this)
        val start = intent.getStringExtra(EXTRA_PASS)?.let { id -> PassWidgets.pass(this, id) } ?: PassWidgets.last(this)
        at = passes.indexOf(start).coerceAtLeast(0)
        show()
    }

    private fun turn(by: Int): Boolean {
        if (at + by !in passes.indices) return false
        at += by
        PassWidgets.shown(this, passes[at])
        show()
        return true
    }

    private fun show() {
        val pass = passes.getOrNull(at)
        findViewById<TextView>(R.id.gym).text = pass?.gym ?: "No gym pass yet. Add it in the app's Account tab."
        findViewById<TextView>(R.id.count).apply {
            visibility = if (passes.size > 1) View.VISIBLE else View.GONE
            text = "${at + 1} of ${passes.size}"
        }
        val plate = findViewById<View>(R.id.plate)
        if (pass == null) return run { plate.visibility = View.GONE }
        val metrics = resources.displayMetrics
        val width = metrics.widthPixels - (2 * (24 + 16) * metrics.density).toInt()
        findViewById<TextView>(R.id.number).apply {
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            text = pass.number
            while (textSize > 10 * metrics.density && paint.measureText(pass.number) > width) {
                setTextSize(TypedValue.COMPLEX_UNIT_PX, textSize - metrics.density)
            }
        }
        val bars = PassWidgets.modules(this, pass)?.let { PassWidgets.paint(it, width, metrics.heightPixels / 2) }
        findViewById<ImageView>(R.id.bars).apply {
            visibility = if (bars == null) View.GONE else View.VISIBLE
            setImageBitmap(bars)
        }
        plate.contentDescription = "${pass.gym} barcode, ${pass.number}"
    }

    companion object {
        const val EXTRA_PASS = "dev.gzclp.tracker.PASS"

        /** Opens [pass], or the pass shown last when null; each pass gets an intent of its own, so widgets never share one. */
        fun open(context: Context, code: Int, pass: PassWidgets.Pass? = null): PendingIntent = PendingIntent.getActivity(
            context,
            code,
            Intent(context, PassActivity::class.java).apply {
                if (pass != null) {
                    putExtra(EXTRA_PASS, pass.id)
                    identifier = "pass:${pass.id}"
                }
            },
            PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
