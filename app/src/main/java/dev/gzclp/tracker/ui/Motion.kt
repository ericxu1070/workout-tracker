package dev.gzclp.tracker.ui

import androidx.compose.animation.core.spring
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput

/**
 * Whether Remove animations is off, read as Compose reads it (an unset scale is 1). ValueAnimator's own scale can sit at 0 after
 * the setting is deleted while Compose still animates.
 */
fun animatorsEnabled(resolver: android.content.ContentResolver): Boolean =
    android.provider.Settings.Global.getFloat(resolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f) > 0f

/** The app's motion: the last [tap]. */
class Motion {
    /** Where the last finger came down, in the window: where a record's confetti starts. */
    var tap: Offset = Offset.Unspecified
}

val LocalMotion = staticCompositionLocalOf { Motion() }

/**
 * An exercise's page growing out of its row and back, and the figure riding with it: critically damped, so it
 * never passes the frame it lands on: 90% there in 0.22 s and settled by 0.4 s, as Apple's zoom.
 */
fun <T> zoomSpring() = spring<T>(dampingRatio = 1f, stiffness = 300f)

/** Watches every finger that comes down, without taking it, so an effect knows where it was tapped. */
fun Modifier.watchTaps(m: Motion): Modifier = pointerInput(m) {
    awaitPointerEventScope {
        while (true) {
            val e = awaitPointerEvent(PointerEventPass.Initial)
            e.changes.firstOrNull { it.pressed && !it.previousPressed }?.let { m.tap = it.position }
        }
    }
}
