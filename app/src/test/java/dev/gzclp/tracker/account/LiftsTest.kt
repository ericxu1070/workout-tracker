package dev.gzclp.tracker.account

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.engine.Move
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.SessionRecord
import dev.gzclp.tracker.log.SetLogged
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.OffsetDateTime

/** The lifts friends see, kept equal to the log as `supabase/README.md` "lifts" says, against a server that refuses what the real one does. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class LiftsTest {
    private val server = FakeSupabase()
    private val prefs = ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("lifts-test", Context.MODE_PRIVATE)
    private lateinit var account: Account
    private lateinit var lifts: Lifts
    private val gz = Programs.of(Programs.GZCLP)
    private val now = OffsetDateTime.parse("2026-11-30T12:00:00-08:00")

    @Before fun signIn() {
        prefs.edit().clear().commit()
        val api = Supabase("https://test.supabase.co", "sb_publishable_test", server)
        account = Account(api, prefs)
        account.adopt(server.session("u1"))
        lifts = Lifts(api, account, prefs)
    }

    private fun set(session: String, ex: String, weight: Int, reps: Int, i: Int = 1, sets: Int? = null) =
        SetLogged(session, ex, Tier.T1.id, "5x3+", i, 3, reps, weight, weight, false, sets = sets)

    private fun session(id: String, at: String, sec: Long, vararg sets: SetLogged) = SessionRecord(id, gz, gz.days[0], OffsetDateTime.parse(at), sec, sets.toList())

    private val week = listOf(
        session("s1", "2026-11-02T18:42:05-08:00", 3300, set("s1", "squat", 205, 5, 1), set("s1", "squat", 215, 3, 2), set("s1", "squat", 215, 0, 3), set("s1", "bench", 150, 5)),
        session("s2", "2026-11-04T07:10:00-08:00", 2700, set("s2", "deadlift", 315, 5)),
    )
    private fun state(vararg sessions: SessionRecord) = AppState(sessions = sessions.toList())
    private fun liftRequests() = server.requests.count { it.contains("rest/v1/lifts") }
    private fun stored() = server.lifts("u1").mapValues { (_, o) -> o.mapValues { it.value.jsonPrimitive.content } }

    @Test fun eachSessionAndExerciseIsOneRowWithTheReadmesValues() {
        val rows = Lifts.rows(state(*week.toTypedArray()), now)
        assertEquals(listOf("s1\tsquat", "s1\tbench", "s2\tdeadlift").sorted(), rows.map { it.key }.sorted())
        val squat = rows.single { it.key == "s1\tsquat" }
        // The heaviest set, the sets with reps (the missed one is not a set done), and the best Epley estimate of any set.
        assertEquals(LiftRow("s1", "squat", "Squat", OffsetDateTime.parse("2026-11-02T18:42:05-08:00"), 3300, 215, 3, 2, 239), squat)
        assertEquals("2026-11-02T18:42:05-08:00", squat.json()["started_at"]!!.jsonPrimitive.content)
    }

    private fun bodyweightLog(lb: Double?): AppState {
        fun bw(session: String, ex: String, w: Int, reps: Int, i: Int = 1) = SetLogged(session, ex, Tier.T3.id, "3x8", i, 8, reps, w, w, false,
            addedLb = if (ex.startsWith("assisted_")) -w.toDouble() else w.toDouble(), bodyweightLb = lb)
        return AppState(
            sessions = listOf(
                session("s1", "2026-11-02T18:42:05-08:00", 3300, bw("s1", "pull_up", 0, 12), bw("s1", "assisted_pull_up", 40, 8), bw("s1", "push_up", 0, 20)),
                session("s2", "2026-11-04T18:42:05-08:00", 3300, bw("s2", "pull_up", 25, 5), bw("s2", "assisted_pull_up", 60, 8), set("s2", "squat", 205, 5)),
            ),
            bodyWeights = lb?.let { mapOf("bw" to dev.gzclp.tracker.log.BodyWeight("bw", OffsetDateTime.parse("2026-11-01T07:00:00-08:00"), it)) }.orEmpty(),
        )
    }

    @Test fun noRowDependsOnABodyWeight() {
        val rows = Lifts.rows(bodyweightLog(180.0), now)
        assertEquals("friends never see body weight, so a new weigh-in changes no row", rows, Lifts.rows(bodyweightLog(230.0), now))
        assertEquals("nor does having none", rows, Lifts.rows(bodyweightLog(null), now))
    }

    @Test fun aBodyweightRowSendsWhatWasAddedAndNothingElse() {
        val rows = Lifts.rows(bodyweightLog(180.0), now).associate { it.key to (it.topWeight to it.e1rm) }
        assertEquals("a plain pull-up sends 0 and still counts as a day lifted", 0 to 0, rows.getValue("s1\tpull_up"))
        assertEquals("a weighted one sends its added weight: 25 x 5 is 29", 25 to 29, rows.getValue("s2\tpull_up"))
        assertEquals("help is not a load", 0 to 0, rows.getValue("s1\tassisted_pull_up"))
        assertEquals("more help never sends more", 0 to 0, rows.getValue("s2\tassisted_pull_up"))
        assertEquals(205 to 239, rows.getValue("s2\tsquat"))
    }

    @Test fun aTopSetsLineCountsAsItsSets() {
        val top = session("s3", "2026-11-06T10:00:00-08:00", 600, set("s3", "squat", 225, 3, sets = 4))
        assertEquals(4, Lifts.rows(state(top), now).single().sets)
    }

    @Test fun theFirstSyncSendsEveryRowAndASecondWithNothingNewSendsNothing() {
        assertEquals(LiftsResult.Done, lifts.sync(state(*week.toTypedArray()), now))
        assertEquals(3, stored().size)
        assertEquals("239", stored().getValue("s1" to "squat")["e1rm_lb"])
        val before = liftRequests()
        assertEquals(LiftsResult.Done, lifts.sync(state(*week.toTypedArray()), now))
        assertEquals("a sync with nothing new sends no request at all", before, liftRequests())
    }

    @Test fun anEditedSessionReplacesItsRowAndOnlyThat() {
        lifts.sync(state(*week.toTypedArray()), now)
        server.requests.clear()
        val edited = week[1].copy(durationSec = 3000)
        lifts.sync(state(week[0], edited), now)
        assertEquals("3000", stored().getValue("s2" to "deadlift")["duration_sec"])
        assertEquals(listOf("POST rest/v1/lifts"), server.requests)
    }

    @Test fun aDeletedSessionAndADeletedExerciseAreDeletedOnTheServer() {
        lifts.sync(state(*week.toTypedArray()), now)
        val noBench = week[0].copy(sets = week[0].sets.filter { it.exercise != "bench" })
        lifts.sync(state(noBench), now)
        assertEquals(setOf("s1" to "squat"), stored().keys)
    }

    @Test fun aRenamedExerciseSendsItsRowsAgainUnderTheNewName() {
        lifts.sync(state(*week.toTypedArray()), now)
        val renamed = state(*week.toTypedArray()).let { it.copy(moves = it.moves + ("bench" to Move("bench", "Paused bench"))) }
        lifts.sync(renamed, now)
        assertEquals("Paused bench", stored().getValue("s1" to "bench")["name"])
    }

    @Test fun aSessionTheServerWouldRefuseIsLeftOutAndANameIsMadeSendable() {
        val future = session("s9", "2026-12-05T10:00:00-08:00", 600, set("s9", "squat", 100, 5))
        val week2 = session("s8", "2026-11-10T10:00:00-08:00", 700_000, set("s8", "squat", 100, 5))
        val longName = "x".repeat(70) + "\u0007"
        val odd = session("s7", "2026-11-11T10:00:00-08:00", 600, set("s7", "my_lift", 100, 5))
        val s = state(future, week2, odd).let { it.copy(moves = it.moves + ("my_lift" to Move("my_lift", longName))) }
        val rows = Lifts.rows(s, now)
        assertEquals(listOf("s7\tmy_lift"), rows.map { it.key })
        assertEquals("x".repeat(64), rows.single().name)
        assertEquals(LiftsResult.Done, lifts.sync(s, now))
    }

    @Test fun aNewPhoneReadsTheServersKeysOnceAndDeletesWhatItsLogNoLongerHas() {
        // Another phone on the account sent s0, which this log has since deleted.
        lifts.sync(state(session("s0", "2026-10-01T10:00:00-08:00", 600, set("s0", "squat", 100, 5)), *week.toTypedArray()), now)
        prefs.edit().remove(Lifts.SENT).commit()
        server.requests.clear()
        lifts.sync(state(*week.toTypedArray()), now)
        assertEquals(setOf("s1" to "squat", "s1" to "bench", "s2" to "deadlift"), stored().keys)
        assertEquals(1, server.requests.count { it.startsWith("GET rest/v1/lifts") })
        server.requests.clear()
        lifts.sync(state(*week.toTypedArray()), now)
        assertEquals(0, liftRequests())
    }

    @Test fun serverFullAndLiftsFullStopTheRunAndTheNextRunSendsWhatIsLeft() {
        server.serverFull = true
        assertEquals(LiftsResult.ServerFull, lifts.sync(state(*week.toTypedArray()), now))
        server.serverFull = false
        server.maxLifts = 2
        assertEquals(LiftsResult.Full, lifts.sync(state(*week.toTypedArray()), now))
        assertEquals(0, stored().size)
        server.maxLifts = 10_000
        assertEquals(LiftsResult.Done, lifts.sync(state(*week.toTypedArray()), now))
        assertEquals(3, stored().size)
    }

    @Test fun aRowTheServerRefusesIsFoundAndNotSentAgainUntilItChanges() {
        server.refuseLift = { it["exercise"]!!.jsonPrimitive.content == "bench" }
        assertEquals(LiftsResult.Done, lifts.sync(state(*week.toTypedArray()), now))
        assertEquals(setOf("s1" to "squat", "s2" to "deadlift"), stored().keys)
        server.requests.clear()
        lifts.sync(state(*week.toTypedArray()), now)
        assertEquals(0, liftRequests())
        server.refuseLift = { false }
        val heavier = week[0].copy(sets = week[0].sets.map { if (it.exercise == "bench") it.copy(weight = 155) else it })
        lifts.sync(state(heavier, week[1]), now)
        assertEquals("155", stored().getValue("s1" to "bench")["top_weight_lb"])
    }

    @Test fun offlineMidwayKeepsWhatWentUp() {
        val many = (1..600).map { i -> session("s$i", "2026-11-01T10:00:00-08:00", 600, set("s$i", "squat", 100, 5)) }
        var posts = 0
        server.refuseLift = { false }
        val api = Supabase("https://test.supabase.co", "sb_publishable_test") { m, u, h, b ->
            if (m == "POST" && u.endsWith("/lifts") && ++posts == 2) throw java.io.IOException("No route to host") else server.send(m, u, h, b)
        }
        val flaky = Lifts(api, Account(api, prefs), prefs)
        assertThrows(Waits::class.java) { flaky.sync(state(*many.toTypedArray()), now) }
        assertEquals(500, stored().size)
        server.requests.clear()
        lifts.sync(state(*many.toTypedArray()), now)
        assertEquals("only the 100 left go up", listOf("POST rest/v1/lifts"), server.requests)
        assertEquals(600, stored().size)
    }

    @Test fun clearedSendsEverythingAgainWithoutReadingTheServer() {
        lifts.sync(state(*week.toTypedArray()), now)
        server.lifts("u1").clear()
        lifts.cleared()
        server.requests.clear()
        lifts.sync(state(*week.toTypedArray()), now)
        assertTrue(server.requests.none { it.startsWith("GET") })
        assertEquals(3, stored().size)
    }
}
