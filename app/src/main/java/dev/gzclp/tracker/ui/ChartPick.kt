package dev.gzclp.tracker.ui

import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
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

/** One point's readout: its caption ([title] and any note), then its values, each after a dot in its series' color. */
data class ReadoutText(val title: String, val values: List<Pair<String, Color>>, val note: String? = null)

/** A readout laid out for a chart [width] px wide: the caption wrapped to it, then the values in as many rows as they need. */
private class Readout(val head: TextLayoutResult, val rows: List<List<Pair<TextLayoutResult, Color>>>, val width: Float, val height: Float)

private fun Density.layout(tm: TextMeasurer, p: Palette, width: Int, r: ReadoutText): Readout {
    val wide = Constraints(maxWidth = width.coerceAtLeast(1))
    val head = tm.measure(listOfNotNull(r.title, r.note).joinToString(" · "), Type.caption.tabular().copy(color = p.fg2), constraints = wide)
    val dot = 10.dp.toPx()
    val between = 12.dp.toPx()
    val items = r.values.map { (text, color) -> tm.measure(text, Type.footnote.tabular().copy(color = p.fg), constraints = Constraints(maxWidth = (width - dot).toInt().coerceAtLeast(1))) to color }
    val rows = mutableListOf<MutableList<Pair<TextLayoutResult, Color>>>()
    var used = 0f
    items.forEach { item ->
        val w = dot + item.first.size.width
        if (rows.isEmpty() || used + between + w > width) { rows += mutableListOf(item); used = w } else { rows.last() += item; used += between + w }
    }
    val rowWidth = rows.maxOfOrNull { row -> row.sumOf { (dot + it.first.size.width).toDouble() }.toFloat() + between * (row.size - 1) } ?: 0f
    return Readout(head, rows, maxOf(head.size.width.toFloat(), rowWidth), head.size.height + rows.sumOf { row -> row.maxOf { it.first.size.height } }.toFloat())
}

/**
 * The band above a chart's plot that holds the picked point's readout, so the readout never covers the data: as tall as the tallest of
 * [points]' readouts at the reader's font size, wrapped to the chart's [width] px, then 4 dp and half a caption line clear, since the
 * axis and end labels on the plot's top line rise that far above it.
 */
@Composable
fun readoutBand(width: Int, points: List<ReadoutText>): Dp {
    val tm = rememberTextMeasurer()
    val p = LocalPalette.current
    val d = LocalDensity.current
    return remember(width, points, d, p) {
        with(d) { ((points.maxOfOrNull { layout(tm, p, width, it).height } ?: 0f) + tm.measure("0", Type.caption.tabular()).size.height / 2f).toDp() + 4.dp }
    }
}

/** The picked point's readout [r] at the top of the chart, laid out as [readoutBand] measured it, centered on [x] and kept inside the chart. */
fun DrawScope.callout(tm: TextMeasurer, p: Palette, x: Float, r: ReadoutText) {
    val out = layout(tm, p, size.width.toInt(), r)
    val left = (x - out.width / 2).coerceIn(0f, (size.width - out.width).coerceAtLeast(0f))
    drawText(out.head, topLeft = Offset(left, 0f))
    var y = out.head.size.height.toFloat()
    val dot = 3.dp.toPx()
    out.rows.forEach { row ->
        var at = left
        row.forEach { (text, color) ->
            drawCircle(color, dot, Offset(at + dot, y + text.size.height / 2f))
            drawText(text, topLeft = Offset(at + 10.dp.toPx(), y))
            at += 10.dp.toPx() + text.size.width + 12.dp.toPx()
        }
        y += row.maxOf { it.first.size.height }
    }
}
