package dev.gzclp.tracker.account

import android.app.Activity
import android.app.Application
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.ui.ChallengesUi
import dev.gzclp.tracker.ui.SocialProblem
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.ZoneId
import java.util.TimeZone
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** Challenges as the app runs them, against the fake server: when the list is read, what lights the tab's dot and what clears it, and each answer to a request. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class ChallengesModelTest {
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val server = FakeSupabase()
    private lateinit var model: AppModel
    private val account get() = model.account
    private val challenges get() = account.challenges
    private val activity by lazy { Robolectric.buildActivity(Activity::class.java).get() }
    private val zone = TimeZone.getDefault()
    private val me get() = account.account.session!!.userId
    private val today get() = LocalDate.now(ZoneId.of("America/Los_Angeles"))
    private var email = "sam@example.com"

    private val inv = "11111111-1111-4111-8111-111111111111"
    private val run = "22222222-2222-4222-8222-222222222222"
    private val up = "33333333-3333-4333-8333-333333333333"

    @Before fun start() {
        fresh()
        TimeZone.setDefault(TimeZone.getTimeZone("America/Los_Angeles"))
        AccountModel.transport = server
        AccountModel.google = { GoogleId(server.idToken(email, GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = {}
        model = AppModel.get(app)
    }

    private fun fresh() = AppModel.reset()

    @After fun reset() {
        fresh()
        TimeZone.setDefault(zone)
        AccountModel.transport = Http
        AccountModel.google = GoogleSignIn::request
        AccountModel.forget = GoogleSignIn::forget
    }

    private fun settle(done: () -> Boolean = { !challenges.ui.loading && challenges.ui.busy == null && account.ui.busy == null }) {
        val until = System.currentTimeMillis() + 5000
        while (true) {
            shadowOf(Looper.getMainLooper()).idle()
            if (done()) return
            check(System.currentTimeMillis() < until) { "Still waiting: ${challenges.ui}" }
            Thread.sleep(5)
        }
    }

    private fun signIn() {
        CoroutineScope(Dispatchers.Unconfined).launch { account.signIn(activity) }
        settle()
    }

    private fun reads() = server.requests.count { it.endsWith("rpc/my_challenges") }

    @Test fun signingInAndComingBackReadTheList() {
        challenges.load()
        settle()
        assertEquals(0, reads())
        signIn()
        assertEquals(1, reads())
        assertEquals(emptyList<Challenge>(), challenges.ui.list)
        model.refresh()
        settle()
        assertEquals(2, reads())
    }

    /** The dot: an invite lights it, Social showing it clears it, and it stays clear across a restart until there is more news. */
    @Test fun newsLightsTheDotUntilSocialShowsIt() {
        signIn()
        assertFalse(challenges.ui.unseen)
        server.challengeLists[me] = rows(challengeRow(inv, "invited", today))
        challenges.load()
        settle()
        assertTrue(challenges.ui.unseen)
        challenges.markSeen()
        assertFalse(challenges.ui.unseen)
        challenges.load()
        settle()
        assertFalse("nothing new", challenges.ui.unseen)

        // A restart keeps what was seen.
        fresh()
        model = AppModel.get(app)
        challenges.load()
        settle()
        assertFalse(challenges.ui.unseen)

        // Joined and under way is news again; one that has not started yet is not.
        server.challengeLists[me] = rows(challengeRow(inv, "running", today), challengeRow(up, "upcoming", today.plusDays(3), mine = true))
        challenges.load()
        settle()
        assertTrue(challenges.ui.unseen)
        challenges.markSeen()
        server.challengeLists[me] = rows(challengeRow(inv, "ended", today.minusDays(14)), challengeRow(up, "upcoming", today.plusDays(3), mine = true))
        challenges.load()
        settle()
        assertTrue("an end is news", challenges.ui.unseen)
        challenges.markSeen()

        // Each user has their own marks.
        account.signOut()
        settle()
        email = "ada@example.com"
        signIn()
        server.challengeLists[me] = rows(challengeRow(inv, "ended", today.minusDays(14)))
        challenges.load()
        settle()
        assertTrue(challenges.ui.unseen)
    }

    /** A refresh read before Social showed the list, and applied after, does not light the dot again: the list it brings is the one just seen. */
    @Test fun aRefreshThatLandsAfterSocialShowedTheListLeavesTheDotOff() {
        signIn()
        server.challengeLists[me] = rows(challengeRow(inv, "invited", today))
        challenges.load()
        settle()
        assertTrue(challenges.ui.unseen)
        challenges.load()
        account.net.submit {}.get(5, TimeUnit.SECONDS)
        challenges.markSeen()
        settle()
        assertFalse(challenges.ui.unseen)
    }

    @Test fun aRowThatDoesNotParseIsLeftOutAndTheRestShow() {
        signIn()
        server.challengeLists[me] = "[" + challengeRow(run, "running", today) + """,{"id":"x"},7]"""
        challenges.load()
        settle()
        assertEquals(listOf(run), challenges.ui.list!!.map { it.id })
        server.challengeLists[me] = """{"oops":true}"""
        challenges.load()
        settle()
        assertEquals(emptyList<Challenge>(), challenges.ui.list)
    }

    @Test fun offlinePausedAndExpiredEachSaySo() {
        signIn()
        server.offline = true
        challenges.load()
        settle()
        assertEquals(SocialProblem.Offline, challenges.ui.problem)
        server.offline = false
        server.paused = true
        challenges.load()
        settle()
        assertEquals(SocialProblem.Unavailable, challenges.ui.problem)
        server.paused = false
        challenges.load()
        settle()
        assertNull(challenges.ui.problem)
        server.send("POST", "x/auth/v1/logout?scope=global", mapOf("apikey" to "sb_publishable_x", "Authorization" to "Bearer ${account.account.session!!.access}"), "{}")
        challenges.load()
        settle()
        assertEquals(SocialProblem.Expired, challenges.ui.problem)
    }

    /** A start reports whether it went through; a refusal says why in the user's words, and nothing else changes. */
    @Test fun eachAnswerToARequestSaysWhatHappened() {
        signIn()
        var started: Boolean? = null
        server.refuseChallenge = "not_a_friend"
        challenges.start(ChallengeKind.Days, null, today, 1, listOf("ben")) { started = it }
        settle()
        assertEquals(false, started)
        assertEquals("Someone you chose is no longer your friend.", challenges.ui.notice)
        server.refuseChallenge = "too_many_challenges"
        challenges.start(ChallengeKind.Strength, "squat", today, 2, listOf("ben")) { started = it }
        settle()
        assertEquals("You are in 10 challenges that have not ended. Leave one first.", challenges.ui.notice)
        server.refuseChallenge = "unknown_lift"
        challenges.start(ChallengeKind.Strength, "squat", today, 2, listOf("ben")) { started = it }
        settle()
        assertEquals("The server has no backup of this lift yet. Choose Back up now in Settings, then try again.", challenges.ui.notice)
        server.refuseChallenge = "too_many_started"
        challenges.start(ChallengeKind.Days, null, today, 1, listOf("ben")) { started = it }
        settle()
        assertEquals("You started 30 challenges the server still keeps, the most it holds. Each goes 30 days after it ends.", challenges.ui.notice)
        server.refuseChallenge = null
        server.offline = true
        challenges.start(ChallengeKind.Days, null, today, 1, listOf("ben")) { started = it }
        settle()
        assertEquals("No connection, so the challenge did not start.", challenges.ui.notice)
        server.offline = false

        val before = reads()
        server.challengeLists[me] = rows(challengeRow(run, "upcoming", today, mine = true, members = 1))
        challenges.start(ChallengeKind.Days, null, today, 1, listOf("ben")) { started = it }
        settle()
        assertEquals(true, started)
        assertNull(challenges.ui.notice)
        assertEquals("the list is read again", before + 1, reads())
        assertEquals(listOf(run), challenges.ui.list!!.map { it.id })

        val c = challenges.ui.list!!.single()
        server.refuseChallenge = "too_many_challenges"
        challenges.join(c)
        settle()
        assertEquals("an invite still open stays", listOf(run), challenges.ui.list!!.map { it.id })
        // A lapsed invite leaves the list with its notice, and the list is read again; the row goes even if that read still has it.
        for ((word, notice) in listOf(
            "joining_closed" to "Joining closed at midnight at the end of its first day.",
            "not_invited" to "This invite is no longer open: it was called off, or you and its starter are no longer friends.",
        )) {
            server.challengeLists[me] = rows(challengeRow(run, "upcoming", today, mine = true, members = 1))
            challenges.load()
            settle()
            val read = reads()
            server.refuseChallenge = word
            challenges.join(c)
            settle()
            assertEquals(notice, challenges.ui.notice)
            assertEquals(emptyList<Challenge>(), challenges.ui.list)
            assertEquals(read + 1, reads())
        }
        server.refuseChallenge = null
        server.paused = true
        challenges.decline(c)
        settle()
        assertEquals("The server did not answer, so nothing changed.", challenges.ui.notice)
        server.paused = false
        server.fails = IllegalStateException("Unexpected JSON token at offset 0")
        challenges.join(c)
        settle()
        assertEquals("Could not finish, so you did not join. Try again in a minute.", challenges.ui.notice)
        server.fails = null
        challenges.clearNotice()
        assertNull(challenges.ui.notice)
        var left: Boolean? = null
        challenges.leave(c) { left = it }
        settle()
        assertEquals(true, left)
        assertTrue(server.requests.any { it.endsWith("rpc/leave_challenge") })
    }

    /** Only one request at a time: a second tap while one is out does nothing. */
    @Test fun oneRequestAtATime() {
        signIn()
        server.challengeLists[me] = rows(challengeRow(inv, "invited", today))
        challenges.load()
        settle()
        val c = challenges.ui.list!!.single()
        challenges.join(c)
        challenges.decline(c)
        settle()
        assertEquals(1, server.requests.count { it.endsWith("rpc/join_challenge") })
        assertEquals(0, server.requests.count { it.endsWith("rpc/leave_challenge") })
    }

    /** A challenge's page opened before Social read anything (after the app was killed) reads the list and the board. */
    @Test fun aPageReadsTheListWhenSocialNeverDid() {
        signIn()
        challenges.reset()
        server.challengeLists[me] = rows(challengeRow(run, "running", today))
        server.boards[run] = rows(standingRow("Ben", 2, 1), standingRow("Sam", 1, 2, true))
        challenges.open(run)
        settle { challenges.ui.board != null }
        assertEquals(listOf(run), challenges.ui.list!!.map { it.id })
        assertEquals(listOf(Standing("Ben", 2.0, 1, false), Standing("Sam", 1.0, 2, true)), challenges.ui.board)
        // Another page drops the first one's board.
        challenges.open(inv)
        assertNull(challenges.ui.board)
        settle { challenges.ui.board != null }
        assertEquals(emptyList<Standing>(), challenges.ui.board)
    }

    /** An answer that comes back after signing out is dropped, so one user's challenges never show to the next. */
    @Test fun signingOutDropsWhatWasOnItsWay() {
        signIn()
        server.challengeLists[me] = rows(challengeRow(inv, "invited", today))
        challenges.load()
        account.signOut()
        settle()
        assertEquals(ChallengesUi(), challenges.ui)
    }
}
