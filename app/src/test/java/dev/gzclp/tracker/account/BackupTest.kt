package dev.gzclp.tracker.account

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The backup protocol of `supabase/README.md` against a server that refuses what the real one refuses. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class BackupTest {
    private var clock = 1_800_000_000L
    private val server = FakeSupabase { clock }
    private val prefs = ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("account-test", Context.MODE_PRIVATE)
    private lateinit var account: Account
    private lateinit var backup: Backup

    @Before fun signIn() {
        prefs.edit().clear().commit()
        val api = Supabase("https://test.supabase.co", "sb_publishable_test", server)
        account = Account(api, prefs) { clock }
        account.adopt(server.session("u1"))
        backup = Backup(api, account)
    }

    private fun line(seq: Int, note: String = "") = """{"v":2,"seq":$seq,"ts":"2026-11-30T09:00:00-08:00","type":"BodyWeightLogged","weight":180$note}"""
    private fun log(n: Int, from: Int = 1) = (from..n).joinToString("") { line(it) + "\n" }.toByteArray()
    private fun posts() = server.requests.count { it == "POST rest/v1/log_lines" }

    @Test fun theFirstBackupSendsEveryLineInBatchesOfAThousandExactlyAsWritten() {
        assertEquals(BackupResult.Done(2500), backup.run(log(2500)))
        assertEquals(3, posts())
        assertEquals(log(2500).decodeToString(), server.log("u1").values.joinToString("") { it + "\n" })
    }

    @Test fun laterRunsSendOnlyTheNewLinesAndNothingWhenUpToDate() {
        backup.run(log(10))
        server.requests.clear()
        assertEquals(BackupResult.Done(12), backup.run(log(12)))
        assertEquals(listOf("GET rest/v1/log_lines?select=seq,line&order=seq.desc&limit=1", "POST rest/v1/log_lines"), server.requests)
        server.requests.clear()
        backup.run(log(12))
        assertEquals(0, posts())
    }

    @Test fun aServerLineThatDiffersFromThePhonesStopsWithoutSending() {
        backup.run(log(5))
        val phone = (log(4).decodeToString() + line(5, ",\"note\":1") + "\n" + line(6) + "\n").toByteArray()
        server.requests.clear()
        assertEquals(BackupResult.Diverged(5), backup.run(phone))
        assertEquals(0, posts())
    }

    @Test fun aPhoneWithFewerLinesThanTheBackupHasDiverged() {
        backup.run(log(5))
        assertEquals(BackupResult.Diverged(5), backup.run(log(3)))
        assertEquals(BackupResult.Diverged(5), backup.run(ByteArray(0)))
    }

    @Test fun anotherPhoneWritingTheSameLineFirstIsAConflictToAskAbout() {
        server.beforePost = { server.log("u1")[1] = line(1, ",\"other\":true") }
        assertEquals(BackupResult.Diverged(null), backup.run(log(3)))
    }

    @Test fun aGapStartsAgainFromTheServersNewHead() {
        backup.run(log(5))
        // Another phone runs delete_backup between this phone's two steps: lines 6 on would land on nothing.
        var once = true
        server.beforePost = { if (once) server.log("u1").clear().also { once = false } }
        assertEquals(BackupResult.Done(8), backup.run(log(8)))
        assertEquals(8, server.log("u1").size)
    }

    @Test fun aFullBackupStopsAndSaysSo() {
        server.maxLines = 1500
        assertEquals(BackupResult.Full, backup.run(log(2000)))
        assertEquals(1000, server.log("u1").size)
    }

    @Test fun aFullServerStopsQuietlyWithNothingLost() {
        server.serverFull = true
        assertEquals(BackupResult.ServerFull, backup.run(log(3)))
        assertEquals(1, posts())
        assertTrue(server.log("u1").isEmpty())
    }

    @Test fun noNetworkAndAPausedProjectBothWait() {
        server.offline = true
        assertTrue(assertThrows(Waits::class.java) { backup.run(log(3)) }.offline)
        server.offline = false
        server.paused = true
        assertFalse(assertThrows(Waits::class.java) { backup.run(log(3)) }.offline)
    }

    @Test fun aLineTheServerWouldRefuseStopsAtThatLine() {
        val tooLong = line(3, ",\"note\":\"" + "x".repeat(Backup.MAX_LINE) + "\"")
        val phone = (log(2).decodeToString() + tooLong + "\n" + line(4) + "\n").toByteArray()
        assertEquals(BackupResult.Stuck(3), backup.run(phone))
        assertEquals(2, server.log("u1").size)
        server.log("u1").clear()
        assertEquals(BackupResult.Stuck(1), backup.run("not json\n".toByteArray()))
    }

    @Test fun restoreReadsEveryPageInOrderAndAnEmptyBackupIsEmpty() {
        assertEquals("", backup.download())
        backup.run(log(2345))
        assertEquals(log(2345).decodeToString(), backup.download())
        assertTrue(server.requests.contains("GET rest/v1/log_lines?select=seq,line&seq=gt.2000&order=seq&limit=1000"))
    }

    @Test fun deletingTheBackupLeavesTheAccountAndDeletingTheAccountSignsOut() {
        backup.run(log(3))
        backup.delete()
        assertTrue(server.log("u1").isEmpty())
        assertEquals("lifter@example.com", account.session?.email)
        backup.deleteAccount()
        assertNull(account.session)
        assertFalse("u1" in server.users)
        assertNull(prefs.getString("session", null))
    }
}
