package dev.gzclp.tracker

import android.animation.ValueAnimator
import android.view.animation.PathInterpolator
import android.window.SplashScreenView

/**
 * Hands this launch screen over to the first frame, which is already drawn under it: the ε grows a little as the screen fades to the
 * app, or the screen drops at once when the system has animations off.
 */
fun SplashScreenView.leave() {
    if (!ValueAnimator.areAnimatorsEnabled()) return remove()
    val ease = PathInterpolator(0.32f, 0.72f, 0f, 1f)
    iconView?.animate()?.scaleX(1.08f)?.scaleY(1.08f)?.setDuration(250)?.setInterpolator(ease)
    animate().alpha(0f).setDuration(250).setInterpolator(ease).withEndAction { remove() }
}

/** Whether this process has shown a screen yet, so only a cold start plays the launch animation. */
object Launch {
    internal var shown = false

    /** True for the first activity of this process, false for every warm start after it. */
    fun cold(): Boolean = !shown.also { shown = true }
}
