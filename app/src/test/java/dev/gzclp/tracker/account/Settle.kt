package dev.gzclp.tracker.account

import android.os.Looper
import org.robolectric.Shadows.shadowOf
import java.util.concurrent.TimeUnit

/**
 * Until two passes in a row find [done] true, a pass being: run what is due on the main thread, then everything queued on the
 * account's one thread ([AccountModel.net]), then the main thread again for what those requests posted. A request that goes out
 * late is still seen, so a check that nothing was sent cannot pass because it looked too soon. Fails after 5 seconds.
 * The UI tests' version, which lets the screen go idle instead, is `dev.gzclp.tracker.ui.settle`.
 */
fun AccountModel.settle(done: () -> Boolean = { true }) {
    val until = System.currentTimeMillis() + 5000
    var clear = 0
    while (clear < 2) {
        shadowOf(Looper.getMainLooper()).idle()
        net.submit {}.get(5, TimeUnit.SECONDS)
        shadowOf(Looper.getMainLooper()).idle()
        clear = if (done()) clear + 1 else 0
        check(System.currentTimeMillis() < until) { "Still waiting: $ui ${social.ui} ${challenges.ui}" }
        if (clear == 0) Thread.sleep(5)
    }
}
