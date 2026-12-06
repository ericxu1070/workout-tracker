package dev.gzclp.tracker.ui

import android.content.Context
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.VibratorManager
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.animation.core.spring
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput

/**
 * What Loaded adds over Performance, one entry per effect, so any of them can be dropped by deleting its entry and the code that
 * asks for it. Performance has none of them; the squash-and-grow selector pill is in both.
 */
enum class Effect {
    /** A control sinks deeper under the finger and comes back without overshoot. */
    Sink,
    /** A logged set's check lands with a squash and a ring along its row. */
    PlateDrop,
    /** Haptics with mass: a rise on open, a thud on landing, ticks after a burst. */
    Feel,
    /** The rest bar is a channel of liquid that sloshes when the set lands and trembles in its last seconds. */
    RestLiquid,
    /** Starting a workout raises its exercises; ending it lands with the big thud, as does a finished stretch routine. */
    Bookends,
    /** Logged water pours from the cup into the day's ring. */
    WaterPour,
    /** A set that beats the lift's best lands harder, with a splash. */
    PrSplash,
    /** A new theme or motion mode spreads from the tap as a wave of color. */
    PaletteWipe,
    /** Swiped pages cross-fade as they slide: the one leaving dims as the one arriving comes up. */
    PageFade,
}

/** Every Loaded effect; the place to drop one. */
val LoadedEffects: Set<Effect> = Effect.entries.toSet()

/** The effects on: [LoadedEffects] in Loaded, none in Performance or while the system's Remove animations is on. */
/**
 * Whether Remove animations is off, read as Compose reads it (an unset scale is 1). ValueAnimator's own scale can sit at 0 after
 * the setting is deleted while Compose still animates, which turned Loaded off on a Galaxy S21 for no reason.
 */
fun animatorsEnabled(resolver: android.content.ContentResolver): Boolean =
    android.provider.Settings.Global.getFloat(resolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f) > 0f

fun effectsFor(loaded: Boolean, animatorsOn: Boolean): Set<Effect> = if (loaded && animatorsOn) LoadedEffects else emptySet()

/** The app's motion: which [Effect]s are on, the last [tap], and [feel] for their haptics. */
class Motion(val effects: Set<Effect>, val feel: Feel? = null) {
    /** Where the last finger came down, in the window: where a record's confetti and a palette wipe start. */
    var tap: Offset = Offset.Unspecified

    operator fun contains(e: Effect) = e in effects

    companion object {
        val Off = Motion(emptySet())
    }
}

val LocalMotion = staticCompositionLocalOf { Motion.Off }

/** Whether Loaded's [e] is on here. */
@Composable
@ReadOnlyComposable
fun loaded(e: Effect): Boolean = e in LocalMotion.current

/** A rise: fast out of the gate and just past full size, as something lifted toward the viewer. */
fun <T> riseSpring() = spring<T>(dampingRatio = 0.72f, stiffness = 380f)

/**
 * An exercise's page growing out of its row and back, in both modes, and the figure riding with it: critically damped, so it
 * never passes the frame it lands on: 90% there in 0.22 s and settled by 0.4 s, as Apple's zoom.
 */
fun <T> zoomSpring() = spring<T>(dampingRatio = 1f, stiffness = 300f)

/** How long a popped screen or a closed sheet takes to land, when its thud plays. */
const val DROP_LAND_MS = 200L

/** The big landing, a workout's end: a thud with its tail. */
fun Motion.touchdown() {
    if (Effect.Bookends !in effects) return
    feel?.touchdown()
}

/** A landing's spring: quick, with one small overshoot, for things set down rather than tapped. */
fun <T> landSpring() = spring<T>(dampingRatio = 0.6f, stiffness = 500f)

/** Watches every finger that comes down, without taking it, so an effect knows where it was tapped. */
fun Modifier.watchTaps(m: Motion): Modifier = pointerInput(m) {
    awaitPointerEventScope {
        while (true) {
            val e = awaitPointerEvent(PointerEventPass.Initial)
            e.changes.firstOrNull { it.pressed && !it.previousPressed }?.let { m.tap = it.position }
        }
    }
}

/**
 * Haptics with mass: [lift] as something rises, [land] as it lands (heavier for heavier things), [rings] after a burst.
 * Uses the vibrator's primitives where the motor has them, the view's standard haptics otherwise, and nothing with touch feedback off.
 */
class Feel(private val context: Context, private val view: View) {
    private val vibrator = context.getSystemService(VibratorManager::class.java)?.defaultVibrator
    private val primitives = vibrator?.areAllPrimitivesSupported(
        VibrationEffect.Composition.PRIMITIVE_QUICK_RISE, VibrationEffect.Composition.PRIMITIVE_THUD, VibrationEffect.Composition.PRIMITIVE_TICK,
    ) == true

    private fun enabled() = Settings.System.getInt(context.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1) != 0

    private fun play(fallback: Int, build: VibrationEffect.Composition.() -> Unit) {
        if (!enabled()) return
        val v = vibrator
        if (!primitives || v == null) {
            view.performHapticFeedback(fallback)
            return
        }
        val effect = VibrationEffect.startComposition().apply(build).compose()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) v.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        else @Suppress("DEPRECATION") v.vibrate(effect)
    }

    fun lift() = play(HapticFeedbackConstants.CONTEXT_CLICK) { addPrimitive(VibrationEffect.Composition.PRIMITIVE_QUICK_RISE, 0.35f) }

    /** [weight] 0 to 1: a set is light, a sheet medium, a workout's end heavy. */
    fun land(weight: Float) = play(if (weight > 0.6f) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.CLOCK_TICK) {
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_THUD, weight.coerceIn(0.1f, 1f))
    }

    /** Two landings, the second a beat after: a record. */
    fun double() = play(HapticFeedbackConstants.CONFIRM) {
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_THUD, 0.8f)
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_THUD, 1f, 90)
    }

    /** The big landing: a full thud, then a tail of fading ticks. */
    fun touchdown() = play(HapticFeedbackConstants.CONFIRM) {
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_THUD, 1f)
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.5f, 140)
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.3f, 180)
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.15f, 220)
    }

    /** A burst's tail: three fading ticks. */
    fun rings() = play(HapticFeedbackConstants.CLOCK_TICK) {
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.5f, 120)
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.3f, 160)
        addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.15f, 200)
    }
}
