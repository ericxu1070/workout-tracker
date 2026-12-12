package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Kind
import dev.gzclp.tracker.log.Segment
import dev.gzclp.tracker.ui.Type.tabular
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.abs

/** Lifting, cardio and stretching marks, and the day number written on them. */
data class KindColors(val lift: Color, val cardio: Color, val stretch: Color, val on: Color) {
    fun of(kind: Kind) = when (kind) {
        Kind.LIFT -> lift
        Kind.CARDIO -> cardio
        Kind.STRETCH -> stretch
    }
}

/** Blue, orange and pink: hues the common color blindnesses still tell apart. */
private val HUES = listOf(215f, 28f, 330f)

/**
 * The three kinds at fixed hues, each at the lightness nearest a vivid middle where the day number (the darker of the
 * theme's background and foreground, else the lighter) reads at 4.5:1 and the mark clears 3:1 on the page and on a
 * card. The 4.6 below leaves room for desaturating and blending to round. Falls back to the foreground for all three, the old single-color mark, if a theme allows no hue.
 */
internal fun kindColors(bg: Color, elevated: Color, fg: Color): KindColors {
    for (on in listOf(bg, fg).sortedBy { it.luminance() }) {
        val fits = HUES.map { hue ->
            (0..100).map { it / 100f }
                .filter { l -> Color.hsl(hue, 0.8f, l).let { contrast(it, on) >= 4.6f && contrast(it, bg) >= 3f && contrast(it, elevated) >= 3f } }
                .minByOrNull { abs(it - 0.6f) }?.let { Color.hsl(hue, 0.8f, it) }
        }
        if (fits.all { it != null }) return KindColors(fits[0]!!, fits[1]!!, fits[2]!!, on)
    }
    return KindColors(fg, fg, fg, bg)
}

/**
 * Month's dot sizes by a kind's minutes that day: under 30, 30 to 59, and 60 or more. The largest is the widest three dots
 * and their gaps fit a day's cell at 320 dp. A session of no known length (0 s) draws at the smallest.
 */
internal val DOT_STEPS = listOf(0L to 4.dp, 30 * 60L to 7.dp, 60 * 60L to 9.dp)

/** The dot for [sec] of one kind on one day, from [DOT_STEPS]. */
internal fun dotSize(sec: Long): Dp = (DOT_STEPS.lastOrNull { sec >= it.first } ?: DOT_STEPS.first()).second

/** "Lifting 52 min, cardio 30 min" for screen readers; lifting with no time is the day's [oneOffs] sets. */
fun dayLabel(segments: List<Segment>, oneOffs: String? = null) =
    segments.joinToString(", ") { if (it.kind == Kind.LIFT && it.sec == 0L && oneOffs != null) oneOffs else (it.kind.label + " " + Fmt.minutes(it.sec)).lowercase() }
        .replaceFirstChar { it.uppercase() }

/** Each day's one-off sets as their History rows say them, for its day marker to read out. */
fun AppState.oneOffLines(): Map<LocalDate, String> =
    oneOffs.values.sortedBy { it.startedAt }.groupBy { it.startedAt.toLocalDate() }.mapValues { (_, rs) -> rs.joinToString(", ") { setsLine(this, it) } }

/** Whether a [WeekdayRow]'s headers are short names; outside one, they are. */
private val LocalShortWeekdays = staticCompositionLocalOf { true }

/**
 * A row of seven day columns, Monday first in Week and Month alike, whose [Weekday] headers all take one form: short names when
 * the widest fits the narrowest column whole, else letters, as at 320 dp with 200% text.
 */
@Composable
internal fun WeekdayRow(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) = BoxWithConstraints(modifier) {
    val m = rememberTextMeasurer()
    val widest = remember(m) { DayOfWeek.entries.maxOf { m.measure(it.getDisplayName(TextStyle.SHORT, Locale.US), Type.caption).size.width } }
    CompositionLocalProvider(LocalShortWeekdays provides (widest <= constraints.maxWidth / 7)) { Row(Modifier.fillMaxWidth(), content = content) }
}

/** [d]'s column header in a [WeekdayRow]: Mon, Tue; or M, T, and then the full name is spoken. */
@Composable
internal fun Weekday(d: DayOfWeek, modifier: Modifier = Modifier) {
    val short = LocalShortWeekdays.current
    Txt(
        d.getDisplayName(if (short) TextStyle.SHORT else TextStyle.NARROW, Locale.US), Type.caption,
        if (short) modifier.fillMaxWidth() else modifier.fillMaxWidth().semantics { contentDescription = d.getDisplayName(TextStyle.FULL, Locale.US) },
        LocalPalette.current.fg2, maxLines = 1, align = TextAlign.Center,
    )
}

/**
 * A calendar day, the same in Week and Month: a plain number, today's on a foreground-filled circle (no kind's color, so it
 * never reads as a workout), and under it one 4 dp dot per kind the day held, in [Kind] order. When [sized], as in Month, each
 * dot is sized by its kind's minutes that day ([dotSize]) on a row as tall as the largest, so every day's row is the same height.
 * Opens the day when [onClick] is given.
 */
@Composable
fun DayCell(date: LocalDate, today: LocalDate, mix: List<Segment>?, onClick: (() -> Unit)?, modifier: Modifier = Modifier, sized: Boolean = false, oneOffs: String? = null) {
    val p = LocalPalette.current
    val isToday = date == today
    val desc = listOfNotNull("Today".takeIf { isToday }, mix?.let { "${dayLabel(it, oneOffs)} on ${Fmt.shortDate(date)}" }).joinToString(", ")
    val body: @Composable BoxScope.() -> Unit = {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.size(36.dp).clip(CircleShape).then(if (isToday) Modifier.background(p.fg) else Modifier), contentAlignment = Alignment.Center) {
                Txt(
                    "${date.dayOfMonth}", Type.subhead.tabular().copy(fontWeight = if (isToday) FontWeight.SemiBold else FontWeight.Normal),
                    color = when {
                        isToday -> p.bg
                        date > today -> p.fg2
                        else -> p.fg
                    },
                )
            }
            Spacer(Modifier.height(Space.xs))
            Row(Modifier.height(if (sized) DOT_STEPS.last().second else 4.dp), horizontalArrangement = Arrangement.spacedBy(Space.xs), verticalAlignment = Alignment.CenterVertically) {
                mix?.forEach { Box(Modifier.size(if (sized) dotSize(it.sec) else 4.dp).clip(CircleShape).background(p.kinds.of(it.kind))) }
            }
        }
    }
    val m = if (desc.isEmpty()) modifier else modifier.semantics { contentDescription = desc }
    if (onClick != null) Pressable(onClick, m, label = desc, scale = SMALL_PRESS, content = body)
    else Box(m, contentAlignment = Alignment.Center, content = body)
}
