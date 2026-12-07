package dev.gzclp.tracker.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** WCAG minimums for all fourteen palettes, each mode in each tint, with Liquid Glass off and on: 4.5:1 for text, 3:1 for controls and chart marks. */
class PaletteContrastTest {
    private val flat = Palettes.all
    private val glass = flat.map { it.glassed }
    private val themes = flat + glass

    private fun Palette.check(what: String, fgColor: Color, bgColor: Color, min: Float) {
        val solid = if (fgColor.alpha < 1f) fgColor.compositeOver(bgColor) else fgColor
        val c = contrast(solid, bgColor)
        assertTrue("$id $what %.2f < $min".format(c), c >= min)
    }

    @Test fun coversEveryTheme() = assertEquals(2 * 2 * 7, themes.size)

    @Test fun textReadsOnEverySurface() {
        for (p in themes) for ((i, s) in p.surfaces.withIndex()) {
            for ((name, c) in listOf("fg" to p.fg, "fg2" to p.fg2, "fg3" to p.fg3, "accent" to p.accent, "red" to p.red)) p.check("$name on surface $i", c, s, 4.5f)
        }
    }

    @Test fun untrainedMusclesStandOffADarkPage() {
        for (p in themes.filter { it.dark }) p.check("untrained muscle", p.muscle, p.bg, 3f)
    }

    @Test fun textReadsOnFilledControls() {
        for (p in themes) {
            p.check("onAccent on accent", p.onAccent, p.accent, 4.5f)
            p.check("onRed on red", p.onRed, p.red, 4.5f)
        }
    }

    @Test fun currentSetReadsOnItsPill() {
        for (p in themes) {
            assertTrue("${p.id} step pill falls back to fill", p.stepPill != p.fill)
            for (s in p.surfaces) {
                val pill = p.stepPill.compositeOver(s)
                p.check("fg on the step pill", p.fg, pill, 4.5f)
                p.check("accent ring on the step pill", p.accent, pill, 3f)
            }
        }
    }

    @Test fun controlStatesAndChartMarksClearThreeToOne() {
        for (p in themes) for (s in listOf(p.bg, p.elevated)) {
            p.check("accent vs track", p.accent, p.fillPressed.compositeOver(s), 3f)
            p.check("fg2 chart series", p.fg2, s, 3f)
            p.check("fg3 chevron and bar", p.fg3, s, 3f)
            p.check("red check on its tint", p.red, p.red.copy(alpha = 0.18f).compositeOver(s), 3f)
            p.check("slider thumb edge", if (thumbRinged(p)) p.fg3 else Color.White, s, 3f)
        }
    }

    @Test fun liquidGlassReadsOverItsWorstBackdrop() = glass.forEach { p ->
        assertTrue("${p.id} chrome alpha ${p.chrome.alpha}", p.chrome.alpha < 0.96f)
        assertTrue("${p.id} card alpha ${p.card.alpha}", p.card.alpha <= 0.6f)
        for ((i, s) in p.surfaces.withIndex()) {
            p.check("fg on sheen over surface $i", p.fg, Color.White.copy(alpha = SHEEN).compositeOver(s), 4.5f)
            p.check("accent vs track over surface $i", p.accent, p.fillPressed.compositeOver(s), 3f)
        }
        assertTrue("${p.id} clear glass alpha ${p.thumb.alpha}", p.thumb.alpha < 1f)
        assertTrue("${p.id} stain alpha ${p.stain.alpha}", p.stain.alpha < 1f)
        assertTrue("${p.id} red stain alpha ${p.redStain.alpha}", p.redStain.alpha < 1f)
        for ((i, s) in p.surfaces.withIndex()) {
            val sheen = Color.White.copy(alpha = SHEEN)
            p.check("label on clear glass over surface $i", p.onThumb, sheen.compositeOver(p.thumb.compositeOver(s)), 4.5f)
            p.check("fg on clear glass over surface $i", p.fg, sheen.compositeOver(p.thumb.compositeOver(s)), 4.5f)
            p.check("onAccent on stained glass over surface $i", p.onAccent, sheen.compositeOver(p.stain.compositeOver(s)), 4.5f)
            p.check("onRed on red stained glass over surface $i", p.onRed, sheen.compositeOver(p.redStain.compositeOver(s)), 4.5f)
        }
    }

    @Test fun barsAreSeeThroughAndTheirLabelsReadOverWhatScrollsUnder() = glass.forEach { p ->
        assertTrue("${p.id} bar alpha ${p.bar.alpha} vs chrome ${p.chrome.alpha}", p.bar.alpha < p.chrome.alpha && p.bar.alpha >= CLEAREST_BAR / 100f)
        assertEquals(p.bg.copy(alpha = p.bar.alpha), p.bar)
        val walls = listOf(p.bg)
        val sheen = Color.White.copy(alpha = SHEEN)
        for (u in walls + walls.map { p.card.compositeOver(it) }) for (s in p.bar.compositeOver(u).let { listOf(it, sheen.compositeOver(it)) }) {
            p.check("tab label on the bar", p.fg2, s, 4.5f)
            p.check("current tab on its pill", p.fg, p.pill.compositeOver(s), 4.5f)
            p.check("segment label on the track", p.fg, p.fill.compositeOver(s), 4.5f)
            p.check("current segment on its pill", p.fg, p.pill.compositeOver(p.fill.compositeOver(s)), 4.5f)
        }
    }

    @Test fun theLiquidGlassThemesBarsAreSeeThrough() = assertTrue(Palettes.glass.bar.alpha <= 0.65f)

    @Test fun restingPillIsNeutralAndTheCurrentSegmentReadsOnIt() = themes.forEach { p ->
        assertEquals(p.fg.copy(alpha = p.pill.alpha), p.pill)
        assertTrue("${p.id} pill alpha ${p.pill.alpha}", p.pill.alpha in 0.055f..0.125f)
        for ((i, s) in p.surfaces.withIndex()) p.check("fg on the resting pill over surface $i", p.fg, p.pill.compositeOver(s), 4.5f)
    }

    @Test fun flatControlsKeepTheirSolidFills() = flat.forEach { p ->
        assertEquals(p.accent, p.stain)
        assertEquals(p.red, p.redStain)
        assertEquals(p.accent, p.thumb)
        assertEquals(p.onAccent, p.onThumb)
    }

    @Test fun tertiaryTextIsTheFaintestThatReads() = themes.forEach { p ->
        fun reads(a: Int) = p.surfaces.all { contrast(p.fg.copy(alpha = a / 100f).compositeOver(it), it) >= 4.5f }
        val scanned = (42..100).firstOrNull(::reads)?.let { it / 100f } ?: 1f
        assertEquals(p.id, scanned, p.fg3.alpha, 1 / 255f)
    }

    @Test fun kindDotsStandApartInEveryTheme() {
        for (p in themes) {
            val k = p.kinds
            val hues = listOf(k.lift, k.cardio, k.stretch)
            assertEquals("${p.id} kinds", 3, hues.distinct().size)
            for (c in hues) for (s in listOf(p.bg, p.elevated)) p.check("kind mark on surface", c, s, 3f)
        }
    }
}
