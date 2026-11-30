package dev.gzclp.tracker.account

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** Sign-in with a nonce, the session kept only in its own preferences file, refreshing it as it expires, and signing out. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AccountTest {
    private var clock = 1_800_000_000L
    private val server = FakeSupabase { clock }
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val prefs = context.getSharedPreferences(Account.FILE, Context.MODE_PRIVATE)
    private val api = Supabase("https://test.supabase.co", "sb_publishable_test", server)
    private lateinit var account: Account

    @Before fun fresh() {
        prefs.edit().clear().commit()
        account = Account(api, prefs) { clock }
    }

    private fun ping() = account.call { api.rest("GET", "log_lines?select=seq,line&order=seq.desc&limit=1", it) }

    @Test fun signingInSendsTheRawNonceForTheHashGoogleSigned() {
        val nonce = "a".repeat(64)
        val s = account.signIn(server.idToken("lifter@example.com", GoogleSignIn.sha256(nonce)), nonce)
        assertEquals("lifter@example.com", s.email)
        assertEquals("Sam Lifter", s.name)
        // Kept across a restart, in the account's own file.
        assertEquals(s, Account(api, prefs) { clock }.session)
        // A token Google signed for another nonce is refused, and nothing is kept.
        account.signOut()
        assertThrows(AccountException::class.java) { account.signIn(server.idToken("lifter@example.com", GoogleSignIn.sha256("other")), nonce) }
        assertNull(account.session)
    }

    @Test fun theNonceHashIsLowercaseHexSha256() =
        assertEquals("2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", GoogleSignIn.sha256("hello"))

    @Test fun anExpiringTokenIsRefreshedFirstAndEachRefreshTokenIsUsedOnce() {
        val first = server.session()
        account.adopt(first)
        assertTrue(ping().ok)
        clock += 3600 - 30
        assertTrue(ping().ok)
        assertEquals(1, server.requests.count { it.startsWith("POST auth/v1/token?grant_type=refresh_token") })
        val second = account.session!!
        assertNotEquals(first.refresh, second.refresh)
        // The refresh answer named no user; who it is stays.
        assertEquals(first.email, second.email)
        assertEquals(first.userId, second.userId)
    }

    @Test fun aTokenTheServerCallsExpiredIsRefreshedAndTheRequestSentAgain() {
        // The phone's clock runs behind: it thinks the token has an hour left.
        account.adopt(server.session().copy(expiresAt = clock + 7200))
        clock += 3601
        val r = ping()
        assertTrue(r.ok)
        assertEquals(3, server.requests.size)
    }

    @Test fun aRefusedRefreshTokenMeansSignInAgainAndSendsNothingMore() {
        account.adopt(server.session().copy(refresh = "revoked"))
        clock += 7200
        assertThrows(Expired::class.java) { ping() }
        assertTrue(account.expired)
        assertTrue(Account(api, prefs) { clock }.expired)
        server.requests.clear()
        assertThrows(Expired::class.java) { ping() }
        assertTrue(server.requests.isEmpty())
        // Who it was stays on screen, to sign in again as.
        assertEquals("lifter@example.com", account.session?.email)
    }

    @Test fun aRefreshThatFailsForLackOfNetworkOrAPausedProjectOnlyWaits() {
        account.adopt(server.session())
        clock += 7200
        server.paused = true
        assertThrows(Waits::class.java) { ping() }
        assertFalse(account.expired)
        server.paused = false
        server.offline = true
        assertTrue(assertThrows(Waits::class.java) { ping() }.offline)
        server.offline = false
        assertTrue(ping().ok)
    }

    @Test fun signingOutForgetsTheSessionAtOnceAndTheServerIsToldAfter() {
        val s = server.session()
        account.adopt(s)
        val old = account.signOut()
        assertNull(account.session)
        assertNull(prefs.getString("session", null))
        assertThrows(SignedOut::class.java) { ping() }
        account.logout(old!!)
        assertTrue(server.requests.contains("POST auth/v1/logout?scope=local"))
    }

    @Test fun aRefreshInFlightWhenSigningOutKeepsNothing() {
        account.adopt(server.session())
        clock += 7200
        server.duringRefresh = { account.clear() }
        assertThrows(SignedOut::class.java) { ping() }
        assertNull(account.session)
        assertNull(prefs.getString("session", null))
    }

    @Test fun theSessionStaysOutOfAndroidBackupAndDeviceTransfer() {
        val rules = File("src/main/res/xml/data_extraction_rules.xml").readText()
        val excluded = Regex("""<exclude domain="sharedpref" path="${Account.FILE}.xml"\s*/>""").findAll(rules).count()
        assertEquals(2, excluded)
        assertTrue(File("src/main/AndroidManifest.xml").readText().contains("""android:allowBackup="false""""))
    }
}
