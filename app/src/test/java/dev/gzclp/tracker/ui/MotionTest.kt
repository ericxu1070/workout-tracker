package dev.gzclp.tracker.ui

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MotionTest {
    @Test fun loadedTurnsEveryEffectOnAndPerformanceOrRemoveAnimationsNone() {
        assertEquals(LoadedEffects, effectsFor(loaded = true, animatorsOn = true))
        assertEquals(emptySet<Effect>(), effectsFor(loaded = false, animatorsOn = true))
        assertEquals(emptySet<Effect>(), effectsFor(loaded = true, animatorsOn = false))
    }

    @Test fun aPageFadesOnlyOnceItIsWellOnItsWay() {
        assertEquals(1f, pageAlpha(0f))
        assertTrue(pageAlpha(0.5f) >= 0.75f)
        assertEquals(0f, pageAlpha(1f))
        assertEquals(0f, pageAlpha(2f))
    }

    @Test fun aZoomedPageIsItsRowAtTheStartTheScreenAtTheEndAndAlwaysTheFramesShape() {
        val whole = Rect(0f, 0f, 1080f, 2340f)
        val row = Rect(42f, 900f, 1038f, 1089f)
        val start = zoomFrame(0f, row, whole, 36f)
        assertEquals(row, start.frame)
        assertEquals(row.width / whole.width, start.scale, 1e-4f)
        assertEquals(36f, start.corner)
        val end = zoomFrame(1f, row, whole, 36f)
        assertEquals(whole, end.frame)
        assertEquals(1f, end.scale)
        assertEquals(0f, end.corner)
        // Between, the frame holds both ends' edges in proportion, and the page's width is always the frame's.
        val mid = zoomFrame(0.5f, row, whole, 36f)
        assertEquals(Rect(21f, 450f, 1059f, 1714.5f), mid.frame)
        assertEquals(mid.frame.width, whole.width * mid.scale, 1e-3f)
    }

    @Test fun aZoomedPageShowsOnlyOnceItHasGrownAWayAndItsFallbackIsTheMiddle() {
        assertEquals(0f, zoomAlpha(0f))
        assertEquals(1f, zoomAlpha(0.3f))
        assertEquals(1f, zoomAlpha(1f))
        val f = zoomFallback(Rect(0f, 0f, 1000f, 2000f))
        assertEquals(Offset(500f, 1000f), f.center)
        assertEquals(850f, f.width, 1e-3f)
        assertEquals(1700f, f.height, 1e-3f)
    }
}
