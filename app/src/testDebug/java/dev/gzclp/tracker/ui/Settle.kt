package dev.gzclp.tracker.ui

import androidx.compose.ui.test.junit4.ComposeTestRule
import dev.gzclp.tracker.account.AccountModel
import java.util.concurrent.TimeUnit

/**
 * Until two passes in a row find [idle] true, a pass being: run everything queued on the account's one thread ([AccountModel.net]),
 * then let the screen go idle. [idle] holds the loading and busy flags the test cares about. A request that sets no flag (a friend's
 * page, [dev.gzclp.tracker.account.SocialModel.openFriend]; a challenge's board, [dev.gzclp.tracker.account.ChallengesModel.open]; a
 * backup on its own, [AccountModel.backUp] with `byUser` false) is waited for because it runs on that thread. A page's effect often
 * queues its read during a pass's idle, after that pass's drain: the second pass runs it and puts its result on screen.
 *
 * Not covered: a request queued only when another unflagged request's result is applied needs one more pass; a request a main-thread
 * timer has not queued yet ([AccountModel.QUIET_MS], [AccountModel.RETRY_MS]) is not seen; a request held on that thread past 5 seconds
 * (a test's latch) fails the wait instead of being waited for, so a test calls this only once it lets the request go.
 */
fun ComposeTestRule.settle(account: AccountModel, idle: () -> Boolean) {
    val until = System.currentTimeMillis() + 5000
    var clear = 0
    while (clear < 2) {
        account.net.submit {}.get(5, TimeUnit.SECONDS)
        waitForIdle()
        clear = if (idle()) clear + 1 else 0
        check(System.currentTimeMillis() < until) { "Still busy: ${account.ui} ${account.social.ui} ${account.challenges.ui}" }
        if (clear == 0) Thread.sleep(5)
    }
}
