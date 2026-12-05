package dev.gzclp.tracker.account

import android.app.Activity
import android.app.Application
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.ui.SocialProblem
import dev.gzclp.tracker.ui.SocialUi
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
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.util.TimeZone
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit.SECONDS
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** Social as the app runs it, against the fake server: what is read when, each answer to a request, and what a sign-out leaves. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class SocialModelTest {
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val server = FakeSupabase()
    private lateinit var model: AppModel
    private val account get() = model.account
    private val social get() = account.social
    private val activity by lazy { Robolectric.buildActivity(Activity::class.java).get() }
    private val zone = TimeZone.getDefault()
    private val me get() = account.account.session!!.userId

    @Before fun start() {
        AppModel.reset()
        TimeZone.setDefault(TimeZone.getTimeZone("America/Los_Angeles"))
        AccountModel.transport = server
        AccountModel.google = { GoogleId(server.idToken("sam@example.com", GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = {}
        model = AppModel.get(app)
    }

    @After fun reset() {
        AppModel.reset()
        TimeZone.setDefault(zone)
        AccountModel.transport = Http
        AccountModel.google = GoogleSignIn::request
        AccountModel.forget = GoogleSignIn::forget
    }

    /** Runs the main thread until [done], while the account's own thread works. */
    private fun settle(done: () -> Boolean = { !social.ui.loading && social.ui.busy == null && account.ui.busy == null }) {
        val until = System.currentTimeMillis() + 5000
        while (true) {
            shadowOf(Looper.getMainLooper()).idle()
            if (done()) return
            check(System.currentTimeMillis() < until) { "Still waiting: ${social.ui}" }
            Thread.sleep(5)
        }
    }

    private fun signIn(name: String? = "Sam") {
        CoroutineScope(Dispatchers.Unconfined).launch { account.signIn(activity) }
        settle()
        if (name != null) server.profile(me, name, "SAM00000")
    }

    private val ben = "ben"
    private val jo = "jo"

    /** Ben's squat 2 days ago at 15:10 UTC, as his phone sent it. */
    private fun benTrained() {
        val at = OffsetDateTime.now(ZoneOffset.UTC).minusDays(2).withHour(15).withMinute(10).withSecond(0).withNano(0)
        server.lifts(ben)["b1" to "squat"] = LiftRow("b1", "squat", "Squat", at, 2880, 255, 3, 5, 281).json()
    }

    private fun socialRequests() = server.requests.filter {
        it.contains("rest/v1/profiles") || it.contains("rest/v1/friend_codes") || it.contains("rest/v1/friendships") ||
            it.contains("rpc/request_friend") || (it.startsWith("GET rest/v1/lifts") && !it.contains("select=session_id,exercise"))
    }

    @Test fun nothingIsReadUntilTheTabOrAFriendsPageAsks() {
        signIn()
        settle()
        assertEquals(emptyList<String>(), socialRequests())
        assertNull(social.ui.circle)
    }

    @Test fun signedOutNothingIsRead() {
        social.load()
        social.openFriend(ben)
        settle()
        assertTrue(server.requests.isEmpty())
        assertEquals(SocialUi(), social.ui)
    }

    @Test fun loadingReadsTheCircleAndFriendsLastThirtyDaysInThePhonesZone() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        server.profile(jo, "Jo", "J0J0J0J0")
        server.friendships[me to ben] = "accepted"
        server.friendships[jo to me] = "pending"
        benTrained()
        social.load()
        assertTrue(social.ui.loading)
        settle()
        val c = social.ui.circle!!
        assertEquals("Sam", c.name)
        assertEquals("SAM00000", c.code)
        assertEquals(listOf(Person(ben, "Ben")), c.friends)
        assertEquals(listOf(Person(jo, "Jo")), c.incoming)
        val row = social.ui.feed.single()
        assertEquals("Squat", row.name)
        // 15:10 UTC is 7:10 in Los Angeles in winter; the instant is unchanged.
        assertEquals(7, row.startedAt.hour)
        assertEquals(10, row.startedAt.minute)
        assertEquals(-8 * 3600, row.startedAt.offset.totalSeconds)
        assertNull(social.ui.problem)
    }

    @Test fun noProfileYetShowsTheNameStepAndSavingItMakesACode() {
        signIn(name = null)
        social.load()
        settle()
        assertNull(social.ui.circle!!.name)
        var saved: Boolean? = null
        social.setName("Sam") { saved = it }
        settle()
        assertEquals(true, saved)
        assertEquals("Sam", social.ui.circle!!.name)
        assertTrue(social.ui.circle!!.code!!.matches(Regex("[0-9A-HJKMNP-TV-Z]{8}")))
        social.setName("Samuel") { saved = it }
        settle()
        assertEquals("Samuel", server.profiles[me])
    }

    @Test fun eachAnswerToARequestSaysWhatHappened() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        social.load()
        settle()
        val answers = mutableListOf<Boolean>()
        social.request("SAM00000") { answers += it }
        settle()
        assertEquals("That is your own code.", social.ui.notice)
        social.request("ZZZZZZZZ") { answers += it }
        settle()
        assertEquals("No one has that code. Check it with your friend.", social.ui.notice)
        // Typed as a friend reads it out: lower case, a space, an O for a 0.
        social.request("7k3m 9qaz") { answers += it }
        settle()
        assertNull(social.ui.notice)
        assertEquals(listOf(false, false, true), answers)
        assertEquals(listOf(ben), social.ui.circle!!.outgoing)
        // The server names no one before they accept, so the request is labelled with the code it went to.
        assertEquals(mapOf(ben to "7k3m 9qaz"), social.ui.sentTo)
        // Ben accepts on his phone: the next look shows him as a friend and the label goes.
        server.friendships[me to ben] = "accepted"
        social.load()
        settle()
        assertEquals(listOf(Person(ben, "Ben")), social.ui.circle!!.friends)
        assertEquals(emptyMap<String, String>(), social.ui.sentTo)
        assertFalse(app.getSharedPreferences(Account.FILE, 0).getString(SocialModel.SENT_TO, "").orEmpty().contains(ben))
    }

    @Test fun aRequestSentIsWhenToAskToNotifyAndWithPushOffTheAppNeverAsksNorSendsAToken() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        var engaged = 0
        val other = SocialModel(
            Social(Supabase(dev.gzclp.tracker.BuildConfig.SUPABASE_URL, dev.gzclp.tracker.BuildConfig.SUPABASE_KEY, server), account.account), account.account,
            app.getSharedPreferences("push-test", 0), { it.run() }, android.os.Handler(Looper.getMainLooper()), engaged = { engaged++ },
        )
        other.request("ZZZZZZZZ") {}
        settle { other.ui.busy == null }
        assertEquals("a refused request", 0, engaged)
        other.request("7K3M9QAZ") {}
        settle { other.ui.busy == null }
        assertEquals(1, engaged)

        social.request("7K3M9QAZ") {}
        settle()
        assertFalse(account.askNotifications)
        assertTrue(server.requests.none { "push_tokens" in it })
    }

    @Test fun twentyUnansweredRequestsStopTheNext() {
        signIn()
        repeat(20) { i ->
            server.profile("p$i", "P$i", "P${i.toString().padStart(7, '0')}")
            server.friendships[me to "p$i"] = "pending"
        }
        server.profile(ben, "Ben", "7K3M9QAZ")
        social.load()
        settle()
        social.request("7K3M9QAZ") {}
        settle()
        assertEquals("You have 20 requests no one has answered. Cancel one to send another.", social.ui.notice)
    }

    @Test fun acceptingThenRemovingAFriend() {
        signIn()
        server.profile(jo, "Jo", "J0J0J0J0")
        server.friendships[jo to me] = "pending"
        social.load()
        settle()
        social.accept(Person(jo, "Jo"))
        assertEquals(jo, social.ui.about)
        settle()
        assertEquals("accepted", server.friendships[jo to me])
        assertEquals(listOf(Person(jo, "Jo")), social.ui.circle!!.friends)
        assertTrue(social.ui.circle!!.incoming.isEmpty())
        social.remove(jo)
        settle()
        assertTrue(server.friendships.isEmpty())
        assertTrue(social.ui.circle!!.friends.isEmpty())
    }

    @Test fun declineAndCancelAreRemoves() {
        signIn()
        server.profile(jo, "Jo", "J0J0J0J0")
        server.profile(ben, "Ben", "7K3M9QAZ")
        server.friendships[jo to me] = "pending"
        server.friendships[me to ben] = "pending"
        social.load()
        settle()
        social.remove(jo)
        settle()
        social.remove(ben)
        settle()
        assertTrue(server.friendships.isEmpty())
        assertEquals(Circle("Sam", "SAM00000"), social.ui.circle)
    }

    @Test fun offlinePausedAndExpiredEachSaySo() {
        signIn()
        server.offline = true
        social.load()
        settle()
        assertEquals(SocialProblem.Offline, social.ui.problem)
        server.offline = false
        server.paused = true
        social.load()
        settle()
        assertEquals(SocialProblem.Unavailable, social.ui.problem)
        server.paused = false
        server.send("POST", "x/auth/v1/logout?scope=global", mapOf("apikey" to "sb_publishable_x", "Authorization" to "Bearer ${account.account.session!!.access}"), "{}")
        social.load()
        settle()
        assertEquals(SocialProblem.Expired, social.ui.problem)
    }

    @Test fun aRequestWithNoConnectionChangesNothingAndSaysSo() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        social.load()
        settle()
        server.offline = true
        var sent: Boolean? = null
        social.request("7K3M9QAZ") { sent = it }
        settle()
        assertEquals(false, sent)
        assertEquals("No connection, so the request was not sent.", social.ui.notice)
        social.clearNotice()
        assertNull(social.ui.notice)
    }

    /** A failure the app has no words for says only what did not happen, never the exception's own text. */
    @Test fun anUnexpectedFailureSaysWhatDidNotHappenAndNotWhy() {
        signIn()
        social.load()
        settle()
        server.fails = IllegalStateException("Unexpected JSON token at offset 0")
        social.request("7K3M9QAZ") {}
        settle()
        assertEquals("Could not finish, so the request was not sent. Try again in a minute.", social.ui.notice)
    }

    @Test fun aFriendsPageReadsTheCircleWhenTheTabNeverDid() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        server.friendships[ben to me] = "accepted"
        benTrained()
        social.openFriend(ben)
        settle { social.ui.friendLifts != null }
        assertEquals(listOf(Person(ben, "Ben")), social.ui.circle!!.friends)
        assertEquals(7, social.ui.friendLifts!!.single().startedAt.hour)
    }

    @Test fun aStrangersLiftsAreNeverShown() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        benTrained()
        social.openFriend(ben)
        settle { social.ui.friendLifts != null }
        assertTrue(social.ui.friendLifts!!.isEmpty())
        assertTrue(social.ui.circle!!.friends.isEmpty())
    }

    @Test fun aFriendsRowsAreReadDefensivelyAndABadOneIsLeftOut() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        server.friendships[ben to me] = "accepted"
        benTrained()
        val good = server.lifts(ben).values.single()
        fun bad(k: String, v: kotlinx.serialization.json.JsonElement) = kotlinx.serialization.json.JsonObject(good + (k to v))
        server.lifts(ben)["b2" to "squat"] = bad("top_weight_lb", kotlinx.serialization.json.JsonPrimitive("255"))
        server.lifts(ben)["b3" to "squat"] = bad("top_reps", kotlinx.serialization.json.JsonPrimitive(0))
        server.lifts(ben)["b5" to "squat"] = bad("e1rm_lb", kotlinx.serialization.json.JsonPrimitive(99_999))
        server.lifts(ben)["b6" to "squat"] = kotlinx.serialization.json.JsonObject(good - "name")
        social.load()
        settle()
        assertEquals(listOf("b1"), social.ui.feed.map { it.session })
        social.openFriend(ben)
        settle { social.ui.friendLifts != null }
        assertEquals(listOf("b1"), social.ui.friendLifts!!.map { it.session })
    }

    @Test fun aResultThatLandsAfterSigningOutIsDropped() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        server.friendships[ben to me] = "accepted"
        val asked = CountDownLatch(1)
        val answer = CountDownLatch(1)
        val out = CountDownLatch(1)
        server.arrived = {
            if (it.startsWith("GET rest/v1/lifts?user_id=in.")) {
                asked.countDown()
                answer.await(5, SECONDS)
            }
            if (it.startsWith("POST auth/v1/logout")) out.countDown()
        }
        social.load()
        assertTrue(asked.await(5, SECONDS))
        account.signOut()
        answer.countDown()
        assertTrue(out.await(5, SECONDS))
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(SocialUi(), social.ui)
    }

    @Test fun signingInAsSomeoneElseForgetsTheLastPersonsLabels() {
        signIn()
        server.profile(ben, "Ben", "7K3M9QAZ")
        social.load()
        settle()
        social.request("7K3M9QAZ") {}
        settle()
        assertEquals(1, social.ui.sentTo.size)
        account.signOut()
        settle()
        AccountModel.google = { GoogleId(server.idToken("ada@example.com", GoogleSignIn.sha256("raw")), "raw") }
        CoroutineScope(Dispatchers.Unconfined).launch { account.signIn(activity) }
        settle()
        assertEquals(SocialUi(), social.ui)
        assertNull(app.getSharedPreferences(Account.FILE, 0).getString(SocialModel.SENT_TO, null))
    }
}
