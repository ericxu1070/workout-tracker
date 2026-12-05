package dev.gzclp.tracker.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cbrt
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.pow
import kotlin.math.sin

/**
 * Color tokens only: every theme shares the same components and layout.
 * Every text token (fg, fg2, fg3, accent, red) reads at 4.5:1 on every one of [surfaces]; PaletteContrastTest holds each theme to it.
 */
data class Palette(
    val id: String,
    val name: String,
    val dark: Boolean,
    val bg: Color,
    val elevated: Color,
    val fg: Color,
    val fg2: Color,
    val accent: Color,
    val onAccent: Color,
    val red: Color,
    /** A selected chip's fill, which [onThumb] labels sit on: the accent; in Liquid Glass, the clear glass every neutral control is made of. */
    val thumb: Color = accent,
    /** Liquid Glass: see-through bars, sheets and controls over the same flat [bg] page. */
    val glass: Boolean = false,
    /** Liquid Glass bars' and sheets' alpha, fitted by [glassed]. */
    val chromeAlpha: Float = 1f,
    /** How [thumb] is painted, resting and lifted under a finger. */
    val thumbPainter: ThumbPainter = SolidThumb,
) {
    /**
     * This theme in Liquid Glass: its own flat page, bars at [CLEAREST_CHROME], and fg, fg2, accent and red each lifted
     * toward the extreme just enough to read at 4.5:1 over everything [glassSurfaces] names, fg with tertiary text's alpha so the ladder keeps its steps.
     * Where no lift reaches, the bars go more opaque. One instance per theme: every token search keys on it.
     * Lifts and bar alpha are bisected, since each step toward the extreme only adds contrast: a linear search held a phone's first frame for a second or two.
     */
    val glassed: Palette by lazy {
        if (glass) return@lazy this
        val toward = if (dark) Color.White else Color.Black
        // Opaque text against surfaces whose luminance is worked out once: a luminance costs a few hundred nanoseconds and this runs on the first frame.
        fun reads(c: Color, lums: List<Float>) = c.luminance().let { l -> lums.all { ratio(l, it) >= 4.5f } }
        fun lift(c: Color, ok: (Color) -> Boolean): Color? {
            fun at(i: Int) = Color(lerp(c, toward, i / 100f).toArgb())
            return if (ok(at(100))) at(least(0, 100) { ok(at(it)) }) else null
        }
        fun attempt(a: Int): Palette? {
            val lit = copy(id = "$id-glass", glass = true, chromeAlpha = a / 100f, thumbPainter = GlassThumb)
            val sheen = Color.White.copy(alpha = SHEEN)
            val clear = clearGlass(dark)
            val tertiary = maxOf(fg3.alpha, 0.75f)
            // fg tints the fills it sits on, so each candidate is held to the surfaces it makes: as tertiary text, and as a label under
            // a control's sheen on its own fill or on clear glass.
            val f = lift(fg) { c ->
                val l = c.luminance()
                lit.copy(fg = c).surfaces.all { s ->
                    val ls = s.luminance()
                    ratio(l, sheen.compositeOver(s).luminance()) >= 4.5f && ratio(l, sheen.compositeOver(clear.compositeOver(s)).luminance()) >= 4.5f &&
                        ratio(c.copy(alpha = tertiary).compositeOver(s).luminance(), ls) >= 4.5f
                }
            } ?: return null
            val lums = lit.copy(fg = f).surfaces.map { it.luminance() }
            val f2 = lift(fg2) { reads(it, lums) } ?: return null
            val ac = lift(accent) { reads(it, lums) } ?: return null
            // A destructive button's label reads on its red at the top of the sheen.
            val r = lift(red) { reads(it, lums) && contrast(lit.onRed, sheen.compositeOver(it)) >= 4.5f } ?: return null
            return lit.copy(
                fg = f, fg2 = f2, accent = ac, red = r, thumb = clear,
                onAccent = if (contrast(Color.Black, ac) >= contrast(Color.White, ac)) Color.Black else Color.White,
            ).takeIf { it.textReads() }
        }
        if (attempt(100) == null) return@lazy copy(id = "$id-glass", glass = true, thumb = clearGlass(dark), thumbPainter = GlassThumb)
        // The clearest bars that read.
        attempt(least(CLEAREST_CHROME, 100) { attempt(it) != null })!!
    }
    fun withGlass(on: Boolean) = if (on) glassed else this
    /**
     * Text reads on every glass surface, a filled control's label under its sheen too (on its own fill, on clear glass, and on
     * a [stain]ed or [redStain]ed button), and a switch stands off its track.
     */
    private fun textReads() = surfaces.all { s ->
        val sheen = Color.White.copy(alpha = SHEEN)
        listOf(fg, fg2, fg3, accent, red).all { contrast(it.compositeOver(s), s) >= 4.5f } &&
            contrast(fg, sheen.compositeOver(s)) >= 4.5f && contrast(accent, fillPressed.compositeOver(s)) >= 3f &&
            contrast(fg, sheen.compositeOver(thumb.compositeOver(s))) >= 4.5f &&
            contrast(onAccent, sheen.compositeOver(stain.compositeOver(s))) >= 4.5f && contrast(onRed, sheen.compositeOver(redStain.compositeOver(s))) >= 4.5f
    }
    /**
     * Labels on [thumb]: [onAccent] on a flat theme's accent pill; [fg] on Liquid Glass's clear one, which no colored label clears
     * 4.5:1 on over bright content, so glass chips go monochrome.
     */
    val onThumb: Color get() = if (glass) fg else onAccent
    /** A primary button's fill: the accent, or in Liquid Glass the accent stained into the glass ([stained]). */
    val stain: Color by lazy { stained(accent, onAccent) }
    /** A destructive button's fill: [red], stained into the glass in Liquid Glass. */
    val redStain: Color by lazy { stained(red, onRed) }
    /** [c] at the lowest alpha down to [CLEAREST_STAIN] on which [label] under the sheen reads at 4.5:1 over every one of [surfaces]. */
    private fun stained(c: Color, label: Color): Color {
        if (!glass) return c
        val l = label.luminance()
        fun reads(a: Int) = c.copy(alpha = a / 100f).let { t -> surfaces.all { ratio(l, Color.White.copy(alpha = SHEEN).compositeOver(t.compositeOver(it)).luminance()) >= 4.5f } }
        return if (reads(100)) c.copy(alpha = least(CLEAREST_STAIN, 100, ::reads) / 100f) else c
    }

    /** A card's fill: [elevated], or in Liquid Glass a translucent pane of it over the page, with no lit edge, since glass is not the content. */
    val card: Color get() = if (glass) elevated.copy(alpha = 0.6f) else elevated
    /** Liquid Glass sheets and the undo bar, which carry running text: [bg] at [chromeAlpha], over whatever is blurred behind them. */
    val chrome: Color get() = bg.copy(alpha = chromeAlpha)
    /**
     * Liquid Glass's tab bar and the switch floating over pages: see-through, [bg] at the clearest alpha from [CLEAREST_BAR] up at which
     * their labels read at 4.5:1 under the sheen over what scrolls under them most, the page and cards ([panes]), blurred.
     * Brighter blocks passing under (an accent button, a red pill) can dip below that; [halo] holds the labels over them.
     */
    val bar: Color by lazy {
        val sheen = Color.White.copy(alpha = SHEEN)
        fun reads(a: Int) = bg.copy(alpha = a / 100f).let { t ->
            panes.flatMap { u -> t.compositeOver(u).let { listOf(it, sheen.compositeOver(it)) } }.all { s ->
                // A tab's icon and label, the current one's on its pill; a segment's label on the track, the current one's on its pill.
                val track = fill.compositeOver(s)
                contrast(fg2, s) >= 4.5f && contrast(fg, pill.compositeOver(s)) >= 4.5f &&
                    contrast(fg, track) >= 4.5f && contrast(fg, pill.compositeOver(track)) >= 4.5f
            }
        }
        bg.copy(alpha = if (reads(100)) least(CLEAREST_BAR, 100, ::reads) / 100f else 1f)
    }
    /** Tertiary text and icons: the faintest [fg] that still reads at 4.5:1 on every surface. */
    val fg3: Color by lazy {
        fun reads(a: Int) = fg.copy(alpha = a / 100f).let { c -> surfaces.all { contrast(c.compositeOver(it), it) >= 4.5f } }
        if (reads(100)) fg.copy(alpha = least(42, 100, ::reads) / 100f) else fg
    }
    /**
     * An untrained muscle on the muscle map, and skin: a step from [bg] toward [fg]. In a dark theme it is the faintest step at 3:1
     * on [bg], as a figure has to be, since a fainter one sinks into the page.
     */
    val muscle: Color by lazy {
        if (!dark) lerp(bg, fg, 0.12f) else lerp(bg, fg, least(16, 100) { contrast(lerp(bg, fg, it / 100f), bg) >= 3f } / 100f)
    }
    /** Day marks for lifting, cardio and stretching, fitted to this theme's surfaces. */
    val kinds: KindColors by lazy { kindColors(bg, elevated, fg) }
    /**
     * The pill behind the set being worked on: the strongest accent tint up to 18% on which fg reads at 4.5:1
     * and the accent ring at 3:1, over every one of [surfaces]. Controls on it stay opaque, so their text keeps its contrast.
     */
    val stepPill: Color by lazy {
        (18 downTo 6).map { accent.copy(alpha = it / 100f) }.firstOrNull { tint ->
            surfaces.all { s -> tint.compositeOver(s).let { contrast(fg, it) >= 4.5f && contrast(accent, it) >= 3f } }
        } ?: fill
    }
    /** Text and icons on a [red] fill; red reads at 4.5:1 on both, so either reads on red. */
    val onRed: Color get() = if (dark) bg else elevated
    /** The page, and a card over it. */
    private val panes: List<Color> by lazy { listOf(bg, card.compositeOver(bg)) }
    /** Every background text sits on: the page, the sheet or card, and a [fill]-tinted control on each; in Liquid Glass, the worst case behind each pane. */
    val surfaces: List<Color> by lazy { if (glass) glassSurfaces(chrome) else surfaces(bg, elevated, fg) }
    val separator: Color get() = fg.copy(alpha = 0.10f)
    val fill: Color get() = fg.copy(alpha = 0.07f)
    val fillPressed: Color get() = fg.copy(alpha = 0.14f)
    /**
     * A tab bar's or segmented control's resting pill: a neutral highlight one shade off its bar, lighter on a dark bar, grayer on a
     * light one; the strongest up to 12% on which fg reads at 4.5:1 over every one of [surfaces], a control's track among them.
     */
    val pill: Color by lazy {
        (12 downTo 6).map { fg.copy(alpha = it / 100f) }.firstOrNull { t -> surfaces.all { contrast(fg, t.compositeOver(it)) >= 4.5f } }
            ?: fg.copy(alpha = 0.06f)
    }
    val scrim: Color get() = Color.Black.copy(alpha = if (dark) 0.55f else 0.30f)

    /**
     * The page, cards over it, and [bar] over both
     * plus whatever bright content can scroll under a bar (accent and red pills, white knobs and photos), cards on those
     * bars, and a [fill] on each.
     */
    private fun glassSurfaces(bar: Color): List<Color> {
        val bars = (panes + listOf(accent, red, Color.White, Color.Black)).map { bar.compositeOver(it) }
        val all = panes + bars + bars.map { card.compositeOver(it) }
        return all + all.map { fill.compositeOver(it) }
    }
}

/** Light, Dark, or following the phone. */
enum class Mode { Light, Dark, System }

/** A theme's color: every page is tinted toward [hue] (Oklch degrees) and the accent is drawn from it. Graphite has none: plain Light and Dark. */
enum class Tint(val hue: Float?) { Graphite(null), Blue(260f), Purple(305f), Pink(355f), Orange(60f), Green(155f), Teal(205f) }

/** Settings, Appearance's theme: a mode and a tint. */
data class Theme(val mode: Mode, val tint: Tint) {
    /** The Settings row's value, as "Dark · Blue". */
    val label: String get() = "${mode.name} · ${tint.name}"

    companion object {
        /** A fresh install's theme, the nearest to Tokyo Night, the old default. */
        val DEFAULT = Theme(Mode.Dark, Tint.Blue)
    }
}

object Palettes {
    val dark = Palette("dark-graphite", "Dark · Graphite", true, Color(0xFF000000), Color(0xFF1C1C1E), Color(0xFFF5F5F7), Color(0xFFA1A1A6), Color(0xFF2A94FF), Color(0xFF000000), Color(0xFFFF584E))
    val light = Palette("light-graphite", "Light · Graphite", false, Color(0xFFF2F2F7), Color(0xFFFFFFFF), Color(0xFF1C1C1E), Color(0xFF65656A), Color(0xFF0062CC), Color(0xFFFFFFFF), Color(0xFFCE0014))

    /**
     * Each mode's rule, as Oklch lightness and chroma at the tint's hue: page, card, text, secondary text, accent.
     * Secondary text, the accent and red are then lifted until they read; red is Graphite's.
     */
    private val darkRule = listOf(0.21f to 0.028f, 0.275f to 0.036f, 0.9f to 0.03f, 0.76f to 0.035f, 0.74f to 0.15f)
    private val lightRule = listOf(0.955f to 0.012f, 0.995f to 0.003f, 0.24f to 0.03f, 0.47f to 0.03f, 0.53f to 0.16f)

    /** One instance per mode and tint, built when first shown, since every token search keys on the instance. */
    private val made = Tint.entries.map { t -> listOf(true, false).map { d -> lazy { tinted(d, t) } } }

    fun of(dark: Boolean, tint: Tint): Palette = made[tint.ordinal][if (dark) 0 else 1].value

    /** All fourteen, dark and light for each tint. */
    val all: List<Palette> get() = Tint.entries.flatMap { listOf(of(true, it), of(false, it)) }

    /** Dark and Blue, the default. */
    val darkBlue: Palette get() = of(true, Tint.Blue)
    val darkGreen: Palette get() = of(true, Tint.Green)
    /** Dark and Blue in Liquid Glass. */
    val glass: Palette get() = darkBlue.glassed

    fun resolve(theme: Theme, systemDark: Boolean) = of(
        when (theme.mode) {
            Mode.Light -> false
            Mode.Dark -> true
            Mode.System -> systemDark
        },
        theme.tint,
    )

    private fun tinted(isDark: Boolean, tint: Tint): Palette {
        val base = if (isDark) dark else light
        val h = tint.hue ?: return base
        val (bg, elevated, fg, fg2, accent) = (if (isDark) darkRule else lightRule).map { (l, c) -> oklch(l, c, h) }
        val on = surfaces(bg, elevated, fg)
        val toward = if (isDark) Color.White else Color.Black
        val ac = readable(accent, on, toward)
        return Palette(
            "${if (isDark) "dark" else "light"}-${tint.name.lowercase()}", "${if (isDark) "Dark" else "Light"} · ${tint.name}", isDark, bg, elevated, fg,
            readable(fg2, on, fg), ac, if (contrast(Color.Black, ac) >= contrast(Color.White, ac)) Color.Black else Color.White, readable(base.red, on, toward),
        )
    }

    /**
     * The theme each id saved before themes were a mode and a tint becomes: Omarchy themes keep their lightness and take the
     * tint nearest their accent's hue ([nearest]).
     */
    val saved: Map<String, Theme> = mapOf(
        "light" to Theme(Mode.Light, Tint.Graphite), "dark" to Theme(Mode.Dark, Tint.Graphite), "system" to Theme(Mode.System, Tint.Graphite),
        "tokyo" to Theme(Mode.Dark, Tint.Blue), "midnight" to Theme(Mode.Dark, Tint.Blue), "jade" to Theme(Mode.Dark, Tint.Green),
        "catppuccin-latte" to Theme(Mode.Light, Tint.Blue), "catppuccin" to Theme(Mode.Dark, Tint.Blue), "city-783" to Theme(Mode.Dark, Tint.Pink),
        "deep-ocean" to Theme(Mode.Dark, Tint.Teal), "desert-dusk" to Theme(Mode.Dark, Tint.Orange), "ethereal" to Theme(Mode.Dark, Tint.Blue),
        "everforest" to Theme(Mode.Dark, Tint.Teal), "flexoki-light" to Theme(Mode.Light, Tint.Blue), "gruvbox" to Theme(Mode.Dark, Tint.Green),
        "hackerman" to Theme(Mode.Dark, Tint.Green), "kanagawa" to Theme(Mode.Dark, Tint.Graphite), "last-horizon" to Theme(Mode.Dark, Tint.Graphite),
        "lumon" to Theme(Mode.Dark, Tint.Blue), "lupine" to Theme(Mode.Light, Tint.Blue), "matte-black" to Theme(Mode.Dark, Tint.Orange),
        "miasma" to Theme(Mode.Dark, Tint.Green), "nord" to Theme(Mode.Dark, Tint.Blue), "retro-82" to Theme(Mode.Dark, Tint.Orange),
        "ristretto" to Theme(Mode.Dark, Tint.Orange), "rose-pine" to Theme(Mode.Light, Tint.Teal), "solitude" to Theme(Mode.Dark, Tint.Graphite),
        "starship" to Theme(Mode.Dark, Tint.Orange), "vantablack" to Theme(Mode.Dark, Tint.Graphite), "white" to Theme(Mode.Light, Tint.Graphite),
    )

    /**
     * An old saved theme id as a mode and a tint. The Laptop theme reads its cached copy of the laptop's file ([laptop], in
     * omarchy-theme.toml's format) for its mode and accent; anything unknown becomes the default, as it fell back to Tokyo Night.
     */
    fun migrate(id: String, laptop: String?): Theme {
        saved[id]?.let { return it }
        if (id != "laptop" || laptop == null) return Theme.DEFAULT
        val kv = Regex("""(?m)^\s*(\w+)\s*=\s*"([^"]*)"""").findAll(laptop).associate { it.groupValues[1] to it.groupValues[2] }
        val accent = kv["accent"]?.takeIf { Regex("#[0-9a-fA-F]{6}").matches(it) }?.let { Color(("FF" + it.drop(1)).toLong(16)) }
        return Theme(if (kv["mode"] == "light") Mode.Light else Mode.Dark, accent?.let(::nearest) ?: Theme.DEFAULT.tint)
    }

    /** The tint whose hue is nearest [accent]'s; Graphite when [accent] is a gray, below [GRAY] Oklch chroma. */
    fun nearest(accent: Color): Tint {
        fun lin(v: Float) = if (v <= 0.04045f) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4)
        val (r, g, b) = listOf(accent.red, accent.green, accent.blue).map(::lin)
        val l = cbrt(0.4122214708 * r + 0.5363288310 * g + 0.0514459929 * b)
        val m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        val s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        val a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        val bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        if (hypot(a, bb) < GRAY) return Tint.Graphite
        val h = (Math.toDegrees(atan2(bb, a)) + 360) % 360
        return Tint.entries.filter { it.hue != null }.minBy { t -> abs(h - t.hue!!).let { minOf(it, 360 - it) } }
    }

    /** Below this Oklch chroma an accent counts as gray: Kanagawa's (0.039) and Last Horizon's (0.037) do, Gruvbox's (0.055) does not. */
    private const val GRAY = 0.045
}

/** An sRGB color from Oklch lightness, chroma and hue in degrees, clipped to the gamut and snapped to 8 bits. */
fun oklch(l: Float, c: Float, h: Float): Color {
    val a = c * cos(Math.toRadians(h.toDouble()))
    val b = c * sin(Math.toRadians(h.toDouble()))
    val x = (l + 0.3963377774 * a + 0.2158037573 * b).pow(3)
    val m = (l - 0.1055613458 * a - 0.0638541728 * b).pow(3)
    val s = (l - 0.0894841775 * a - 1.2914855480 * b).pow(3)
    fun g(v: Double) = (if (v <= 0.0031308) 12.92 * v else 1.055 * v.pow(1 / 2.4) - 0.055).coerceIn(0.0, 1.0).toFloat()
    return Color(Color(g(4.0767416621 * x - 3.3077115913 * m + 0.2309699292 * s), g(-1.2684380046 * x + 2.6097574011 * m - 0.3413193965 * s), g(-0.0041960863 * x - 0.7034186147 * m + 1.7076147010 * s)).toArgb())
}

/** [c] when it reads at 4.5:1 on every one of [on]; otherwise the nearest blend toward [toward] that does, snapped to 8 bits. */
private fun readable(c: Color, on: List<Color>, toward: Color): Color =
    (0..100).asSequence().map { Color(lerp(c, toward, it / 100f).toArgb()) }.firstOrNull { s -> on.all { contrast(s, it) >= 4.5f } } ?: toward

/** The clearest Liquid Glass bars get, in percent: the alpha the Liquid Glass theme was tuned with. */
const val CLEAREST_CHROME = 82

/**
 * The clearest Liquid Glass's tab bar and floating switch get, in percent: frosted enough that a list passing under them is shapes,
 * not words to read. At 30 the rows under the tab bar stayed legible and pulled the eye from the bar's own labels.
 */
const val CLEAREST_BAR = 60

/** The clearest a stained button gets, in percent: below this, over dark glass, it reads as dimmed, like a disabled button. */
const val CLEAREST_STAIN = 85

/** Liquid Glass's clear control, a frost over whatever is behind it: faint on dark glass, a brighter sheet on light glass, as iOS's. */
fun clearGlass(dark: Boolean) = Color.White.copy(alpha = if (dark) 0.14f else 0.6f)

fun surfaces(bg: Color, elevated: Color, fg: Color): List<Color> =
    listOf(bg, elevated, fg.copy(alpha = 0.07f).compositeOver(bg), fg.copy(alpha = 0.07f).compositeOver(elevated))

/** The least of [lo]..[hi] at which [ok] holds, given it holds at [hi] and, once it holds, holds above too. */
private fun least(lo: Int, hi: Int, ok: (Int) -> Boolean): Int {
    var no = lo - 1
    var yes = hi
    while (yes - no > 1) (no + yes).div(2).let { if (ok(it)) yes = it else no = it }
    return yes
}

/** WCAG contrast ratio, 1 to 21. */
fun contrast(a: Color, b: Color): Float = ratio(a.luminance(), b.luminance())

private fun ratio(a: Float, b: Float) = (maxOf(a, b) + 0.05f) / (minOf(a, b) + 0.05f)

val LocalPalette = staticCompositionLocalOf { Palettes.darkBlue }

@Composable
fun GzTheme(palette: Palette, content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalPalette provides palette, content = content)

/** iOS phone type ladder; weights 400/600/700 only. */
object Type {
    private val tnum = "tnum"
    val largeTitle = TextStyle(fontSize = 34.sp, fontWeight = FontWeight.Bold, lineHeight = 40.sp, letterSpacing = (-0.022).em)
    val title1 = TextStyle(fontSize = 28.sp, fontWeight = FontWeight.Bold, lineHeight = 34.sp, letterSpacing = (-0.019).em, fontFeatureSettings = tnum)
    val title2 = TextStyle(fontSize = 22.sp, fontWeight = FontWeight.Bold, lineHeight = 28.sp, letterSpacing = (-0.015).em)
    val title3 = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.SemiBold, lineHeight = 25.sp, letterSpacing = (-0.01).em)
    val headline = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, lineHeight = 22.sp, letterSpacing = (-0.005).em)
    val body = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Normal, lineHeight = 22.sp)
    val subhead = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Normal, lineHeight = 20.sp)
    val footnote = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Normal, lineHeight = 18.sp)
    val caption = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Normal, lineHeight = 16.sp, letterSpacing = 0.01.em)
    val display = TextStyle(fontSize = 64.sp, fontWeight = FontWeight.SemiBold, lineHeight = 72.sp, letterSpacing = (-0.02).em, fontFeatureSettings = tnum)

    fun TextStyle.tabular() = copy(fontFeatureSettings = tnum)
}

object Space {
    val xs = 4.dp; val sm = 8.dp; val md = 12.dp; val lg = 16.dp; val xl = 20.dp; val xxl = 24.dp; val x3 = 32.dp; val x4 = 48.dp
}

object Radius {
    val sm = 6.dp; val md = 10.dp; val lg = 14.dp; val xl = 20.dp
}
