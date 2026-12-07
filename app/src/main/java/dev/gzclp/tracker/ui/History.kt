package dev.gzclp.tracker.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.runtime.Composable
import androidx.compose.animation.core.EaseOutQuart
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.runtime.getValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.draw.rotate
import androidx.compose.runtime.key
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.DistanceUnit
import dev.gzclp.tracker.health.HealthRecords
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.reps
import dev.gzclp.tracker.log.short
import dev.gzclp.tracker.log.count
import dev.gzclp.tracker.log.Cardio
import dev.gzclp.tracker.log.dailyBodyWeight
import dev.gzclp.tracker.log.kcalText
import dev.gzclp.tracker.log.Deletion
import dev.gzclp.tracker.log.SessionRecord
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.ui.Type.tabular
import java.time.OffsetDateTime
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.roundToInt

enum class HistoryView { Week, Month, All }

@Composable
fun HistoryScreen(
    state: AppState, view: HistoryView, onView: (HistoryView) -> Unit, onOpen: (String) -> Unit, onCardio: (Cardio) -> Unit,
    today: java.time.LocalDate = java.time.LocalDate.now(),
    deleting: Deletion? = null, onDelete: (Deletion) -> Unit = {},
    week: @Composable ColumnScope.() -> Unit,
) {
    val pager = rememberPages(view.ordinal, HistoryView.entries.size) { onView(HistoryView.entries[it]) }
    // All three kept composed, as the Workout pages are, so a tapped view shows on the next frame instead of composing first.
    Pages(pager, beyond = 2, header = {
        Spacer(Modifier.height(52.dp))
        Txt("History", Type.largeTitle)
        Spacer(Modifier.height(Space.lg))
        Segmented(HistoryView.entries.map { it.name }, view.ordinal, { onView(HistoryView.entries[it]) }, pager = pager)
    }) { page ->
        when (HistoryView.entries[page]) {
            HistoryView.Week -> ScreenFrame { week() }
            HistoryView.Month -> ScreenFrame {
                Spacer(Modifier.height(Space.lg))
                MonthGrid(state, today, java.time.YearMonth.from(today), onOpen, onCardio)
            }
            HistoryView.All -> AllHistory(state, onOpen, onCardio, deleting, onDelete)
        }
    }
}

/**
 * Every finished lift and cardio session, newest first, under the average workout and the last 16 lifts' bars; a row swipes away.
 * A search matches a workout's title or any exercise in it and cardio's name or activity. Rows compose as they scroll into view.
 */
@Composable
private fun AllHistory(state: AppState, onOpen: (String) -> Unit, onCardio: (Cardio) -> Unit, deleting: Deletion?, onDelete: (Deletion) -> Unit) {
    val p = LocalPalette.current
    val done = remember(state.sessions) { state.sessions.filter { it.sets.isNotEmpty() } }
    val cardio = state.cardio.values
    val daily = remember(state.bodyWeights) { state.dailyBodyWeight() }
    val all = remember(done, state.cardio) { (done.map { it.startedAt to it } + cardio.map { it.startedAt to it }).sortedByDescending { it.first }.map { it.second } }
    var query by rememberSaveable { mutableStateOf("") }
    val rows = if (query.isBlank()) all else all.filter { s ->
        if (s is Cardio) matches(query, s.name, s.activity) else (s as SessionRecord).let { w -> matches(query, w.title, "") || w.sets.any { matches(query, state.name(it.exercise), it.exercise) } }
    }
    LazyScreenFrame {
        item(key = "head") { Column {
            if (all.isEmpty()) {
                Spacer(Modifier.height(Space.xxl))
                Txt("No workouts yet", Type.headline)
                Txt("Workouts and cardio show up here once you finish them.", Type.subhead, Modifier.padding(top = Space.xs), p.fg2)
                return@Column
            }
            // A quick log's length is an estimate of a few sets, not a workout's.
            val workouts = done.filter { !it.quick }
            if (workouts.isNotEmpty()) {
                val recent = workouts.takeLast(16)
                val avg = recent.sumOf { it.durationSec } / recent.size
                Spacer(Modifier.height(Space.xxl))
                Row(verticalAlignment = Alignment.Bottom) {
                    Txt(Fmt.minutes(avg), Type.title1)
                    Spacer(Modifier.width(Space.sm))
                    Txt(if (workouts.size > recent.size) "average of the last ${recent.size} workouts" else "average workout", Type.subhead, Modifier.padding(bottom = 4.dp), p.fg2)
                }
                Spacer(Modifier.height(Space.md))
                BarChart(recent, avg)
            }
            Spacer(Modifier.height(Space.xl))
            SearchField(query, { query = it }, label = "Search workouts")
            if (rows.isEmpty()) {
                Spacer(Modifier.height(Space.xl))
                Txt("No workouts match \u201c${query.trim()}\u201d", Type.headline, Modifier.fillMaxWidth(), align = TextAlign.Center)
                return@Column
            }
            val lifts = rows.count { it is SessionRecord }
            val runs = rows.size - lifts
            GroupHeader(if (runs == 0) count(lifts, "workout") else if (lifts == 0) count(runs, "cardio session") else "$lifts lifting · $runs cardio")
        } }
        itemsIndexed(rows, key = { _, s -> if (s is Cardio) "cardio/${s.id}" else "workout/${(s as SessionRecord).id}" }) { i, s ->
            val target = if (s is Cardio) Deletion.Cardio(s.id) else Deletion.Workout((s as SessionRecord).id)
            GroupSlice(i, rows.size) { SwipeToDelete("Delete", deleting == target, { onDelete(target) }) {
                if (s is Cardio) GroupRow(first = i == 0, onClick = { onCardio(s) }) {
                    val unit = Activities.of(s.activity)?.unit ?: DistanceUnit.MI
                    Column(Modifier.weight(1f)) {
                        Txt(s.name, Type.headline, maxLines = 2)
                        Txt(
                            listOfNotNull(Fmt.date(s.startedAt), Fmt.time(s.startedAt), s.distanceM?.let { distanceText(it, unit) }, s.distanceM?.let { HealthRecords.pace(s.activity, unit, it, s.durationSec) })
                                .joinToString(" · "),
                            Type.footnote, color = p.fg2, maxLines = 1,
                        )
                        kcalText(listOf(s), daily)?.let { Txt(it, Type.footnote, color = p.fg2, maxLines = 1) }
                    }
                    Txt(Fmt.minutes(s.durationSec), Type.subhead.tabular(), Modifier.padding(start = Space.sm), p.fg2, maxLines = 1)
                    Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
                } else if (s is SessionRecord) GroupRow(first = i == 0, onClick = { onOpen(s.id) }) {
                    Column(Modifier.weight(1f)) {
                        Txt(s.title, Type.headline, maxLines = 2)
                        Txt(Fmt.date(s.startedAt) + " · " + s.sets.map { it.exercise }.distinct().joinToString(", ") { state.name(it) } + if (s.quick) " · ${s.sets.size} × ${Fmt.reps(s.sets[0].reps)}" else "", Type.footnote, color = p.fg2, maxLines = 1)
                    }
                    Txt(Fmt.minutes(s.durationSec), Type.subhead.tabular(), Modifier.padding(start = Space.sm), p.fg2, maxLines = 1)
                    Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
                }
            } }
        }
    }
}

/**
 * One finished workout: its time, which [onEditTime] corrects, then every logged set with its own weight and reps; an exercise's card swipes away.
 * A top-sets workout lists each exercise's top set on one row, which [onExercise] opens and a swipe deletes.
 */
@Composable
fun SessionScreen(
    state: AppState, s: SessionRecord, onBack: () -> Unit, onEditTime: () -> Unit, deleting: Deletion? = null, onDelete: (Deletion) -> Unit = {},
    onExercise: (String) -> Unit = {},
) {
    val p = LocalPalette.current
    ScreenFrame {
        NavRow(onBack)
        Txt(s.title, Type.largeTitle)
        Spacer(Modifier.height(Space.xs))
        Txt(Fmt.date(s.startedAt), Type.subhead, color = p.fg2)
        Spacer(Modifier.height(Space.lg))
        Group {
            GroupRow(first = true, onClick = onEditTime) {
                Column(Modifier.weight(1f)) {
                    Txt("Duration", Type.body)
                    Txt(Fmt.span(s.startedAt, s.startedAt.plusSeconds(s.durationSec)), Type.footnote.tabular(), color = p.fg2, maxLines = 1)
                }
                Txt(Fmt.minutes(s.durationSec), Type.body.tabular(), Modifier.padding(start = Space.sm), p.fg2)
                Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
            }
            // A top-sets workout or a quick log ran no clock to leave running.
            if (!s.top && !s.quick) s.afterLastSet?.let { after ->
                GroupRow(first = false) {
                    Txt("Left running", Type.body, Modifier.weight(1f))
                    Txt(Fmt.minutes(after), Type.body.tabular(), color = if (after >= LONG_AFTER_LAST_SEC) p.red else p.fg2)
                }
            }
        }
        if (s.top) {
            Spacer(Modifier.height(Space.xxl))
            Group {
                s.sets.forEachIndexed { i, set ->
                    val target = Deletion.Exercise(s.id, set.exercise, set.tier)
                    key(target) { SwipeToDelete("Delete ${state.name(set.exercise)}", deleting == target, { onDelete(target) }) {
                        GroupRow(first = i == 0, onClick = { onExercise(set.exercise) }) {
                            Txt(state.name(set.exercise), Type.body, Modifier.weight(1f), maxLines = 1)
                            Txt(Fmt.lb(set.weight) + " × ", Type.body.tabular(), Modifier.padding(start = Space.sm), p.fg2)
                            Txt(Fmt.reps(set.reps), Type.body.tabular(), color = if (set.short) p.red else p.fg)
                            Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
                        }
                    } }
                }
            }
        } else {
            // A quick log's sets share one moment, so they have no rest between them to show.
            val gaps = if (s.quick) emptyMap() else s.setGaps
            s.sets.groupBy { it.exercise to it.tier }.forEach { (key, sets) ->
                val first = sets.first()
                // A quick log has no tier or stage of its own; the folded row below says its sets × reps.
                GroupHeader(if (s.quick) state.name(key.first) else "${state.name(key.first)} · ${Tier.of(key.second)?.label ?: key.second} ${first.stage.replace("x", "×")}")
                val target = Deletion.Exercise(s.id, key.first, key.second)
                key(target) {
                    SetList(sets.sortedBy { it.setIndex }, { gaps[Triple(it.exercise, it.tier, it.setIndex)] }) { rows ->
                        SwipeToDelete("Delete ${state.name(key.first)}", deleting == target, { onDelete(target) }, shape = RoundedCornerShape(Radius.lg)) { rows() }
                    }
                }
            }
        }
    }
}

/** A workout that ran on this long after its last set was probably left running. */
private const val LONG_AFTER_LAST_SEC = 15 * 60L

/**
 * Logged sets as rows: "Set 1", its rest before it ([gap]) as "4:48 rest" when given, then weight × reps right-aligned, short
 * sets in red. Sets that all match (one weight, every rep made, no RPE) fold into one "4 × 3 at 270 lb" row that a tap opens.
 * [wrap] holds the rows' group (a swipe to delete) and not the header, which a wrapping Box would stack under the group.
 */
@Composable
fun SetList(sets: List<SetLogged>, gap: (SetLogged) -> Long? = { null }, wrap: @Composable (@Composable () -> Unit) -> Unit = { it() }) {
    val p = LocalPalette.current
    val same = sets.size > 1 && sets.all { it.weight == sets[0].weight && it.count == sets[0].count && it.left == sets[0].left && it.right == sets[0].right && !it.short && it.rpe == null && it.tier == sets[0].tier }
    var open by rememberSaveable { mutableStateOf(false) }
    wrap { Group {
        if (same) {
            val s0 = sets[0]
            GroupRow(first = true, onClick = { open = !open }) {
                Txt("${sets.size} × ${Fmt.reps(s0.reps)}" + (if (sets.any { it.amrap }) "+" else "") + " at ${Fmt.lb(s0.weight)}", Type.body.tabular(), Modifier.weight(1f), maxLines = 2)
                val turn by animateFloatAsState(if (open) 90f else 0f, tween(220, easing = EaseOutQuart), label = "sets")
                Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.rotate(turn))
            }
        }
        Disclosed(!same || open) {
            sets.forEachIndexed { i, set ->
                GroupRow(first = i == 0 && !same) {
                    Txt("Set ${set.setIndex}", Type.body, Modifier.width(SET_LABEL), maxLines = 1)
                    Txt(gap(set)?.let { Fmt.clock(it) + " rest" }.orEmpty(), Type.subhead.tabular(), Modifier.weight(1f), p.fg2, maxLines = 1)
                    Txt(Fmt.lb(set.weight) + " × ", Type.body.tabular(), color = p.fg2)
                    Txt(Fmt.reps(set.reps) + if (set.amrap) "+" else "", Type.body.tabular(), color = if (set.short) p.red else p.fg)
                    set.rpe?.let { Txt("  RPE ${Fmt.rpe(it)}", Type.body.tabular(), color = p.fg2) }
                }
            }
        }
    } }
}

/** The set label's column, so each rest time lines up under the one above. */
private val SET_LABEL = 72.dp

/** About three gridlines over [range], on a 1, 2, 2.5 or 5 step. */
private fun niceStep(range: Float): Float {
    val raw = range / 3f
    val mag = 10f.pow(floor(log10(raw)))
    return listOf(1f, 2f, 2.5f, 5f, 10f).first { it * mag >= raw * 0.999f } * mag
}

/** The decimals [step] needs, so an axis reads "0.8, 1.0, 1.2" and never "0.8, 1, 1.2". */
internal fun decimals(step: Float) = (0..2).firstOrNull { d -> (step * 10f.pow(d)).let { abs(it - it.roundToInt()) < 0.01f } } ?: 2

data class Pt(val t: OffsetDateTime, val v: Float)

/** "Body weight, 140 points, Jun 1 to Nov 30. Day 176.8 to 186.4 lb, latest 181.0 lb": a line chart in one breath, each series' range and newest value. */
internal fun lineSummary(title: String, series: List<Pair<String, List<Pt>>>, value: (Float) -> String): String {
    val all = series.flatMap { it.second }
    val n = all.map { it.t.toEpochSecond() }.distinct().size
    val first = all.minOf { it.t }
    val last = all.maxOf { it.t }
    val span = if (n == 1) Fmt.shortDate(first) else "${Fmt.shortDate(first)} to ${Fmt.shortDate(last)}"
    val lines = series.filter { it.second.isNotEmpty() }.joinToString("; ") { (name, pts) ->
        val lo = pts.minOf { it.v }
        val hi = pts.maxOf { it.v }
        val said = if (pts.size == 1 || value(lo) == value(hi)) value(pts.last().v) else "${value(lo)} to ${value(hi)}, latest ${value(pts.last().v)}"
        listOf(name, said).filter { it.isNotEmpty() }.joinToString(" ")
    }
    return listOf(title, count(n, "point")).filter { it.isNotEmpty() }.joinToString(", ") + ", $span. $lines"
}

/** "16 workouts, Aug 1 to Nov 30, 45 min to 1 hr 20 min, latest 52 min": a bar chart of durations in one breath. */
internal fun barSummary(what: String, first: java.time.temporal.TemporalAccessor, last: java.time.temporal.TemporalAccessor, secs: List<Long>): String =
    "$what, ${Fmt.shortDate(first)} to ${Fmt.shortDate(last)}, ${Fmt.minutes(secs.min())} to ${Fmt.minutes(secs.max())}, latest ${Fmt.minutes(secs.last())}"

private fun count(n: Int, noun: String) = "$n " + if (n == 1) noun else noun + "s"

/**
 * Lines over time, each point at its date. The axis is as wide as its widest label at the reader's font size and never under 48 dp;
 * up to 20 points, each measured one shows as a dot, so a straight run between two reads as two days and not many. Its first
 * and last dates sit under the plot's ends; two that would come within 4 dp of each other keep the last only.
 */
@Composable
fun LineChart(
    series: List<Pair<List<Pt>, Color>>,
    names: List<String>,
    unit: String = " lb",
    minSpan: Float = 15f,
    value: (Float) -> String = { it.roundToInt().toString() },
    /** Times whose points show as rings on the line: a workout logged as top sets. */
    rings: Set<OffsetDateTime> = emptySet(),
    /** A last line for a time's readout, as "That workout: Est. 187 lb": what the day gave on its own when the lines are a best over days. */
    note: (OffsetDateTime) -> String? = { null },
    /** What the chart shows, as "Body weight", leading what screen readers hear. */
    title: String,
    /** Each series' line width, 2.5 dp when left out: a thinner line sits under the one it feeds, as days under their average. */
    widths: List<Dp> = emptyList(),
) {
    val p = LocalPalette.current
    val tm = rememberTextMeasurer()
    val all = series.flatMap { it.first }
    val times = all.map { it.t.toEpochSecond() }.distinct().sorted()
    val lo0 = all.minOf { it.v }
    val hi0 = all.maxOf { it.v }
    val step = niceStep((hi0 - lo0).coerceAtLeast(minSpan))
    val lo = floor(lo0 / step + 0.001f) * step
    val hi = (ceil(hi0 / step - 0.001f) * step).let { if (it <= lo) lo + step else it }
    val ticks = (0..((hi - lo) / step).roundToInt()).map { lo + it * step }
    val places = decimals(step)
    val tickText = ticks.mapIndexed { i, g -> "%.${places}f".format(g) + if (i == ticks.lastIndex) unit else "" }
    val tickWidth = tickText.maxOf { tm.measure(it, Type.caption.tabular()).size.width }
    fun Density.leftGap() = maxOf(48.dp.toPx(), tickWidth + 8.dp.toPx())
    fun withUnit(v: Float) = value(v).let { if (unit.isNotBlank() && it.endsWith(unit.trim())) it else it + unit }
    val density = LocalDensity.current
    val endLabels = EndLabels(tm, density, series.mapIndexed { si, (pts, _) -> pts.lastOrNull()?.let { names[si] to value(it.v) } })
    fun rightGap(w: Float) = endLabels.gap(w)
    /** Each point sits at its date, so a gap of ten days looks ten times as wide as a day. */
    fun Density.xOf(t: Long, w: Float): Float {
        val left = leftGap()
        val right = w - rightGap(w)
        val span = times.last() - times.first()
        return if (span <= 0L) (left + right) / 2 else left + (right - left) * ((t - times.first()).toFloat() / span)
    }
    fun Density.xAt(i: Int, w: Float) = xOf(times[i], w)
    val dateOf = remember(series, times) { times.associateWith { t -> all.first { it.t.toEpochSecond() == t }.t } }
    // Each series' value at time i, as "Top 185 lb", for the callout and screen readers.
    fun at(i: Int) = series.mapIndexedNotNull { si, (pts, color) ->
        pts.firstOrNull { it.t.toEpochSecond() == times[i] }?.let { pt -> listOf(names[si], withUnit(pt.v)).filter { it.isNotEmpty() }.joinToString(" ") to color }
    }
    fun read(i: Int) = Fmt.shortDate(dateOf.getValue(times[i])) + ", " + (at(i).map { it.first } + listOfNotNull(note(dateOf.getValue(times[i])))).joinToString(", ")
    val describe = lineSummary(title, series.mapIndexed { si, (pts, _) -> names[si] to pts }, ::withUnit)
    val pick = remember(times) { mutableStateOf<Int?>(null) }
    fun readout(i: Int) = dateOf.getValue(times[i]).let { ReadoutText(Fmt.shortDate(it), at(i), note(it)) }
    BoxWithConstraints {
    val band = readoutBand(constraints.maxWidth, times.indices.map(::readout))
    Canvas(Modifier.fillMaxWidth().height(200.dp + band).chartPick(pick, times.size, describe, ::read) { i, w -> xAt(i, w) }) {
        val left = leftGap()
        val right = size.width - rightGap(size.width)
        val top = band.toPx() + 8.dp.toPx()
        val bottom = size.height - 24.dp.toPx()
        fun x(t: Long) = xOf(t, size.width)
        fun y(v: Float) = bottom - (bottom - top) * (v - lo) / (hi - lo)
        ticks.forEachIndexed { i, g ->
            drawLine(p.separator, Offset(left, y(g)), Offset(size.width, y(g)), 1.dp.toPx())
            label(tm, tickText[i], Offset(0f, y(g)), p.fg2, alignY = 0.5f)
        }
        if (times.size == 1) label(tm, Fmt.shortDate(all[0].t), Offset(x(times[0]), bottom + 6.dp.toPx()), p.fg2, alignX = 0.5f)
        else {
            val first = Fmt.shortDate(all.minOf { it.t })
            val last = Fmt.shortDate(all.maxOf { it.t })
            fun wide(text: String) = tm.measure(text, Type.caption.tabular()).size.width
            if (left + wide(first) + 4.dp.toPx() <= right - wide(last)) label(tm, first, Offset(left, bottom + 6.dp.toPx()), p.fg2)
            label(tm, last, Offset(right, bottom + 6.dp.toPx()), p.fg2, alignX = 1f)
        }
        val ends = mutableListOf<Triple<Offset, Int, Color>>()
        series.forEachIndexed { si, (pts, color) ->
            if (pts.isEmpty()) return@forEachIndexed
            val path = Path()
            pts.forEachIndexed { i, pt ->
                val o = Offset(x(pt.t.toEpochSecond()), y(pt.v))
                if (i == 0) path.moveTo(o.x, o.y) else path.lineTo(o.x, o.y)
            }
            drawPath(path, color, style = Stroke(widths.getOrElse(si) { 2.5.dp }.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            if (times.size <= 20) pts.dropLast(1).filter { it.t !in rings }.forEach { drawCircle(color, 3.dp.toPx(), Offset(x(it.t.toEpochSecond()), y(it.v))) }
            pts.dropLast(1).filter { it.t in rings }.forEach { pt ->
                val o = Offset(x(pt.t.toEpochSecond()), y(pt.v))
                drawCircle(p.bg, 3.5.dp.toPx(), o)
                drawCircle(color, 3.5.dp.toPx(), o, style = Stroke(1.5.dp.toPx()))
            }
            val last = pts.last()
            val end = Offset(x(last.t.toEpochSecond()), y(last.v))
            // The newest point is a ring too when it is a top-sets day, so the workout just logged reads as one.
            if (last.t in rings) {
                drawCircle(p.bg, 4.dp.toPx(), end)
                drawCircle(color, 4.dp.toPx(), end, style = Stroke(2.dp.toPx()))
            } else drawCircle(color, 4.dp.toPx(), end)
            ends += Triple(end, si, color)
        }
        // End labels sit beside their points, pushed apart vertically so two close series never overlap, and back up off the floor.
        val stacked = endLabels.stacked(size.width)
        val gap = maxOf(16.dp.toPx(), endLabels.line.toFloat() * if (stacked) 2 else 1)
        val sorted = ends.sortedBy { it.first.y }
        val ys = FloatArray(sorted.size)
        sorted.forEachIndexed { i, (end) -> ys[i] = if (i == 0) end.y else maxOf(end.y, ys[i - 1] + gap) }
        for (i in ys.indices.reversed()) ys[i] = minOf(ys[i], if (i == ys.lastIndex) bottom else ys[i + 1] - gap)
        sorted.forEachIndexed { i, (end, label, color) -> endLabels.draw(this, label, Offset(end.x + 8.dp.toPx(), ys[i]), color, size.width - end.x - 8.dp.toPx(), stacked) }
        pick.value?.takeIf { it < times.size }?.let { i ->
            val px = xAt(i, size.width)
            drawLine(p.fg3, Offset(px, top), Offset(px, bottom), 1.dp.toPx())
            series.forEach { (pts, color) ->
                pts.firstOrNull { it.t.toEpochSecond() == times[i] }?.let {
                    drawCircle(p.bg, 6.dp.toPx(), Offset(px, y(it.v)))
                    drawCircle(color, 4.dp.toPx(), Offset(px, y(it.v)))
                }
            }
            callout(tm, p, px, readout(i))
        }
    }
    }
}

@Composable
fun BarChart(sessions: List<SessionRecord>, averageSec: Long? = null) {
    val p = LocalPalette.current
    val tm = rememberTextMeasurer()
    val mins = sessions.map { it.durationSec / 60f }
    val step = niceStep(mins.max().coerceAtLeast(30f))
    val hi = ceil(mins.max() / step) * step
    fun read(i: Int) = Fmt.shortDate(sessions[i].startedAt) + ", " + Fmt.minutes(sessions[i].durationSec)
    val describe = barSummary(count(sessions.size, "workout"), sessions.first().startedAt, sessions.last().startedAt, sessions.map { it.durationSec })
    val pick = remember(sessions) { mutableStateOf<Int?>(null) }
    fun readout(i: Int) = ReadoutText(Fmt.shortDate(sessions[i].startedAt), listOf(Fmt.minutes(sessions[i].durationSec) to if (i == mins.lastIndex) p.accent else p.fg2))
    BoxWithConstraints {
    val band = readoutBand(constraints.maxWidth, sessions.indices.map(::readout))
    Canvas(Modifier.fillMaxWidth().height(160.dp + band).chartPick(pick, sessions.size, describe, ::read) { i, w ->
        val left = 48.dp.toPx()
        left + (w - left) / sessions.size * (i + 0.5f)
    }) {
        val left = 48.dp.toPx()
        val top = band.toPx() + 8.dp.toPx()
        val bottom = size.height - 24.dp.toPx()
        fun y(v: Float) = bottom - (bottom - top) * v / hi
        var g = 0f
        while (g <= hi + 0.1f) {
            drawLine(p.separator, Offset(left, y(g)), Offset(size.width, y(g)), 1.dp.toPx())
            label(tm, if (g + step > hi + 0.1f) "${g.toInt()} min" else "${g.toInt()}", Offset(0f, y(g)), p.fg2, alignY = 0.5f)
            g += step
        }
        // The bars share the plot's whole width, so the gridlines never run on over nothing.
        val slot = (size.width - left) / sessions.size
        val barW = minOf(slot * 0.62f, 24.dp.toPx())
        mins.forEachIndexed { i, m ->
            val x = left + slot * i + (slot - barW) / 2
            val h = (bottom - y(m)).coerceAtLeast(2.dp.toPx())
            val dim = pick.value.let { it != null && it != i }
            // The latest workout is the user's current one; earlier bars are context.
            val c = if (i == mins.lastIndex) p.accent else p.fg2
            drawRoundRect(if (dim) c.copy(alpha = 0.35f) else c, Offset(x, bottom - h), Size(barW, h), CornerRadius(3.dp.toPx()))
        }
        averageSec?.let { avg -> dashed(p.fg, p.bg, y(avg / 60f), left, size.width) }
        label(tm, Fmt.shortDate(sessions.first().startedAt), Offset(left, bottom + 6.dp.toPx()), p.fg2)
        if (sessions.size > 1) {
            label(tm, Fmt.shortDate(sessions.last().startedAt), Offset(size.width, bottom + 6.dp.toPx()), p.fg2, alignX = 1f)
        }
        pick.value?.takeIf { it < sessions.size }?.let { i ->
            callout(tm, p, left + slot * (i + 0.5f), readout(i))
        }
    }
    }
}

/**
 * A dashed 1 dp line across a chart at height [y], from [from] to [to]: a reference such as an average or a goal. Each dash sits on a
 * 3 dp dash of [halo], the page color, so it reads over a bar as well as over the page.
 */
fun DrawScope.dashed(color: Color, halo: Color, y: Float, from: Float, to: Float) {
    val dash = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx()))
    drawLine(halo, Offset(from, y), Offset(to, y), 3.dp.toPx(), pathEffect = dash)
    drawLine(color, Offset(from, y), Offset(to, y), 1.dp.toPx(), pathEffect = dash)
}

/** A line's end label, "Top 185", at [at]: a name too long for [room] is cut with an ellipsis, and the number always shows. */
/**
 * A line chart's end labels, one per series as `name to value` (null for a series with no points): each series' name and newest value
 * beside its line's end, the name set over the value when a pair does not fit side by side in the third of the width the labels may take.
 */
internal class EndLabels(private val tm: TextMeasurer, private val density: Density, val labels: List<Pair<String, String>?>) {
    private val style = Type.caption.tabular()
    private fun wide(s: String) = tm.measure(s, style).size.width
    private val joined = labels.filterNotNull().map { (n, v) -> wide(listOf(n, v).filter { it.isNotEmpty() }.joinToString(" ")) }
    private val apart = labels.filterNotNull().map { (n, v) -> maxOf(wide(n), wide(v)) }

    /** One line's height, the step between a stacked label's name and value. */
    val line: Int = tm.measure("0", style).size.height

    /** Whether, in a chart [w] px wide, the names sit over their values: some pair is wider than a third of [w] beside its point. */
    fun stacked(w: Float): Boolean = with(density) { joined.any { 8.dp.toPx() + it > w / 3 } }

    /** The plot stops where the widest end label still fits beside its point, at least 64 dp in and at most a third of [w]. */
    fun gap(w: Float): Float = with(density) { minOf(maxOf(64.dp.toPx(), 8.dp.toPx() + ((if (stacked(w)) apart else joined).maxOrNull() ?: 0)), w / 3) }

    /** Label [i] [room] px wide, as rows of pieces from left to right: its name, then its value, on one row or [stacked]; a name wider than [room] is cut. */
    fun rows(i: Int, room: Float, stacked: Boolean, color: Color = Color.Unspecified): List<List<TextLayoutResult>> {
        val (name, value) = labels[i]!!
        val s = style.copy(color = color)
        if (name.isEmpty()) return listOf(listOf(tm.measure(value, s)))
        val num = tm.measure(if (stacked) value else " $value", s)
        val n = tm.measure(name, s, TextOverflow.Ellipsis, maxLines = 1, constraints = Constraints(maxWidth = (room - if (stacked) 0 else num.size.width).toInt().coerceAtLeast(0)))
        return if (stacked) listOf(listOf(n), listOf(num)) else listOf(listOf(n, num))
    }

    /** Label [i] at [at], its value's row centred on the point's height and a stacked name's row above it. */
    fun draw(scope: DrawScope, i: Int, at: Offset, color: Color, room: Float, stacked: Boolean) = with(scope) {
        val rows = rows(i, room, stacked, color)
        rows.forEachIndexed { r, row ->
            var x = at.x
            val y = at.y - (rows.lastIndex - r) * line
            for (piece in row) {
                drawText(piece, topLeft = Offset(x, y - piece.size.height / 2f))
                x += piece.size.width
            }
        }
    }
}

fun DrawScope.label(tm: TextMeasurer, text: String, at: Offset, color: Color, alignX: Float = 0f, alignY: Float = 0f) {
    val r = tm.measure(text, Type.caption.tabular().copy(color = color))
    drawText(r, topLeft = Offset(at.x - r.size.width * alignX, at.y - r.size.height * alignY))
}
