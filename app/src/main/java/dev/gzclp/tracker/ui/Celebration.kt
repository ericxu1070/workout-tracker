package dev.gzclp.tracker.ui

import android.content.SharedPreferences
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.gzclp.tracker.log.Streak
import dev.gzclp.tracker.log.milestoneStep
import java.time.LocalDate
import java.time.LocalTime
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random

/** Something worth a party: a set that beats the lift's best, or a streak reaching a milestone. [words] is what a screen reader hears. */
sealed interface Celebration {
    val words: String

    /** [at] is where the set's check was tapped, in the window: the confetti bursts from it. */
    data class Record(override val words: String, val at: Offset) : Celebration

    /** [key] is the run's last day and its count, so each milestone plays once. */
    data class Milestone(val days: Int, val step: Int, val key: String) : Celebration {
        override val words get() = "$days day streak"
    }
}

/**
 * The celebrations waiting to play, oldest first: one plays at a time, so a record on a milestone day finishes before the
 * milestone starts. [seen] keeps the last milestone played across launches; a milestone reached while the app is closed
 * (or killed before it played) plays on the next open, once.
 */
class Celebrations(private val seen: SharedPreferences? = null) {
    val queue = mutableStateListOf<Celebration>()

    fun record(words: String, at: Offset) {
        queue += Celebration.Record(words, at)
    }

    /**
     * Queues [s]'s milestone when its count is one and it has not played. Within the run that played the last one, only a
     * higher count plays: a past edit that shortens the run onto a lower milestone never replays it.
     */
    fun streak(s: Streak) {
        val step = milestoneStep(s.days) ?: return
        val key = "${s.through}:${s.days}"
        if (queue.any { it is Celebration.Milestone && it.key == key }) return
        val last = seen?.getString(SEEN, null)?.split(":")?.let { (d, n) -> runCatching { LocalDate.parse(d) to n.toInt() }.getOrNull() }
        if (last != null && !last.first.isBefore(s.through.minusDays(s.days - 1L)) && s.days <= last.second) return
        queue += Celebration.Milestone(s.days, step, key)
    }

    /** [c] has begun to play; a milestone is marked seen from here, so closing the app mid-party never plays it twice. */
    internal fun started(c: Celebration) {
        if (c is Celebration.Milestone) seen?.edit()?.putString(SEEN, c.key)?.apply()
    }

    internal fun finished(c: Celebration) {
        queue.remove(c)
    }

    private companion object {
        const val SEEN = "milestone"
    }
}

val LocalCelebrations = staticCompositionLocalOf { Celebrations() }

/**
 * One burst: from ([x], [y]) in fractions of the window (spread [width] across), [atMs] after the start, aimed [angle]
 * degrees (0 is right, -90 up) within [spread], at [speed] window heights a second, with a share [weight] of the pieces.
 */
data class Burst(val x: Float, val y: Float, val atMs: Int, val angle: Float, val spread: Float, val speed: Float, val width: Float = 0f, val weight: Float = 1f)

/**
 * How big one celebration is. A milestone's comes from its [step] (7 days is 0, each doubling one more), and every step is
 * bigger than the last with no ceiling: once [pieces] stops growing for frame time, [durationMs], [bursts] and [rings]
 * keep growing.
 */
data class Ladder(
    val pieces: Int,
    /** How many of [confettiColors] the pieces wear. */
    val colors: Int,
    /** Ribbons, then dots, streamers and sparkles. */
    val shapes: Int,
    val durationMs: Int,
    val bursts: List<Burst>,
    /** Rings run out from the number as it lands. */
    val rings: Int,
    /** Washes of the accent over the screen, the 112-day one on. */
    val flashes: Int,
    /** The number's size over [Type.display]. */
    val numberScale: Float,
) {
    companion object {
        fun milestone(step: Int): Ladder {
            val k = step.coerceAtLeast(0)
            val bursts = buildList {
                add(Burst(0f, 1.02f, 0, -62f, 26f, 1.75f))
                add(Burst(1f, 1.02f, 0, -118f, 26f, 1.75f))
                if (k >= 1) add(Burst(0.5f, -0.04f, 160, 90f, 40f, 0.12f, width = 1f, weight = 1.2f))
                if (k >= 2) {
                    add(Burst(0f, 0.42f, 420, -28f, 30f, 1.15f))
                    add(Burst(1f, 0.42f, 420, -152f, 30f, 1.15f))
                }
                // Fireworks in the upper half, one more each step from 56 days.
                for (i in 0 until (k - 2).coerceAtLeast(0)) {
                    val spot = FIREWORKS[i % FIREWORKS.size]
                    add(Burst(spot.x, spot.y, 650 + 330 * i, 0f, 360f, 0.55f))
                }
                // Further cannon volleys from 112 days, one more each step.
                for (j in 0 until (k - 3).coerceAtLeast(0)) {
                    add(Burst(0f, 1.02f, 1250 + 850 * j, -66f, 30f, 1.85f))
                    add(Burst(1f, 1.02f, 1250 + 850 * j, -114f, 30f, 1.85f))
                }
            }
            return Ladder(
                pieces = min(140 + 110 * k, MAX_PIECES),
                colors = min(2 + k, 6),
                shapes = min(1 + k, 4),
                durationMs = 2600 + 700 * k,
                bursts = bursts,
                rings = k,
                flashes = (k - 3).coerceAtLeast(0),
                numberScale = 1f + 0.1f * min(k, 6),
            )
        }

        /** A record: one quick burst up from the check, over in about a second. */
        val record = Ladder(70, 3, 2, 1150, listOf(Burst(0f, 0f, 0, -100f, 110f, 0.85f)), 0, 0, 1f)

        /** Enough pieces for the biggest party; more would cost frames, so bigger ones grow in time, bursts and rings instead. */
        const val MAX_PIECES = 700

        private val FIREWORKS = listOf(Offset(0.28f, 0.22f), Offset(0.74f, 0.3f), Offset(0.5f, 0.12f), Offset(0.2f, 0.4f), Offset(0.8f, 0.14f))
    }
}

/** The palette's colors in the order a party adds them: the accent first, then the activity hues, the red and the foreground. */
fun Palette.confettiColors(): List<Color> = listOf(accent, kinds.cardio, kinds.stretch, kinds.lift, red, fg)

/**
 * Every piece of one celebration, laid out once for a window: each is a closed-form path of time, so drawing a frame reads
 * the clock and these arrays and allocates nothing.
 */
internal class Confetti(ladder: Ladder, size: IntSize, origin: Offset, colors: List<Color>, density: Float, seed: Int) {
    val n = ladder.pieces
    val t0 = FloatArray(n)
    val x0 = FloatArray(n)
    val y0 = FloatArray(n)
    val vx = FloatArray(n)
    val vy = FloatArray(n)
    val fall = FloatArray(n)
    val sway = FloatArray(n)
    val phase = FloatArray(n)
    val spin = FloatArray(n)
    val flip = FloatArray(n)
    val w = FloatArray(n)
    val h = FloatArray(n)
    val shape = IntArray(n)
    val color = LongArray(n)
    val palette = colors.take(ladder.colors)

    init {
        val r = Random(seed)
        val total = ladder.bursts.sumOf { it.weight.toDouble() }.toFloat()
        var i = 0
        ladder.bursts.forEachIndexed { bi, b ->
            val count = if (bi == ladder.bursts.lastIndex) n - i else (n * b.weight / total).roundToInt().coerceAtMost(n - i)
            repeat(count) {
                val ox = if (origin == Offset.Unspecified) b.x * size.width else origin.x
                val oy = if (origin == Offset.Unspecified) b.y * size.height else origin.y
                t0[i] = b.atMs / 1000f + r.nextFloat() * 0.08f
                x0[i] = ox + (r.nextFloat() - 0.5f) * b.width * size.width
                y0[i] = oy
                val a = Math.toRadians((b.angle + (r.nextFloat() - 0.5f) * b.spread).toDouble())
                val v = b.speed * size.height * (0.5f + 0.5f * r.nextFloat())
                vx[i] = (cos(a) * v).toFloat()
                vy[i] = (sin(a) * v).toFloat()
                fall[i] = size.height * (0.12f + 0.1f * r.nextFloat())
                sway[i] = density * (6f + 14f * r.nextFloat())
                phase[i] = r.nextFloat() * 2f * PI.toFloat()
                spin[i] = (r.nextFloat() - 0.5f) * 720f
                flip[i] = 4f + 8f * r.nextFloat()
                shape[i] = r.nextInt(ladder.shapes)
                when (shape[i]) {
                    0 -> { w[i] = density * (7f + 4f * r.nextFloat()); h[i] = density * (3.5f + 2f * r.nextFloat()) }
                    1 -> { w[i] = density * (2.5f + 1.5f * r.nextFloat()); h[i] = w[i] }
                    2 -> { w[i] = density * 2.5f; h[i] = density * (14f + 8f * r.nextFloat()) }
                    else -> { w[i] = density * (5f + 3f * r.nextFloat()); h[i] = w[i] }
                }
                color[i] = palette[r.nextInt(palette.size)].value.toLong()
                i++
            }
        }
    }
}

/** Drag on a piece's launch, per second: fast out, then it floats. */
private const val DRAG = 2.4f

/** Draws [c]'s pieces at [secs] in, fading over the last quarter of [durationMs]. */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawConfetti(c: Confetti, secs: Float, durationMs: Int) {
    val dur = durationMs / 1000f
    val fade = ((dur - secs) / (dur * 0.25f)).coerceIn(0f, 1f)
    if (fade <= 0f) return
    for (i in 0 until c.n) {
        val s = secs - c.t0[i]
        if (s <= 0f) continue
        val travel = (1f - exp(-DRAG * s)) / DRAG
        val x = c.x0[i] + c.vx[i] * travel + c.sway[i] * min(s, 1f) * sin(s * 3f + c.phase[i])
        val y = c.y0[i] + c.vy[i] * travel + c.fall[i] * (s - travel)
        if (y > size.height + 40f || x < -40f || x > size.width + 40f) continue
        val col = Color(c.color[i].toULong())
        val alpha = fade * min(1f, s * 8f)
        val w = c.w[i]
        val h = c.h[i]
        when (c.shape[i]) {
            1 -> drawCircle(col, w, Offset(x, y), alpha)
            3 -> {
                // A sparkle: a four-point star that twinkles.
                val tw = 0.5f + 0.5f * sin(s * c.flip[i] * 2f + c.phase[i])
                val r = w * (0.6f + 0.6f * tw)
                drawLine(col, Offset(x - r, y), Offset(x + r, y), w * 0.35f, StrokeCap.Round, alpha = alpha)
                drawLine(col, Offset(x, y - r), Offset(x, y + r), w * 0.35f, StrokeCap.Round, alpha = alpha)
            }
            else -> rotate(c.spin[i] * s + c.phase[i] * 57f, Offset(x, y)) {
                // Turning over as it falls: the ribbon's height swings through its edge.
                scale(1f, cos(s * c.flip[i] + c.phase[i]), Offset(x, y)) {
                    drawRect(col, Offset(x - w / 2, y - h / 2), Size(w, h), alpha)
                }
            }
        }
    }
}

/** What each motion mode shows. */
enum class Party {
    /** Loaded: the confetti, the rings and flashes, the screen's ripple at each burst, and haptics. */
    Loaded,
    /** Performance: the same confetti and rings, without the ripple or the haptics. */
    Performance,
    /** Remove animations: a still mark and the words, for a moment, then gone. */
    Still,
}

/** Loaded, Performance, or Still while the system's Remove animations is on, whichever mode is chosen. */
fun party(loaded: Boolean, animatorsOn: Boolean) = when {
    !animatorsOn -> Party.Still
    loaded -> Party.Loaded
    else -> Party.Performance
}

/**
 * Plays [celebrations] one at a time over the whole window, above everything. It takes no touch and no focus: every tap
 * lands on the screen under it, so the next set's fields work while a record plays. A screen reader hears its words once.
 * One canvas draws every piece, reading the clock while drawing, so nothing recomposes per frame.
 */
@Composable
fun CelebrationOverlay(celebrations: Celebrations, party: Party, motion: Motion = LocalMotion.current) {
    val c = celebrations.queue.firstOrNull() ?: return
    androidx.compose.runtime.key(c) { Play(c, party, motion) { celebrations.finished(c) } }
    LaunchedEffect(c) { celebrations.started(c) }
}

@Composable
private fun Play(c: Celebration, party: Party, motion: Motion, done: () -> Unit) {
    val p = LocalPalette.current
    val view = LocalView.current
    val density = LocalDensity.current.density
    val ladder = when (c) {
        is Celebration.Record -> Ladder.record
        is Celebration.Milestone -> Ladder.milestone(c.step)
    }
    val still = party == Party.Still
    val durationMs = if (still) (if (c is Celebration.Record) STILL_RECORD_MS else STILL_MILESTONE_MS) else ladder.durationMs
    var window by remember { mutableStateOf(IntSize.Zero) }
    val clock = remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        @Suppress("DEPRECATION") view.announceForAccessibility(c.words)
        val bursts = ladder.bursts.sortedBy { it.atMs }
        var next = 0
        val start = withFrameNanos { it }
        while (true) {
            val t = withFrameNanos { it } - start
            clock.longValue = t
            if (party == Party.Loaded) while (next < bursts.size && bursts[next].atMs * 1_000_000L <= t) {
                val b = bursts[next++]
                val at = if (c is Celebration.Record) c.at else Offset(b.x.coerceIn(0.1f, 0.9f) * window.width, b.y.coerceIn(0.1f, 0.9f) * window.height)
                motion.ripples?.drop(at, if (c is Celebration.Record) 0.35f else min(1f, 0.45f + 0.12f * (c as Celebration.Milestone).step))
                // A record's thud is the set's own landing; a milestone's bursts land one after another.
                if (c is Celebration.Milestone) motion.feel?.let { f -> if (next == 1 && c.step >= 2) f.touchdown() else if (next == 1) f.land(0.8f) else f.rings() }
            }
            if (t >= durationMs * 1_000_000L) break
        }
        done()
    }
    val colors = remember(p) { p.confettiColors() }
    val confetti = remember(window) {
        if (still || window == IntSize.Zero) null
        else Confetti(ladder, window, (c as? Celebration.Record)?.at ?: Offset.Unspecified, colors, density, c.hashCode())
    }
    // No semantics but a tag for tests, so a screen reader never lands on it; it hears the words from the announcement.
    Box(Modifier.fillMaxSize().onSizeChanged { window = it }.clearAndSetSemantics { testTag = if (still) STILL_TAG else PARTY_TAG }) {
        val secs = { clock.longValue / 1e9f }
        val dur = durationMs / 1000f
        if (c is Celebration.Milestone) {
            // The dim behind the number, so it reads over any screen (still: held, no fade); none for a record, which plays mid-workout.
            Canvas(Modifier.fillMaxSize()) {
                val t = secs()
                val a = if (still) 1f else min(min(t / 0.25f, 1f), ((dur - t) / 0.5f).coerceIn(0f, 1f))
                drawRect(p.scrim, alpha = a * 0.8f)
                if (!still) for (f in 0 until ladder.flashes) {
                    val ft = t - (0.15f + 0.85f * f)
                    if (ft in 0f..0.45f) drawRect(p.accent, alpha = 0.22f * (1f - ft / 0.45f))
                }
            }
        }
        if (confetti != null) Canvas(Modifier.fillMaxSize()) {
            val t = secs()
            if (c is Celebration.Milestone) {
                val center = Offset(size.width / 2, size.height * 0.42f)
                for (r in 0 until ladder.rings) {
                    val rt = (t - 0.18f - 0.2f * r) / 1.1f
                    if (rt in 0f..1f) drawCircle(
                        colors[r % ladder.colors], size.width * 0.15f + size.width * 0.75f * (1f - (1f - rt) * (1f - rt)), center,
                        alpha = 0.6f * (1f - rt), style = Stroke(density * (3f + r)),
                    )
                }
            }
            drawConfetti(confetti, t, durationMs)
        }
        // Over the confetti, so the number and the words always read.
        if (c is Celebration.Milestone) MilestoneBadge(c, ladder, still, secs, dur)
        if (c is Celebration.Record) RecordPill(c, still, secs, dur)
    }
}

/** A milestone's number on a card: it springs in from small as the confetti fires, and fades with it. Still: it just shows. */
@Composable
private fun MilestoneBadge(c: Celebration.Milestone, ladder: Ladder, still: Boolean, secs: () -> Float, dur: Float) {
    val p = LocalPalette.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        Column(
            Modifier
                .align(Alignment.Center)
                .offset(y = -maxHeight * 0.08f)
                .graphicsLayer {
                    if (still) return@graphicsLayer
                    val t = secs()
                    // A spring's landing: up past full size, then settled.
                    val s = (t / 0.55f).coerceIn(0f, 1f)
                    val grow = 1f - exp(-6f * s) * cos(9f * s)
                    scaleX = 0.4f + 0.6f * grow
                    scaleY = scaleX
                    alpha = min(min(t / 0.12f, 1f), ((dur - t) / 0.45f).coerceIn(0f, 1f))
                }
                .clip(RoundedCornerShape(Radius.xl))
                .background(p.elevated)
                .padding(horizontal = Space.x4, vertical = Space.xxl),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(Glyphs.flame, p.accent, 32.dp)
            Txt("${c.days}", Type.display.copy(fontSize = Type.display.fontSize * ladder.numberScale, lineHeight = Type.display.lineHeight * ladder.numberScale), maxLines = 1)
            Txt("day streak", Type.title3, color = p.fg2)
        }
    }
}

/** "New record" in an accent pill over the check: it rises a little and fades. Still: a trophy beside the words, for a moment. */
@Composable
private fun RecordPill(c: Celebration.Record, still: Boolean, secs: () -> Float, dur: Float) {
    val p = LocalPalette.current
    val density = LocalDensity.current
    var w by remember { mutableStateOf(0) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val maxW = with(density) { maxWidth.toPx() }
        Row(
            Modifier
                .offset {
                    val at = if (c.at == Offset.Unspecified) Offset(maxW / 2, constraints.maxHeight / 2f) else c.at
                    val margin = Space.lg.roundToPx()
                    IntOffset((at.x - w / 2f).roundToInt().coerceIn(margin, (maxW - w - margin).roundToInt().coerceAtLeast(margin)), (at.y - 64.dp.toPx()).roundToInt())
                }
                .onSizeChanged { w = it.width }
                .graphicsLayer {
                    if (still) return@graphicsLayer
                    val t = secs()
                    translationY = -12.dp.toPx() * min(t / dur, 1f)
                    alpha = min(min(t / 0.1f, 1f), ((dur - t) / 0.3f).coerceIn(0f, 1f))
                }
                .clip(CircleShape)
                .background(p.accent)
                .padding(horizontal = Space.md, vertical = Space.xs + 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.xs),
        ) {
            Icon(Glyphs.trophy, p.onAccent, 16.dp)
            Txt("New record", Type.headline, color = p.onAccent, maxLines = 1)
        }
    }
}

internal const val PARTY_TAG = "celebration"
internal const val STILL_TAG = "celebration-still"
private const val STILL_RECORD_MS = 1600
private const val STILL_MILESTONE_MS = 3200

/**
 * The streak on the Workout tab, one line under the day's title: its count and what today still needs, or that today counts.
 * A streak that ended yesterday says so, plainly, for a day. Re-reads [streakOf] at midnight.
 */
@Composable
fun StreakRow(streakOf: (LocalDate) -> Streak, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    var today by remember { mutableStateOf(LocalDate.now()) }
    LaunchedEffect(today) {
        kotlinx.coroutines.delay(java.time.Duration.between(java.time.LocalDateTime.now(), today.plusDays(1).atTime(LocalTime.MIDNIGHT)).toMillis() + 1000)
        today = LocalDate.now()
    }
    val s = streakOf(today)
    val count = when {
        s.days > 0 -> "${s.days} day streak"
        s.ended != null -> "Streak ended at ${s.ended} ${if (s.ended == 1) "day" else "days"}"
        else -> "No streak yet"
    }
    val needs = when {
        s.today.done && s.today.workout -> "Today counts, workout done"
        s.today.done -> "Today counts"
        else -> "Needs " + s.today.missing.joinToString(", ")
    }
    // One text, so at a large font size what today needs wraps to a second line instead of being cut off.
    val text = androidx.compose.ui.text.buildAnnotatedString {
        pushStyle(androidx.compose.ui.text.SpanStyle(color = if (s.days > 0) p.fg else p.fg2, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold))
        append(count)
        pop()
        append(" · $needs")
    }
    // The flame sits centered on the first line.
    val iconTop = with(LocalDensity.current) { ((Type.subhead.lineHeight.toDp() - 16.dp) / 2).coerceAtLeast(0.dp) }
    Row(modifier.semantics(mergeDescendants = true) { contentDescription = "$count. $needs." }) {
        Icon(Glyphs.flame, if (s.days > 0) p.accent else p.fg3, 16.dp, Modifier.padding(top = iconTop))
        Spacer(Modifier.width(Space.xs + 2.dp))
        androidx.compose.foundation.text.BasicText(text, style = Type.subhead.copy(color = p.fg2))
    }
}

/** Lucide icons (ISC) this file needs, path data copied from lucide-static 0.460.0, stroked at 2 on a 24 grid as in [Icons]. */
internal object Glyphs {
    private fun lucide(name: String, vararg paths: String): ImageVector =
        ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).apply {
            paths.forEach {
                addPath(PathParser().parsePathString(it).toNodes(), stroke = SolidColor(Color.Black), strokeLineWidth = 2f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round)
            }
        }.build()

    val flame = lucide(
        "flame",
        "M8.5 14.5A2.5 2.5 0 0 0 11 12c0-1.38-.5-2-1-3-1.072-2.143-.224-4.054 2-6 .5 2.5 2 4.9 4 6.5 2 1.6 3 3.5 3 5.5a7 7 0 1 1-14 0c0-1.153.433-2.294 1-3a2.5 2.5 0 0 0 2.5 2.5z",
    )
    val trophy = lucide(
        "trophy",
        "M6 9H4.5a2.5 2.5 0 0 1 0-5H6", "M18 9h1.5a2.5 2.5 0 0 0 0-5H18", "M4 22h16",
        "M10 14.66V17c0 .55-.47.98-.97 1.21C7.85 18.75 7 20.24 7 22", "M14 14.66V17c0 .55.47.98.97 1.21C16.15 18.75 17 20.24 17 22",
        "M18 2H6v7a6 6 0 0 0 12 0V2Z",
    )
}
