package dev.gzclp.tracker.ui

import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.performClick
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration

/**
 * Lets [ms] pass on both clocks a tap reads: the screen's frame clock and [android.os.SystemClock], which [once] reads and which
 * Robolectric does not move with the frame clock. A test that taps one logging button twice lets [ONCE_MS] pass between the taps.
 */
fun ComposeTestRule.passTime(ms: Long) {
    ShadowSystemClock.advanceBy(Duration.ofMillis(ms))
    mainClock.advanceTimeBy(ms)
}

/** Taps [first], lets [gapMs] pass, then taps [second]: the node under the same finger once the first tap has redrawn the screen. */
fun ComposeTestRule.tapTwice(first: () -> SemanticsNodeInteraction, second: () -> SemanticsNodeInteraction, gapMs: Long = 150) {
    first().performClick()
    passTime(gapMs)
    second().performClick()
    waitForIdle()
}
