package dev.gzclp.tracker.account

import android.os.Handler
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.gzclp.tracker.ui.ChallengeBusy
import dev.gzclp.tracker.ui.ChallengesUi
import dev.gzclp.tracker.ui.SocialProblem
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.concurrent.Executor

/**
 * Challenges as the app uses them. The list is read on launch, on resume and whenever Social shows ([load]); a board only when its
 * page opens ([open]). Every request runs on the account's [net] thread, and a result that arrives after a [reset] is dropped.
 * [seen] keeps, per user, the news the user has already had (an invite, a start, an end), which is what clears the tab's dot. [engaged] hears
 * of each challenge joined or started, when asking to notify makes sense.
 */
class ChallengesModel internal constructor(
    private val challenges: Challenges, private val account: Account, private val seen: Seen, private val net: Executor, private val main: Handler,
    private val now: () -> Instant = Instant::now, private val zone: () -> ZoneId = ZoneId::systemDefault, private val engaged: () -> Unit = {},
) {
    /** The marks of news already shown, by user id. */
    interface Seen {
        fun get(user: String): Set<String>
        fun set(user: String, marks: Set<String>)
    }

    var ui by mutableStateOf(ChallengesUi())
        private set

    private var generation = 0

    fun load() {
        if (account.session == null || ui.loading) return
        ui = ui.copy(loading = true)
        onNet({ ui.copy(loading = false, problem = problem(it)) }) { read() }
    }

    /** A challenge's page: its board, and the list too when the page opened before anything was read (after the app was killed). */
    fun open(id: String) {
        if (account.session == null) return
        ui = ui.copy(boardId = id, board = ui.board.takeIf { ui.boardId == id }, boardProblem = null)
        onNet({ e -> ui.copy(boardProblem = problem(e)).let { u -> if (u.list == null) u.copy(problem = problem(e)) else u } }) {
            val read = if (ui.list == null) read() else null
            val board = challenges.board(id)
            val next: (ChallengesUi) -> ChallengesUi = { u -> (read?.invoke(u) ?: u).let { r -> if (r.boardId == id) r.copy(board = board, boardProblem = null) else r } }
            next
        }
    }

    /** Starts a challenge with [invite] in the phone's zone; [done] hears whether it started. */
    fun start(kind: ChallengeKind, exercise: String?, startsOn: LocalDate, weeks: Int, invite: List<String>, done: (Boolean) -> Unit) =
        act(ChallengeBusy.Starting, null, "the challenge did not start", done) {
            challenges.start(kind, exercise, startsOn, weeks, zone(), invite)
            null
        }

    fun join(c: Challenge) = act(ChallengeBusy.Joining, c.id, "you did not join") {
        challenges.join(c.id)
        null
    }

    fun decline(c: Challenge) = act(ChallengeBusy.Declining, c.id, "nothing changed") {
        challenges.leave(c.id)
        null
    }

    /** Leaves, or for the starter before joining closes, cancels for everyone; [done] hears whether it went through. */
    fun leave(c: Challenge, done: (Boolean) -> Unit = {}) = act(ChallengeBusy.Leaving, c.id, "nothing changed", done) {
        challenges.leave(c.id)
        null
    }

    /** Social is on screen: whatever the list holds now is news the user has had, so the tab's dot goes. */
    fun markSeen() {
        val me = account.session?.userId ?: return
        val list = ui.list ?: return
        val news = news(list, now())
        if (seen.get(me) != news) seen.set(me, news)
        if (ui.unseen) ui = ui.copy(unseen = false)
    }

    fun clearNotice() {
        if (ui.notice != null) ui = ui.copy(notice = null)
    }

    fun reset() {
        generation++
        ui = ChallengesUi()
    }

    private fun act(busy: ChallengeBusy, about: String?, unchanged: String, done: (Boolean) -> Unit = {}, work: () -> String?) {
        if (account.session == null || ui.busy != null) return
        ui = ui.copy(busy = busy, about = about, notice = null)
        onNet({ ui.copy(busy = null, about = null, notice = failed(it, unchanged)).also { done(false) } }) {
            // A lapsed invite, which the server no longer lists, leaves the list with its notice, so the notice stands alone.
            var gone = false
            val answer = try {
                work()
            } catch (e: Refused) {
                if (e.why != Refusal.NotInvited && e.why != Refusal.JoiningClosed) throw e
                gone = true
                refusal(e.why)
            }
            val read = runCatching { read() }.getOrNull()
            val next: (ChallengesUi) -> ChallengesUi = { u ->
                (read?.invoke(u) ?: u).let { r -> if (gone) r.copy(list = r.list?.filterNot { it.id == about }) else r }
                    .copy(busy = null, about = null, notice = answer).also {
                        done(answer == null)
                        if (answer == null && (busy == ChallengeBusy.Joining || busy == ChallengeBusy.Starting)) engaged()
                    }
            }
            next
        }
    }

    private fun onNet(fail: (Exception) -> ChallengesUi, work: () -> (ChallengesUi) -> ChallengesUi) {
        val g = generation
        net.execute {
            val next: (ChallengesUi) -> ChallengesUi = try {
                work()
            } catch (e: Exception) {
                { fail(e) }
            }
            main.post { if (g == generation) ui = next(ui) }
        }
    }

    /**
     * The list, and whether it holds news not yet seen, as a change to [ui]. What was seen is read when the change is applied, on the
     * main thread where [markSeen] writes it: read here, a list Social showed in the meantime would light the dot again.
     */
    private fun read(): (ChallengesUi) -> ChallengesUi {
        val me = account.session?.userId ?: throw SignedOut()
        val list = challenges.list()
        val news = news(list, now())
        return { it.copy(list = list, unseen = (news - seen.get(me)).isNotEmpty(), loading = false, problem = null) }
    }

    companion object {
        /** One mark per piece of news: an invite waiting, a challenge under way, one over (won, lost or called off). */
        internal fun news(list: List<Challenge>, now: Instant): Set<String> = list.mapNotNull { c ->
            when (c.state) {
                ChallengeState.Invited -> "invited ${c.id}"
                ChallengeState.Running -> "started ${c.id}".takeIf { now >= c.startsAt }
                ChallengeState.Ended, ChallengeState.CalledOff -> "over ${c.id}"
                ChallengeState.Upcoming -> null
            }
        }.toSet()

        private const val TAG = "Challenges"

        private fun problem(e: Exception) = when (e) {
            is Expired -> SocialProblem.Expired
            is Waits -> if (e.offline) SocialProblem.Offline else SocialProblem.Unavailable
            else -> SocialProblem.Unavailable
        }

        private fun failed(e: Exception, unchanged: String) = when (e) {
            is Refused -> refusal(e.why)
            is Expired -> "Sign in again first, so $unchanged."
            is Waits -> if (e.offline) "No connection, so $unchanged." else "The server did not answer, so $unchanged."
            is SignedOut -> null
            else -> {
                Log.w(TAG, "request failed: ${e.javaClass.name}")
                "Could not finish, so $unchanged. Try again in a minute."
            }
        }

        /** What each refusal means to the user, in `supabase/README.md`'s terms. */
        internal fun refusal(r: Refusal) = when (r) {
            Refusal.BadTimeZone -> "The server does not know your phone's time zone. Set a city as your time zone in Android's settings, then try again."
            Refusal.BadStartDate -> "Choose a start date from today to 30 days ahead."
            Refusal.NoInvites -> "Choose at least one friend."
            Refusal.TooManyMembers -> "A challenge holds 20 people at most, you included."
            Refusal.NotAFriend -> "Someone you chose is no longer your friend."
            Refusal.TooManyChallenges -> "You are in 10 challenges that have not ended. Leave one first."
            Refusal.ServerFull -> "The server is out of room for now, so no new challenge can start. Try again in a few hours."
            Refusal.NotInvited -> "This invite is no longer open: it was called off, or you and its starter are no longer friends."
            Refusal.JoiningClosed -> "Joining closed at midnight at the end of its first day."
            Refusal.UnknownLift -> "The server has no backup of this lift yet. Choose Back up now in Settings, then try again."
            Refusal.TooManyStarted -> "You started 30 challenges the server still keeps, the most it holds. Each goes 30 days after it ends."
        }
    }
}
