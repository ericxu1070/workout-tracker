package dev.gzclp.tracker.account

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.util.Base64
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * The app's own [Http], [Account] and [Backup] against the local stack (`supabase start`), so the protocol is proved on the real
 * database, not only on [FakeSupabase]. Skipped unless the stack's values are in the environment, as `supabase status -o env`
 * prints them:
 * `eval "$(supabase status -o env)"; export API_URL PUBLISHABLE_KEY JWT_SECRET DB_URL; ./gradlew testDebugUnitTest --tests '*LocalStackTest'`.
 * Users are made in SQL and their tokens signed with the local JWT secret, as `supabase/smoke.sh` does: local only.
 * CI's database job runs it with `LOCAL_STACK=required`, where missing values fail the test instead.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class LocalStackTest {
    private val env = listOf("API_URL", "PUBLISHABLE_KEY", "JWT_SECRET", "DB_URL").associateWith { System.getenv(it) }
    private val prefs get() = ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("local-stack", Context.MODE_PRIVATE)
    private val sent = mutableListOf<String>()
    private var beforePost: () -> Unit = {}
    private val api by lazy {
        Supabase(env.getValue("API_URL")!!, env.getValue("PUBLISHABLE_KEY")!!) { method, url, headers, body ->
            sent += "$method ${url.removePrefix(env.getValue("API_URL")!! + "/")}"
            if (method == "POST" && url.endsWith("/rest/v1/log_lines")) beforePost().also { beforePost = {} }
            Http.send(method, url, headers, body)
        }
    }

    @Before fun stack() {
        val missing = env.filterValues { it == null }.keys
        // CI's database job sets LOCAL_STACK=required, so a broken env step fails there instead of skipping.
        check(missing.isEmpty() || System.getenv("LOCAL_STACK") != "required") { "the local stack's values are not in the environment: $missing" }
        assumeTrue("the local stack's values are not in the environment", missing.isEmpty())
    }

    private fun psql(sql: String): String {
        val p = ProcessBuilder("psql", env.getValue("DB_URL"), "-qtAX", "-v", "ON_ERROR_STOP=1", "-c", sql).redirectErrorStream(true).start()
        val out = p.inputStream.readBytes().decodeToString()
        check(p.waitFor() == 0) { out }
        return out.trim()
    }

    /** A fresh local user, signed in on a new phone with a token the local Auth would sign. */
    private fun user(n: Int, expiresIn: Long = 3600, refresh: String = "none"): Pair<String, Account> {
        val id = "00000000-0000-4000-8000-0000000000%02x".format(0xc0 + n)
        psql("delete from auth.users where id = '$id'; insert into auth.users (id, aud, role) values ('$id', 'authenticated', 'authenticated')")
        prefs.edit().clear().commit()
        val account = Account(api, prefs)
        val exp = System.currentTimeMillis() / 1000 + expiresIn
        account.adopt(Session(jwt(id, exp), refresh, exp, id, "user$n@example.com"))
        return id to account
    }

    private fun jwt(sub: String, exp: Long): String {
        val b64 = Base64.getUrlEncoder().withoutPadding()
        val head = b64.encodeToString("""{"alg":"HS256","typ":"JWT"}""".toByteArray())
        val body = b64.encodeToString("""{"sub":"$sub","role":"authenticated","aud":"authenticated","exp":$exp}""".toByteArray())
        val mac = Mac.getInstance("HmacSHA256").apply { init(SecretKeySpec(env.getValue("JWT_SECRET")!!.toByteArray(), "HmacSHA256")) }
        return "$head.$body." + b64.encodeToString(mac.doFinal("$head.$body".toByteArray()))
    }

    private fun line(seq: Int, extra: String = "") = """{"v":2,"seq":$seq,"ts":"2026-11-30T18:42:05-08:00","type":"water","ml":250$extra}"""
    private fun log(n: Int) = (1..n).joinToString("") { line(it) + "\n" }

    @Test fun backupAndRestoreAreByteForByteAndRefusalsAreTheWordsTheAppReads() {
        val (id, account) = user(1)
        val backup = Backup(api, account)
        assertEquals(BackupResult.Done(2500), backup.run(log(2500).toByteArray()))
        assertEquals(3, sent.count { it == "POST rest/v1/log_lines" })
        assertEquals(log(2500), backup.download())
        // Up to date: one look at the head, nothing sent.
        sent.clear()
        assertEquals(BackupResult.Done(2500), backup.run(log(2500).toByteArray()))
        assertEquals(listOf("GET rest/v1/log_lines?select=seq,line&order=seq.desc&limit=1"), sent)
        // This phone's line 2500 is not the backup's.
        assertEquals(BackupResult.Diverged(2500), backup.run((log(2499) + line(2500, ",\"x\":1") + "\n").toByteArray()))
        // Another phone sends line 2501 between this phone's look and its upload: the server answers log_conflict.
        beforePost = { psql("insert into public.log_lines (user_id, seq, line) values ('$id', 2501, '${line(2501, ",\"other\":true")}')") }
        assertEquals(BackupResult.Diverged(null), backup.run(log(2501).toByteArray()))
        // Another phone deletes the backup between the two steps: log_gap, and the run starts again from line 1.
        psql("delete from public.log_lines where user_id = '$id' and seq = 2501")
        beforePost = { account.call { api.rest("POST", "rpc/delete_backup", it, "{}") } }
        assertEquals(BackupResult.Done(2600), backup.run(log(2600).toByteArray()))
        assertEquals(log(2600), backup.download())
    }

    @Test fun aFullBackupAndAFullServerBothStopWithNothingLost() {
        val (id, account) = user(2)
        val backup = Backup(api, account)
        // 99,999 lines put straight in, then the app's upload passes 100,000.
        val csv = File.createTempFile("lines", ".csv").apply {
            bufferedWriter().use { w -> for (i in 1..99_999) w.append(id).append(',').append(i.toString()).append(",\"").append(line(i).replace("\"", "\"\"")).append("\"\n") }
        }
        psql("\\copy public.log_lines (user_id, seq, line) from '${csv.path}' csv")
        assertEquals(BackupResult.Full, backup.run(log(100_001).toByteArray()))
        assertEquals("99999", psql("select count(*) from public.log_lines where user_id = '$id'"))

        val (_, other) = user(3)
        psql("drop table if exists public.zz_padding; create unlogged table public.zz_padding (filler text); alter table public.zz_padding alter column filler set storage external; insert into public.zz_padding select repeat('x', 1000000) from generate_series(1, 420)")
        try {
            assertEquals(BackupResult.ServerFull, Backup(api, other).run(log(3).toByteArray()))
            // Reading still works, so a restore is never blocked.
            assertEquals(99_999, Backup.lines(backup.download().toByteArray()).size)
        } finally {
            psql("drop table public.zz_padding")
        }
        assertEquals(BackupResult.Done(3), Backup(api, other).run(log(3).toByteArray()))
    }

    @Test fun aRefreshTokenAuthRefusesMeansSignInAgain() {
        val (_, account) = user(4, expiresIn = -60, refresh = "not-a-real-refresh-token")
        assertThrows(Expired::class.java) { Backup(api, account).head() }
        assertTrue(account.expired)
    }

    @Test fun aStrangerReadsNothingAndDeletingTheAccountRemovesIt() {
        val (id, account) = user(5)
        Backup(api, account).run(log(3).toByteArray())
        val (_, stranger) = user(6)
        assertEquals("[]", stranger.call { api.rest("GET", "log_lines?select=seq,line&user_id=eq.$id", it) }.body)
        Backup(api, account).delete()
        assertEquals("0", psql("select count(*) from public.log_lines where user_id = '$id'"))
        Backup(api, account).deleteAccount()
        assertNull(account.session)
        assertEquals("0", psql("select count(*) from auth.users where id = '$id'"))
        assertFalse(prefs.contains("session"))
    }
}
