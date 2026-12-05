package dev.gzclp.tracker.ui

import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.ui.Type.tabular
import kotlin.math.abs

/** The point nearest [x] among [count] points placed by [xAt], or null when none is within [reach]. */
fun nearestPoint(x: Float, count: Int, reach: Float = Float.POSITIVE_INFINITY, xAt: (Int) -> Float): Int? =
    (0 until count).minByOrNull { abs(xAt(it) - x) }?.takeIf { abs(xAt(it) - x) <= reach }

/** The pick one point on from [i] in direction [by], held at the ends; from no pick, the first point forward or the last back. */
fun stepPick(i: Int?, count: Int, by: Int): Int = if (i == null || i >= count) (if (by > 0) 0 else count - 1) else (i + by).coerceIn(0, count - 1)

/**
 * Touch for every chart, writing the picked point's index to [pick]. A tap pins the nearest point; tapping it
 * again or empty plot clears it. A sideways drag scrubs with a haptic tick at each new point and clears on
 * release; a vertical drag is left to the page's scroll. [xAt] places point i for a chart [width] px wide.
 * [describe] sums the chart up for screen readers, whose Next point and Previous point actions step the pick, and [read] is the picked point's value.
 */
fun Modifier.chartPick(
    pick: MutableState<Int?>,
    count: Int,
    describe: String,
    read: (Int) -> String,
    xAt: Density.(i: Int, width: Float) -> Float,
): Modifier = composed {
    val haptic = LocalHapticFeedback.current
    val place by rememberUpdatedState(xAt)
    semantics {
        contentDescription = describe
        pick.value?.takeIf { it < count }?.let { stateDescription = read(it) }
        if (count > 0) customActions = listOf(
            CustomAccessibilityAction("Next point") { pick.value = stepPick(pick.value, count, 1); true },
            CustomAccessibilityAction("Previous point") { pick.value = stepPick(pick.value, count, -1); true },
        )
    }.pointerInput(count) {
        detectTapGestures { o ->
            val i = nearestPoint(o.x, count, 24.dp.toPx()) { place(it, size.width.toFloat()) }
            pick.value = if (i == pick.value) null else i
            if (i != null) haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
        }
    }.pointerInput(count) {
        fun scrub(x: Float) {
            val i = nearestPoint(x, count) { place(it, size.width.toFloat()) }
            if (i != pick.value) {
                pick.value = i
                haptic.performHapticFeedback(HapticFeedbackType.SegmentFrequentTick)
            }
        }
        detectHorizontalDragGestures(
            onDragStart = { scrub(it.x) },
            onDragEnd = { pick.value = null },
            onDragCancel = { pick.value = null },
        ) { change, _ ->
            change.consume()
            scrub(change.position.x)
        }
    }
}

/** The band above a chart's plot that holds the picked point's readout, so the readout never covers the data. */
val READOUT_BAND = 44.dp

/**
 * The picked point's readout in [READOUT_BAND]: [title] and any [note] in a caption, then each value in the text color after a dot in
 * its series' color, centered on [x] and kept inside the chart.
 */
fun DrawScope.callout(tm: TextMeasurer, p: Palette, x: Float, title: String, values: List<Pair<String, Color>>, note: String? = null) {
    val head = tm.measure(listOfNotNull(title, note).joinToString(" · "), Type.caption.tabular().copy(color = p.fg2))
    val items = values.map { (text, color) -> tm.measure(text, Type.footnote.tabular().copy(color = p.fg)) to color }
    val r = 3.dp.toPx()
    val toText = r * 2 + 4.dp.toPx()
    val between = 12.dp.toPx()
    val row = items.sumOf { (it.first.size.width + toText).toDouble() }.toFloat() + between * (items.size - 1).coerceAtLeast(0)
    val w = maxOf(head.size.width.toFloat(), row)
    val left = (x - w / 2).coerceIn(0f, (size.width - w).coerceAtLeast(0f))
    drawText(head, topLeft = Offset(left, 0f))
    var at = left
    val y = head.size.height.toFloat()
    items.forEach { (text, color) ->
        drawCircle(color, r, Offset(at + r, y + text.size.height / 2f))
        drawText(text, topLeft = Offset(at + toText, y))
        at += toText + text.size.width + between
    }
}
