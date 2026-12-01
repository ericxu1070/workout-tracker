package dev.gzclp.tracker.account

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.ZoneId
import java.util.Base64
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * The app's [Challenges] against the local stack, so what it sends and how it reads the answers are proved on the real database, as
 * [LocalStackTest] proves backup and Social: `eval "$(supabase status -o env)"; export API_URL PUBLISHABLE_KEY JWT_SECRET DB_URL;
 * ./gradlew testDebugUnitTest --tests '*LocalStackTest'`. Skipped without those values, except in CI's database job (`LOCAL_STACK=required`).
 * Three users chained by friendship, Ada and Ben, Ben and Cal; dates are moved back in SQL to reach later states.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class ChallengesLocalStackTest {
    private val env = listOf("API_URL", "PUBLISHABLE_KEY", "JWT_SECRET", "DB_URL").associateWith { System.getenv(it) }
    private val api by lazy { Supabase(env.getValue("API_URL")!!, env.getValue("PUBLISHABLE_KEY")!!, Http) }
    private val la = ZoneId.of("America/Los_Angeles")
    private val today get() = LocalDate.now(la)

    @Before fun stack() {
        val missing = env.filterValues { it == null }.keys
        check(missing.isEmpty() || System.getenv("LOCAL_STACK") != "required") { "the local stack's values are not in the environment: $missing" }
        assumeTrue("the local stack's values are not in the environment", missing.isEmpty())
    }

    private fun psql(sql: String): String {
        val p = ProcessBuilder("psql", env.getValue("DB_URL"), "-qtAX", "-v", "ON_ERROR_STOP=1", "-c", sql).redirectErrorStream(true).start()
        val out = p.inputStream.readBytes().decodeToString()
        check(p.waitFor() == 0) { out }
        return out.trim()
    }

    private fun id(n: Int) = "00000000-0000-4000-8000-0000000000%02x".format(0xd0 + n)

    /** A fresh local user with a profile named [name], signed in on a new phone. */
    private fun user(n: Int, name: String): Challenges {
        val id = id(n)
        psql(
            "delete from auth.users where id = '$id'; insert into auth.users (id, aud, role) values ('$id', 'authenticated', 'authenticated');" +
                "insert into public.profiles (user_id, display_name) values ('$id', '$name')",
        )
        val prefs = ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("challenges-stack-$n", Context.MODE_PRIVATE)
        prefs.edit().clear().commit()
        val account = Account(api, prefs)
        val exp = System.currentTimeMillis() / 1000 + 3600
        account.adopt(Session(jwt(id, exp), "none", exp, id, "user$n@example.com"))
        return Challenges(api, account)
    }

    private fun friends(a: Int, b: Int) = psql("insert into public.friendships (requester, addressee, status) values ('${id(a)}', '${id(b)}', 'accepted')")

    private fun jwt(sub: String, exp: Long): String {
        val b64 = Base64.getUrlEncoder().withoutPadding()
        val head = b64.encodeToString("""{"alg":"HS256","typ":"JWT"}""".toByteArray())
        val body = b64.encodeToString("""{"sub":"$sub","role":"authenticated","aud":"authenticated","exp":$exp}""".toByteArray())
        val mac = Mac.getInstance("HmacSHA256").apply { init(SecretKeySpec(env.getValue("JWT_SECRET")!!.toByteArray(), "HmacSHA256")) }
        return "$head.$body." + b64.encodeToString(mac.doFinal("$head.$body".toByteArray()))
    }

    /** One session of [exercise] for user [n], [daysAgo] days before now, its best set worth [e1rm] lb. */
    private fun trained(n: Int, daysAgo: Int, e1rm: Int, exercise: String = "squat") = psql(
        "insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb) " +
            "values ('${id(n)}', gen_random_uuid()::text, '$exercise', 'Squat', now() - interval '$daysAgo days', 3600, $e1rm, 1, 3, $e1rm)",
    )

    /** Moves challenge [c] [days] days earlier, so its later states come now. */
    private fun back(c: String, days: Int) = psql("update private.challenges set starts_on = starts_on - $days where id = '$c'")

    @Test fun aChainOfFriendsStartsJoinsDeclinesAndReadsEachBoard() {
        val ada = user(1, "Ada")
        val ben = user(2, "Ben")
        val cal = user(3, "Cal")
        friends(1, 2)
        friends(2, 3)

        // Days lifted, from today, Ada and Ben.
        val days = ada.start(ChallengeKind.Days, null, today, 2, la, listOf(id(2)))
        val invite = ben.list().single()
        assertEquals(listOf(days, "Ada", false, ChallengeKind.Days, ChallengeState.Invited, 1, 2), invite.run { listOf(id, starter, mine, kind, state, members, weeks) })
        assertEquals(today, invite.startsOn)
        assertEquals(la, invite.zone)
        assertEquals(today.atStartOfDay(la).toInstant(), invite.startsAt)
        assertEquals(today.plusDays(14).atStartOfDay(la).toInstant(), invite.endsAt)
        assertTrue("an invitee reads no board", ben.board(days).isEmpty())
        assertTrue("Cal is not in it", cal.list().isEmpty())
        ben.join(days)
        ben.join(days)
        trained(2, 0, 200)
        assertEquals(listOf(Standing("Ben", 1.0, 1, true), Standing("Ada", 0.0, 2, false)), ben.board(days))
        assertEquals(listOf(Standing("Ben", 1.0, 1, false), Standing("Ada", 0.0, 2, true)), ada.board(days))
        assertEquals(ChallengeState.Running, ada.list().single().state)
        assertEquals(2, ada.list().single().members)

        // Strength gain on the squat, Ben's, with Ada and Cal, who are not each other's friends. Cal declines.
        val squat = ben.start(ChallengeKind.Strength, "squat", today.plusDays(1), 1, la, listOf(id(1), id(3)))
        assertEquals("Squat", cal.list().single().name)
        cal.leave(squat)
        assertTrue(cal.list().isEmpty())
        assertThrows(Refused::class.java) { cal.join(squat) }.also { assertEquals(Refusal.NotInvited, it.why) }
        ada.join(squat)
        assertEquals(ChallengeState.Upcoming, ada.list().first { it.id == squat }.state)
        back(squat, 1)
        trained(2, 3, 300)
        trained(2, 0, 315)
        val board = ada.board(squat)
        assertEquals(listOf(Standing("Ben", 5.0, 1, false), Standing("Ada", null, null, true)), board)

        // Refusals come back as the words the app shows.
        assertEquals(Refusal.NotAFriend, assertThrows(Refused::class.java) { ada.start(ChallengeKind.Days, null, today, 1, la, listOf(id(3))) }.why)
        assertEquals(Refusal.BadStartDate, assertThrows(Refused::class.java) { ada.start(ChallengeKind.Days, null, today.minusDays(2), 1, la, listOf(id(2))) }.why)
        assertEquals(Refusal.NoInvites, assertThrows(Refused::class.java) { ada.start(ChallengeKind.Days, null, today, 1, la, emptyList()) }.why)
        // The server names the lift from the starter's own rows, so one they never backed up is refused.
        assertEquals(Refusal.UnknownLift, assertThrows(Refused::class.java) { ada.start(ChallengeKind.Strength, "deadlift", today, 1, la, listOf(id(2))) }.why)
        // A phone set to a fixed offset sends its Etc/GMT zone, which the server takes.
        val fixed = ada.start(ChallengeKind.Days, null, LocalDate.now(ZoneId.of("GMT+03:00")), 1, ZoneId.of("GMT+03:00"), listOf(id(2)))
        assertEquals(ZoneId.of("Etc/GMT-3"), ada.list().first { it.id == fixed }.zone)

        // Joining closes at midnight ending the start date: the invite lapses, and too few in calls it off.
        back(fixed, 1)
        assertEquals(Refusal.JoiningClosed, assertThrows(Refused::class.java) { ben.join(fixed) }.why)
        assertNull(ben.list().firstOrNull { it.id == fixed })
        assertEquals(ChallengeState.CalledOff, ada.list().first { it.id == fixed }.state)

        // Over: the board is final.
        back(days, 14)
        assertEquals(ChallengeState.Ended, ben.list().first { it.id == days }.state)
        assertEquals(1, ben.board(days).first { it.me }.place)

        // The starter cancels before joining closes: gone for everyone.
        val cancelled = ada.start(ChallengeKind.Days, null, today.plusDays(3), 4, la, listOf(id(2)))
        ben.join(cancelled)
        ada.leave(cancelled)
        assertNull(ben.list().firstOrNull { it.id == cancelled })
    }
}
