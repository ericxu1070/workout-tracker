package dev.gzclp.tracker.pass

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.LinearLayout
import android.widget.TextView
import dev.gzclp.tracker.R

/**
 * Picks the pass a gym pass widget shows (ADR 72), when the widget is placed and from the launcher's widget settings. With
 * one pass or none there is nothing to pick: the widget shows the first pass, and this closes at once.
 */
class PassPickActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val widget = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        setResult(RESULT_CANCELED, done(widget))
        if (widget == AppWidgetManager.INVALID_APPWIDGET_ID) return finish()
        val passes = PassWidgets.passes(this)
        if (passes.size < 2) return pick(widget, passes.firstOrNull())
        setContentView(R.layout.activity_pass_pick)
        val list = findViewById<LinearLayout>(R.id.list)
        val showing = PassWidgets.shownOn(this, widget)
        for (pass in passes) {
            val row = layoutInflater.inflate(R.layout.pass_pick_row, list, false)
            row.findViewById<TextView>(R.id.gym).text = pass.gym
            row.findViewById<View>(R.id.now).visibility = if (pass == showing) View.VISIBLE else View.GONE
            row.setOnClickListener { pick(widget, pass) }
            list.addView(row)
        }
    }

    private fun done(widget: Int) = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget)

    private fun pick(widget: Int, pass: PassWidgets.Pass?) {
        if (pass != null) PassWidgets.pick(this, widget, pass)
        PassWidgets.update(this)
        setResult(RESULT_OK, done(widget))
        finish()
    }
}
