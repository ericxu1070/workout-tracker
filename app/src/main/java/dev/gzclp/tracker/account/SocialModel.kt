package dev.gzclp.tracker.account

import android.content.SharedPreferences
import android.os.Handler
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.gzclp.tracker.ui.SocialBusy
import dev.gzclp.tracker.ui.SocialProblem
import dev.gzclp.tracker.ui.SocialUi
import java.time.OffsetDateTime
import java.time.ZoneId
import java.util.concurrent.Executor

/**
 * Social as the app uses it. [engaged] hears of each request sent or accepted, when asking to notify makes sense. Nothing is read until the Social tab or a friend's page asks ([load], [openFriend]), and every request
 * runs on the account's [net] thread. A result that arrives after a sign-out or a sign-in as someone else is dropped ([reset]).
 * Only main-thread code touches [ui].
 */
class SocialModel internal constructor(
    private val social: Social, private val account: Account, private val prefs: SharedPreferences, private val net: Executor, private val main: Handler,
    private val zone: () -> ZoneId = ZoneId::systemDefault, private val engaged: () -> Unit = {},
) {
    var ui by mutableStateOf(SocialUi())
        private set

    /** Counts [reset]s, so work that began before one keeps nothing when it ends. */
    private var generation = 0

    /** Reads who the user is on Social, their friends and requests, and friends' last 30 days. */
    fun load() {
        if (account.session == null || ui.loading) return
        ui = ui.copy(loading = true)
        onNet({ ui.copy(loading = false, problem = problem(it)) }) { read() }
    }

    /** A friend's page: their rows, and the circle too when the page opened before the tab ever did. */
    fun openFriend(id: String) {
        if (account.session == null) return
        ui = ui.copy(friendId = id, friendLifts = ui.friendLifts.takeIf { ui.friendId == id }, friendProblem = null)
        onNet({ ui.copy(friendProblem = problem(it)).let { u -> if (u.circle == null) u.copy(problem = problem(it)) else u } }) {
            val read = if (ui.circle == null) read() else null
            val lifts = social.history(id).map(::local)
            val next: (SocialUi) -> SocialUi = { u -> (read?.invoke(u) ?: u).let { r -> if (r.friendId == id) r.copy(friendLifts = lifts, friendProblem = null) else r } }
            next
        }
    }

    /** Makes the profile (and with it the friend code) or renames it; [done] hears whether it was saved. */
    fun setName(name: String, done: (Boolean) -> Unit = {}) = act(SocialBusy.Saving, null, "your name was not saved", done) {
        if (ui.circle?.name == null) social.createProfile(name) else social.rename(name)
        null
    }

    /** Sends a request to [code]'s owner; [done] hears whether one is now pending or they are friends. */
    fun request(code: String, done: (Boolean) -> Unit) {
        val before = ui.circle?.outgoing.orEmpty().toSet()
        act(SocialBusy.Sending, null, "the request was not sent", done) {
            when (social.request(code)) {
                RequestAnswer.Requested, RequestAnswer.Friends -> {
                    // The server names no one for a code, so the code is kept here to label the request; one new request is this one.
                    val new = social.circle().outgoing - before
                    if (new.size == 1) prefs.edit().putString(SENT_TO, (sentTo() + (new.single() to code)).toText()).apply()
                    null
                }
                RequestAnswer.NotFound -> "No one has that code. Check it with your friend."
                RequestAnswer.OwnCode -> "That is your own code."
                RequestAnswer.TooManyPending -> "You have 20 requests no one has answered. Cancel one to send another."
                RequestAnswer.RateLimited -> "Too many codes were not found in the last hour. Try again later."
            }
        }
    }

    fun accept(person: Person) = act(SocialBusy.Accepting, person.id, "nothing changed") {
        social.accept(person.id)
        null
    }

    /** Declines, cancels or removes, whichever [id]'s row is. */
    fun remove(id: String) = act(SocialBusy.Removing, id, "nothing changed") {
        social.remove(id)
        null
    }

    fun clearNotice() {
        if (ui.notice != null) ui = ui.copy(notice = null)
    }

    /** Someone else is (or no one is) signed in now: nothing read for the last person stays on screen. */
    fun reset() {
        generation++
        ui = SocialUi()
    }

    /**
     * Runs [work] on [net] as [busy] about [about]; then reads everything again, so the lists show what the server now holds. Its
     * answer (null when it worked), or why it could not finish ("..., so [unchanged]."), becomes the notice.
     */
    private fun act(busy: SocialBusy, about: String?, unchanged: String, done: (Boolean) -> Unit = {}, work: () -> String?) {
        if (account.session == null || ui.busy != null) return
        ui = ui.copy(busy = busy, about = about, notice = null)
        onNet({ ui.copy(busy = null, about = null, notice = failed(it, unchanged)).also { done(false) } }) {
            val answer = work()
            val read = runCatching { read() }.getOrNull()
            val next: (SocialUi) -> SocialUi = { u ->
                (read?.invoke(u) ?: u).copy(busy = null, about = null, notice = answer).also {
                    done(answer == null)
                    if (answer == null && (busy == SocialBusy.Sending || busy == SocialBusy.Accepting)) engaged()
                }
            }
            next
        }
    }

    /** [work] on [net]; what it returns is applied to [ui] on the main thread, or [fail] is, unless a [reset] came first. */
    private fun onNet(fail: (Exception) -> SocialUi, work: () -> (SocialUi) -> SocialUi) {
        val g = generation
        net.execute {
            val next: (SocialUi) -> SocialUi = try {
                work()
            } catch (e: Exception) {
                { fail(e) }
            }
            main.post { if (g == generation) ui = next(ui) }
        }
    }

    /** The circle and the feed, as a change to [ui]. */
    private fun read(): (SocialUi) -> SocialUi {
        val c = social.circle()
        val feed = social.feed(c.friends.map { it.id }, OffsetDateTime.now().minusDays(FEED_DAYS)).map(::local)
        // Requests no longer pending lose their label.
        val sent = sentTo().filterKeys { it in c.outgoing }
        prefs.edit().putString(SENT_TO, sent.toText()).apply()
        return { it.copy(circle = c, feed = feed, sentTo = sent, loading = false, problem = null) }
    }

    private fun local(l: FriendLift) = l.copy(startedAt = l.startedAt.atZoneSameInstant(zone()).toOffsetDateTime())

    private fun sentTo(): Map<String, String> = prefs.getString(SENT_TO, null).orEmpty().lines().filter { '\t' in it }
        .associate { it.substringBefore('\t') to it.substringAfter('\t') }

    private fun Map<String, String>.toText() = entries.joinToString("\n") { "${it.key}\t${it.value}" }

    companion object {
        /** The [prefs] key of the codes requests went to; signing in as someone else removes it. */
        const val SENT_TO = "socialSentTo"
        const val FEED_DAYS = 30L

        private const val TAG = "Social"

        private fun problem(e: Exception) = when (e) {
            is Expired -> SocialProblem.Expired
            is Waits -> if (e.offline) SocialProblem.Offline else SocialProblem.Unavailable
            else -> SocialProblem.Unavailable
        }

        private fun failed(e: Exception, unchanged: String) = when (e) {
            is Expired -> "Sign in again first, so $unchanged."
            is Waits -> if (e.offline) "No connection, so $unchanged." else "The server did not answer, so $unchanged."
            is SignedOut -> null
            else -> {
                Log.w(TAG, "request failed: ${e.javaClass.name}")
                "Could not finish, so $unchanged. Try again in a minute."
            }
        }
    }
}
