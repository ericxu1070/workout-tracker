package dev.gzclp.tracker.oracle

import android.content.Context
import android.content.SharedPreferences
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.account.Account
import dev.gzclp.tracker.account.AccountException
import dev.gzclp.tracker.account.Backup
import dev.gzclp.tracker.account.BackupResult
import dev.gzclp.tracker.account.Circle
import dev.gzclp.tracker.account.FriendLift
import dev.gzclp.tracker.account.Lifts
import dev.gzclp.tracker.account.Reply
import dev.gzclp.tracker.account.Session
import dev.gzclp.tracker.account.Social
import dev.gzclp.tracker.account.Supabase
import dev.gzclp.tracker.account.Waits
import dev.gzclp.tracker.engine.NormLift
import dev.gzclp.tracker.engine.Norms
import dev.gzclp.tracker.engine.Peer
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.overall
import dev.gzclp.tracker.log.peer
import dev.gzclp.tracker.log.standing
import dev.gzclp.tracker.oracle.EngineCasesB.j
import dev.gzclp.tracker.ui.AccountBusy
import dev.gzclp.tracker.ui.AccountUi
import dev.gzclp.tracker.ui.BackupState
import dev.gzclp.tracker.ui.backupLine
import dev.gzclp.tracker.ui.Fmt
import dev.gzclp.tracker.ui.closest
import dev.gzclp.tracker.ui.describe
import dev.gzclp.tracker.ui.displayName
import dev.gzclp.tracker.ui.friendCode
import dev.gzclp.tracker.ui.leadSentence
import dev.gzclp.tracker.ui.matchups
import dev.gzclp.tracker.ui.normsSource
import dev.gzclp.tracker.ui.ordinal
import dev.gzclp.tracker.ui.ratedLifts
import dev.gzclp.tracker.ui.score
import dev.gzclp.tracker.ui.sharingLine
import dev.gzclp.tracker.ui.showCode
import dev.gzclp.tracker.ui.trend
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import java.io.IOException
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/**
 * The account's requests as the Kotlin code builds them, for the Flutter port to send byte for byte: [Account], [Backup], [Lifts]
 * and [Social] run against a recording [dev.gzclp.tracker.account.Transport] that answers from a script, from seeded synthetic logs,
 * and each case keeps every request (method, URL, headers, body), each step's result and the account file afterwards (the session,
 * `liftsSent`). A script that runs out of answers stands for no network. The pure text and pairing functions of Social and Account
 * follow in `account_text`.
 */
object AccountCases {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf("account" to ::scripts, "account_text" to ::texts)

    const val URL = "https://example.supabase.co"
    const val KEY = "sb_publishable_test"
    const val ME = "00000000-0000-4000-8000-0000000000a1"
    const val FRIEND = "00000000-0000-4000-8000-0000000000b2"
    const val NOW = 1_796_500_000L

    private var file = 0

    private fun prefs(): SharedPreferences =
        ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("account-case-${file++}", Context.MODE_PRIVATE)

    private fun session(expiresAt: Long = NOW + 3600, email: String? = "lifter@example.com", name: String? = "Sam Lifter") =
        Json.encodeToString(Session.serializer(), Session("access-1", "refresh-1", expiresAt, ME, email, name))

    private fun ok(body: String = "") = listOf(200, body)
    private fun no(code: Int, word: String) = listOf(code, """{"code":"P0001","message":"$word"}""")

    /** Runs [ops] on a fresh phone whose account file holds [seed] and whose log is [log]; [replies] answer in order. */
    private fun script(name: String, log: List<String>, seed: Map<String, Any?>, replies: List<List<Any>>, ops: List<Map<String, Any?>>): JsonElement {
        val p = prefs()
        p.edit().apply {
            seed.forEach { (k, v) ->
                when (v) {
                    is String -> putString(k, v)
                    is Boolean -> putBoolean(k, v)
                    is Long -> putLong(k, v)
                    is Int -> putLong(k, v.toLong())
                }
            }
        }.commit()
        val queue = ArrayDeque(replies)
        val sent = mutableListOf<Any?>()
        val api = Supabase(URL, KEY) { method, url, headers, body ->
            sent += mapOf("method" to method, "url" to url, "headers" to headers.entries.map { listOf(it.key, it.value) }, "body" to body)
            val r = queue.removeFirstOrNull() ?: throw IOException("no network")
            Reply(r[0] as Int, r[1] as String)
        }
        val account = Account(api, p) { NOW }
        val backup = Backup(api, account)
        val lifts = Lifts(api, account, p)
        val social = Social(api, account)
        var lines = log
        val results = ops.map { op ->
            runCatching {
                when (op["op"]) {
                    "signIn" -> account.signIn(op["idToken"] as String, op["nonce"] as String).let { Json.encodeToString(Session.serializer(), it) }
                    "adopt" -> account.adopt(Json.decodeFromString(Session.serializer(), op["session"] as String)).let { null }
                    "signOut" -> account.signOut()?.let { Json.encodeToString(Session.serializer(), it) }
                    "logout" -> account.logout(Json.decodeFromString(Session.serializer(), op["session"] as String)).let { null }
                    "log" -> {
                        @Suppress("UNCHECKED_CAST")
                        lines = lines + (op["lines"] as List<String>)
                        null
                    }
                    "backup" -> backupResult(backup.run(lines.joinToString("") { "$it\n" }.toByteArray()))
                    "head" -> backup.head()?.let { listOf(it.first, it.second) }
                    "download" -> backup.download()
                    "deleteBackup" -> backup.delete().let { null }
                    "deleteAccount" -> backup.deleteAccount().let { null }
                    "lifts" -> lifts.sync(state(lines), OffsetDateTime.parse(op["now"] as String)).name
                    "liftsCleared" -> lifts.cleared().let { null }
                    "circle" -> circle(social.circle())
                    "createProfile" -> social.createProfile(op["name"] as String).let { null }
                    "rename" -> social.rename(op["name"] as String).let { null }
                    "request" -> social.request(op["code"] as String).name
                    "accept" -> social.accept(op["id"] as String).let { null }
                    "remove" -> social.remove(op["id"] as String).let { null }
                    "history" -> social.history(op["id"] as String).map(::friendLift)
                    else -> error("unknown op ${op["op"]}")
                }
            }.getOrElse { e ->
                when (e) {
                    is Waits -> mapOf("throws" to "Waits", "message" to e.message, "offline" to e.offline)
                    is AccountException -> mapOf("throws" to e.javaClass.simpleName, "message" to e.message)
                    else -> mapOf("throws" to "other")
                }
            }
        }
        val after = p.all.toSortedMap().mapValues { (_, v) -> v }
        return j(mapOf("in" to mapOf("name" to name, "log" to log, "prefs" to seed, "replies" to replies, "ops" to ops), "out" to mapOf("sent" to sent, "results" to results, "prefs" to after)))
    }

    private fun state(lines: List<String>) = AppState.fold(lines.mapNotNull { LogCodec.decode(it) })

    private fun backupResult(r: BackupResult): Any? = when (r) {
        is BackupResult.Done -> mapOf("done" to r.lines)
        is BackupResult.Diverged -> mapOf("diverged" to r.lines)
        BackupResult.Full -> "full"
        BackupResult.ServerFull -> "server_full"
        is BackupResult.Stuck -> mapOf("stuck" to r.seq)
    }

    private fun circle(c: Circle) = mapOf(
        "name" to c.name, "code" to c.code,
        "friends" to c.friends.map { listOf(it.id, it.name) }, "incoming" to c.incoming.map { listOf(it.id, it.name) }, "outgoing" to c.outgoing,
    )

    private fun friendLift(l: FriendLift) =
        listOf(l.user, l.session, l.exercise, l.name, l.startedAt.toEpochSecond(), l.startedAt.offset.totalSeconds, l.e1rm)

    private fun line(seq: Int, ts: String, type: String, body: String) = """{"v":2,"seq":$seq,"ts":"$ts","type":"$type"$body}"""

    private fun water(seq: Int) = line(seq, "2026-11-30T18:42:05-08:00", "water", ""","ml":250""")

    private fun waters(n: Int, from: Int = 1) = (from until from + n).map(::water)

    private const val PROGRAM = ""","five_rm":{"squat":200,"bench":150,"deadlift":250,"ohp":100},"program":"gzclp""""

    private fun set(seq: Int, ts: String, session: String, ex: String, i: Int, reps: Int, weight: Int, extra: String = "") =
        line(seq, ts, "set", ""","session_id":"$session","exercise":"$ex","tier":"custom","stage":"3x5","set_index":$i,"target_reps":5,"actual_reps":$reps,"target_weight":$weight,"weight":$weight,"amrap":false$extra""")

    private fun start(seq: Int, ts: String, session: String) = line(seq, ts, "session_start", ""","session_id":"$session","program":"gzclp","day":"A1"""")

    private fun end(seq: Int, ts: String, session: String, started: String, sec: Int) =
        line(seq, ts, "session_end", ""","session_id":"$session","program":"gzclp","day":"A1","started_at":"$started","duration_sec":$sec""")

    /** A synthetic log with plain, bodyweight, assisted, hold and custom moves, names that need escaping, and sessions the server refuses. */
    val LIFTING: List<String> = run {
        var n = 0
        fun s() = ++n
        listOf(
            line(s(), "2026-11-02T07:00:00-08:00", "program_start", PROGRAM),
            line(s(), "2026-11-02T07:00:00-08:00", "exercise_define", ""","exercise":"squat","name":"Squat","lower":true"""),
            line(s(), "2026-11-02T07:00:00-08:00", "exercise_define", ""","exercise":"bench","name":"Bench press","lower":false"""),
            line(s(), "2026-11-02T07:00:00-08:00", "exercise_define", ""","exercise":"cable_kick","name":"  Kick \"back\" \\ 💪\u0007 ${"x".repeat(70)}","lower":false"""),
            line(s(), "2026-11-02T07:00:00-08:00", "exercise_define", ""","exercise":"odd_name","name":"\ud800 lone sep","lower":false"""),
            line(s(), "2026-11-02T07:05:00-08:00", "body_weight", ""","entry_id":"bw1","at":"2026-11-02T07:05:00-08:00","weight":180.0"""),
            start(s(), "2026-11-02T18:00:00-08:00", "s1"),
            set(s(), "2026-11-02T18:05:00-08:00", "s1", "squat", 0, 5, 225),
            set(s(), "2026-11-02T18:08:00-08:00", "s1", "squat", 1, 7, 225),
            set(s(), "2026-11-02T18:12:00-08:00", "s1", "squat", 2, 0, 245),
            set(s(), "2026-11-02T18:20:00-08:00", "s1", "bench", 0, 5, 155),
            set(s(), "2026-11-02T18:24:00-08:00", "s1", "bench", 1, 3, 165, ""","sets":3"""),
            end(s(), "2026-11-02T19:00:00-08:00", "s1", "2026-11-02T18:00:00-08:00", 3600),
            start(s(), "2026-11-04T06:30:00Z", "s2"),
            set(s(), "2026-11-04T06:35:00Z", "s2", "pull_up", 0, 8, 25),
            set(s(), "2026-11-04T06:36:00Z", "s2", "push_up", 0, 20, 0),
            set(s(), "2026-11-04T06:37:00Z", "s2", "assisted_pull_up", 0, 6, 40),
            set(s(), "2026-11-04T06:38:00Z", "s2", "dead_hang", 0, 0, 10, ""","seconds":45,"target_seconds":30"""),
            set(s(), "2026-11-04T06:39:00Z", "s2", "dead_hang", 1, 0, 0, ""","seconds":60,"target_seconds":30"""),
            set(s(), "2026-11-04T06:40:00Z", "s2", "cable_kick", 0, 12, 30),
            set(s(), "2026-11-04T06:41:00Z", "s2", "odd_name", 0, 10, 20),
            end(s(), "2026-11-04T07:30:00Z", "s2", "2026-11-04T06:30:00Z", 3600),
            start(s(), "2026-11-05T17:00:00+05:30", "s3"),
            set(s(), "2026-11-05T17:05:00+05:30", "s3", "squat", 0, 3, 255),
            set(s(), "2026-11-05T17:10:00+05:30", "s3", "deadlift", 0, 1, 315),
            end(s(), "2026-11-05T18:00:00+05:30", "s3", "2026-11-05T17:00:00+05:30", 3600),
            start(s(), "1999-12-31T10:00:00-08:00", "old"),
            set(s(), "1999-12-31T10:05:00-08:00", "old", "squat", 0, 5, 135),
            end(s(), "1999-12-31T11:00:00-08:00", "old", "1999-12-31T10:00:00-08:00", 3600),
            start(s(), "2026-11-06T10:00:00-08:00", "s${"9".repeat(65)}"),
            set(s(), "2026-11-06T10:05:00-08:00", "s${"9".repeat(65)}", "squat", 0, 5, 135),
            end(s(), "2026-11-06T11:00:00-08:00", "s${"9".repeat(65)}", "2026-11-06T10:00:00-08:00", 3600),
            start(s(), "2026-11-07T10:00:00-08:00", "long"),
            set(s(), "2026-11-07T10:05:00-08:00", "long", "bench", 0, 5, 135),
            end(s(), "2026-11-15T11:00:00-08:00", "long", "2026-11-07T10:00:00-08:00", 700_000),
            line(s(), "2026-11-08T12:00:00-08:00", "one_off", ""","id":"o1","exercise":"push_up","set_index":1,"actual_reps":15,"weight":10"""),
            start(s(), "2026-11-09T10:00:00-08:00", "s4"),
            set(s(), "2026-11-09T10:05:00-08:00", "s4", "bench", 0, 5, 160),
            end(s(), "2026-11-09T11:00:00-08:00", "s4", "2026-11-09T10:00:00-08:00", 3600),
            start(s(), "2027-01-09T10:00:00-08:00", "future"),
            set(s(), "2027-01-09T10:05:00-08:00", "future", "bench", 0, 5, 160),
            end(s(), "2027-01-09T11:00:00-08:00", "future", "2027-01-09T10:00:00-08:00", 3600),
        )
    }

    private val LIFTS_NOW = "2026-11-30T12:00:00-08:00"

    /** One session of [n] made-up exercises, for batches. */
    private fun wide(n: Int): List<String> = listOf(
        line(1, "2026-11-02T07:00:00-08:00", "program_start", PROGRAM),
        start(2, "2026-11-02T18:00:00-08:00", "w1"),
    ) + (0 until n).map { set(3 + it, "2026-11-02T18:05:00-08:00", "w1", "ex_$it", 0, 5, 100 + it) } +
        end(3 + n, "2026-11-02T19:00:00-08:00", "w1", "2026-11-02T18:00:00-08:00", 3600)

    private fun scripts(): List<JsonElement> {
        val s = session()
        val expiring = session(expiresAt = NOW + 30)
        val signedIn = mapOf("session" to s)
        val withSent = mapOf("session" to s, "liftsSent" to "")
        val refreshed = """{"access_token":"access-2","refresh_token":"refresh-2","expires_in":3600,"token_type":"bearer"}"""
        val signInReply = """{"access_token":"a","refresh_token":"r","expires_at":${NOW + 3600},"user":{"id":"$ME","email":"lifter@example.com","user_metadata":{"full_name":"Sam \"The\" Lifter","name":"Sam"}}}"""
        val big = "x".repeat(16_400)
        return listOf(
            script("sign in keeps who it is", emptyList(), emptyMap(), listOf(ok(signInReply)), listOf(mapOf("op" to "signIn", "idToken" to "id.token", "nonce" to "n\"once"))),
            script("sign in with only a name and expires_in", emptyList(), emptyMap(),
                listOf(ok("""{"access_token":"a","refresh_token":"r","expires_in":120,"user":{"id":"$ME","user_metadata":{"name":"Only Name"}}}""")),
                listOf(mapOf("op" to "signIn", "idToken" to "t", "nonce" to "n"))),
            script("a refused sign in says why", emptyList(), emptyMap(), listOf(listOf(400, """{"error":"invalid_grant","error_description":"Bad ID token"}"""), listOf(500, "oops"), listOf(422, """{"msg":"Unverified"}""")),
                List(3) { mapOf("op" to "signIn", "idToken" to "t", "nonce" to "n") }),
            script("a sign in answer without a refresh token", emptyList(), emptyMap(), listOf(ok("""{"access_token":"a","user":{"id":"x"}}""")),
                listOf(mapOf("op" to "signIn", "idToken" to "t", "nonce" to "n"), mapOf("op" to "signIn", "idToken" to "t", "nonce" to "n"))),
            script("signing out forgets and logs out", emptyList(), signedIn, listOf(ok()), listOf(mapOf("op" to "signOut"), mapOf("op" to "logout", "session" to s), mapOf("op" to "logout", "session" to session(expiresAt = NOW - 1)), mapOf("op" to "head"))),
            script("backup sends in batches of a thousand", waters(1001), signedIn, listOf(ok("[]"), listOf(201, ""), listOf(201, "")), listOf(mapOf("op" to "backup"))),
            script("backup with nothing new sends nothing", waters(3), signedIn, listOf(ok("""[{"seq":3,"line":${Json.encodeToString(JsonElement.serializer(), kotlinx.serialization.json.JsonPrimitive(water(3)))}}]""")), listOf(mapOf("op" to "backup"))),
            script("backup sends what the server lacks", waters(5), signedIn, listOf(ok("""[{"seq":2,"line":${Json.encodeToString(JsonElement.serializer(), kotlinx.serialization.json.JsonPrimitive(water(2)))}}]"""), listOf(201, "")), listOf(mapOf("op" to "backup"))),
            script("backup diverges on a different head or a longer server", waters(3), signedIn, listOf(ok("""[{"seq":3,"line":"other"}]"""), ok("""[{"seq":9,"line":"x"}]""")), listOf(mapOf("op" to "backup"), mapOf("op" to "backup"))),
            script("backup restarts on a gap and gives up after three", waters(2), signedIn,
                listOf(ok("[]"), no(409, "log_gap"), ok("[]"), no(409, "log_gap"), ok("[]"), no(409, "log_gap")), listOf(mapOf("op" to "backup"))),
            script("backup refusals", waters(2), signedIn,
                listOf(ok("[]"), no(409, "log_conflict"), ok("[]"), no(400, "log_full"), ok("[]"), no(503, "server_full"), ok("[]"), listOf(500, "boom"), listOf(500, "")),
                List(5) { mapOf("op" to "backup") }),
            script("backup stops at a line it cannot send", waters(2) + listOf(line(4, "2026-11-30T18:42:05-08:00", "water", ""","ml":1"""), "not json", line(5, "2026-11-30T18:42:05-08:00", "note", ""","t":"$big"""")), signedIn,
                listOf(ok("[]"), listOf(201, ""), ok("[]"), listOf(201, "")), listOf(mapOf("op" to "backup"), mapOf("op" to "log", "lines" to emptyList<String>()))),
            script("backup stops at a line that is too long", waters(2) + line(3, "2026-11-30T18:42:05-08:00", "note", ""","t":"$big""""), signedIn,
                listOf(ok("[]"), listOf(201, "")), listOf(mapOf("op" to "backup"))),
            script("a stale token is refreshed and the request sent again", waters(1), mapOf("session" to expiring), listOf(ok(refreshed), listOf(401, ""), ok(refreshed), ok("[]")), listOf(mapOf("op" to "head"))),
            script("a refused refresh means sign in again", waters(1), mapOf("session" to expiring), listOf(listOf(400, """{"error":"invalid_grant"}""")), listOf(mapOf("op" to "head"), mapOf("op" to "head"))),
            script("a failed refresh waits", waters(1), mapOf("session" to expiring), listOf(listOf(429, "slow down"), listOf(502, "")), listOf(mapOf("op" to "head"), mapOf("op" to "head"), mapOf("op" to "head"))),
            script("signed out sends nothing", waters(1), emptyMap(), emptyList(), listOf(mapOf("op" to "head"), mapOf("op" to "lifts", "now" to LIFTS_NOW), mapOf("op" to "circle"))),
            script("restore reads in pages", emptyList(), signedIn,
                listOf(ok(pageOf(1, 1000)), ok(pageOf(1001, 2)), ok("[]"), ok("""[{"seq":1,"line":"a"},{"seq":3,"line":"c"}]""")),
                listOf(mapOf("op" to "download"), mapOf("op" to "download"), mapOf("op" to "download"))),
            script("deletes", emptyList(), signedIn, listOf(ok(""), ok(""), listOf(500, "")), listOf(mapOf("op" to "deleteBackup"), mapOf("op" to "deleteAccount"), mapOf("op" to "head"))),
            script("lifts read the server's keys once, then send what changed", LIFTING, signedIn,
                listOf(ok("""[{"session_id":"gone","exercise":"squat"},{"session_id":"s1","exercise":"deadlift"},{"session_id":"s1","exercise":"bench"},{"exercise":"x"}]"""), ok(""), ok(""), listOf(201, ""), listOf(201, ""), listOf(201, ""), listOf(201, ""), listOf(201, "")),
                listOf(
                    mapOf("op" to "lifts", "now" to LIFTS_NOW), mapOf("op" to "lifts", "now" to LIFTS_NOW),
                    mapOf("op" to "log", "lines" to listOf(
                        line(100, "2026-11-30T10:00:00-08:00", "set_clear", ""","session_id":"s1","exercise":"bench","tier":"custom","set_index":0"""),
                        line(101, "2026-11-30T10:00:00-08:00", "set_clear", ""","session_id":"s1","exercise":"bench","tier":"custom","set_index":1"""),
                        set(102, "2026-11-30T10:01:00-08:00", "s3", "squat", 1, 5, 265),
                        line(103, "2026-11-30T10:02:00-08:00", "set_clear", ""","session_id":"s4","exercise":"bench","tier":"custom","set_index":0"""),
                    )),
                    mapOf("op" to "lifts", "now" to LIFTS_NOW),
                    mapOf("op" to "liftsCleared"),
                    mapOf("op" to "lifts", "now" to "2027-02-01T00:00:00Z"),
                )),
            script("lifts find a refused row one at a time", LIFTING, withSent,
                listOf(listOf(400, """{"message":"bad"}"""), listOf(201, ""), listOf(400, "")) + List(10) { listOf(201, "") },
                listOf(mapOf("op" to "lifts", "now" to LIFTS_NOW), mapOf("op" to "lifts", "now" to LIFTS_NOW))),
            script("lifts stop when full or the server is", LIFTING, withSent,
                listOf(no(400, "lifts_full"), no(503, "server_full"), listOf(400, ""), no(400, "lifts_full"), listOf(500, "")),
                List(4) { mapOf("op" to "lifts", "now" to LIFTS_NOW) }),
            script("lifts send five hundred a request", wide(501), withSent, listOf(listOf(201, ""), listOf(201, "")), listOf(mapOf("op" to "lifts", "now" to LIFTS_NOW))),
            script("lifts delete fifty sessions a request and read keys in pages", wide(1), signedIn,
                listOf(ok((0 until 1000).joinToString(",", "[", "]") { """{"session_id":"g$it","exercise":"e"}""" }), ok("""[{"session_id":"g 1&x","exercise":"e"}]""")) +
                    List(21) { ok("") } + listOf(listOf(201, "")),
                listOf(mapOf("op" to "lifts", "now" to LIFTS_NOW))),
            script("the circle of someone with no profile", emptyList(), signedIn, listOf(ok("[]")), listOf(mapOf("op" to "circle"))),
            script("the circle with friends and requests", emptyList(), signedIn,
                listOf(
                    ok("""[{"display_name":"Sam"}]"""), ok("""[{"code":"7K3M9QAZ"}]"""),
                    ok("""[{"requester":"$ME","addressee":"$FRIEND","status":"accepted"},{"requester":"c3","addressee":"$ME","status":"pending"},{"requester":"$ME","addressee":"d4","status":"pending"},{"requester":"e5","addressee":"$ME","status":"accepted"},{"requester":"gone","addressee":"$ME","status":"accepted"},{"requester":null}]"""),
                    ok("""[{"user_id":"$FRIEND","display_name":"zed"},{"user_id":"c3","display_name":"שלום"},{"user_id":"e5","display_name":"Alex-Jordan"}]"""),
                ),
                listOf(mapOf("op" to "circle"))),
            script("names are read twenty at a time", emptyList(), signedIn,
                listOf(ok("""[{"display_name":"Sam"}]"""), ok("[]"), ok((0 until 21).joinToString(",", "[", "]") { """{"requester":"f$it","addressee":"$ME","status":"accepted"}""" }),
                    ok((0 until 20).joinToString(",", "[", "]") { """{"user_id":"f$it","display_name":"F$it"}""" }), ok("""[{"user_id":"f20","display_name":"F20"}]""")),
                listOf(mapOf("op" to "circle"))),
            script("profile, requests, accept and remove", emptyList(), signedIn,
                listOf(listOf(201, ""), listOf(409, ""), listOf(204, ""), listOf(204, ""),
                    ok("\"requested\""), listOf(409, ""), ok("\"friends\""), ok("\"not_found\""), ok("\"own_code\""), ok("\"too_many_pending\""), ok("\"rate_limited\""), ok("\"what\""), ok("[]"),
                    listOf(204, ""), listOf(204, ""), listOf(204, "")),
                listOf(
                    mapOf("op" to "createProfile", "name" to "Sam \"S\" \\ Lifter"), mapOf("op" to "createProfile", "name" to "Sam"), mapOf("op" to "rename", "name" to "שלום"),
                    mapOf("op" to "request", "code" to "7K3M9QAZ"), mapOf("op" to "request", "code" to "7K3M9QAZ"), mapOf("op" to "request", "code" to "AAAA0000"), mapOf("op" to "request", "code" to "AAAA0000"),
                    mapOf("op" to "request", "code" to "AAAA0000"), mapOf("op" to "request", "code" to "AAAA0000"), mapOf("op" to "request", "code" to "AAAA0000"), mapOf("op" to "request", "code" to "AAAA0000"),
                    mapOf("op" to "accept", "id" to FRIEND), mapOf("op" to "remove", "id" to "a b&c=d"),
                )),
            script("a friend's history is paged and checked", emptyList(), signedIn,
                listOf(ok(historyPage(1000)), ok("""[
                    {"user_id":"$FRIEND","session_id":"s0","exercise":"squat","name":"Squat","started_at":"2026-11-02T18:00:00-08:00","e1rm_lb":300},
                    {"user_id":"$FRIEND","session_id":"t1","exercise":"bench","name":"Bench","started_at":"2026-11-03T02:00:00.123456+00:00","e1rm_lb":-20},
                    {"user_id":"$FRIEND","session_id":"t2","exercise":"bench","name":" ","started_at":"2026-11-03T02:00:00+00:00","e1rm_lb":1},
                    {"user_id":"$FRIEND","session_id":"t3","exercise":"bench","name":"B","started_at":"2026-11-03T02:00:00+00:00","e1rm_lb":20000},
                    {"user_id":"$FRIEND","session_id":"t4","exercise":"bench","name":"B","started_at":"2026-11-03T02:00:00+00:00","e1rm_lb":"5"},
                    {"user_id":"$FRIEND","session_id":"t5","exercise":"bench","name":"B","started_at":"yesterday","e1rm_lb":5},
                    {"user_id":"$FRIEND","session_id":"t6","exercise":"bench","name":"${"n".repeat(129)}","started_at":"2026-11-03T02:00:00Z","e1rm_lb":5},
                    {"user_id":"$FRIEND","session_id":"t7","exercise":"bench","name":"B","started_at":"2026-11-03T02:00Z","e1rm_lb":5},
                    {"user_id":"$FRIEND","session_id":"t8","exercise":"bench","name":"B","started_at":"2026-11-03T02:00:00+05:30:15","e1rm_lb":5.5},
                    {"user_id":"$FRIEND","session_id":"t9","exercise":"bench","name":"B","e1rm_lb":5},
                    7
                ]""".trimIndent())),
                listOf(mapOf("op" to "history", "id" to FRIEND))),
        )
    }

    private fun pageOf(from: Int, n: Int) = (from until from + n).joinToString(",", "[", "]") { """{"seq":$it,"line":"l$it"}""" }

    private fun historyPage(n: Int) = (0 until n).joinToString(",", "[", "]") {
        """{"user_id":"$FRIEND","session_id":"s${it % 600}","exercise":"squat","name":"Squat","started_at":"2026-${"%02d".format(1 + it % 12)}-0${1 + it % 9}T18:00:00-08:00","e1rm_lb":${200 + it}}"""
    }

    private val TS = DateTimeFormatter.ISO_OFFSET_DATE_TIME

    private fun strength(state: AppState): Map<String, Any?> {
        val peers = listOf(Peer(false, 82.1), Peer(true, 60.0, 34.0), Peer(false, 81.9, 19.5), Peer(true, 52.16, 61.49), Peer(false, 100.5 * Norms.KG_PER_LB, 24.5))
        val rated = state.ratedLifts()
        val lifts = rated.mapValues { it.value.lb }
        val today = LocalDate.parse("2026-11-30")
        val numbers = listOf(0.0, 0.125, 1.005, 2.675, 1.445, 0.995, 99.995, 181.05, 180.25, 1e-9, 12.3456, 0.5, 1234567.891, 2.0 / 3, 315f / 181.4, 0.05, 0.15, 0.25, 0.35)
        return mapOf(
            "ordinal" to (0..125).map(::ordinal),
            "describe" to peers.map { listOf(it.describe(), it.describe("\u00A0")) },
            "source" to normsSource(),
            "rated" to rated.map { (l, r) -> listOf(l.id, r.lb, r.tested, r.what) },
            "peers" to listOf(false to null, true to 1992, false to 2010).map { (f, y) ->
                state.peer(f, y, today)?.let { peer ->
                    mapOf(
                        "bodyKg" to peer.bodyKg, "age" to peer.age,
                        "ranks" to NormLift.lifts.filter { it in lifts }.map { standing(it, lifts.getValue(it), peer).rank },
                        "total" to overall(lifts, peer)?.let { listOf(it.lb, it.rank) },
                    )
                }
            },
            "fixed" to numbers.map { listOf(it, Fmt.tenths(it), Fmt.ratio(it)) },
        )
    }

    private fun texts(): List<JsonElement> {
        val codes = listOf("7K3M-9QAZ", "7k3m9qaz", "7k3m 9qaz", "7K3M-9QAO", "OIL0ilo1", "7K3M9QA", "7K3M9QAZZ", "7K3M9QAU", "", "--7K3M--9QAZ--", "7K3M_9QAZ", "７K3M9QAZ")
        val names = listOf("Sam", "  Sam  ", "", " ", "x".repeat(40), "x".repeat(41), "💪".repeat(40), "💪".repeat(41), "a\u0000b", " Sam ", "Sam\tLifter", "שלום", " Sam ", "\ud800", "a\u0085b")
        val state = state(LIFTING)
        val mine = Lifts.rows(state, OffsetDateTime.parse(LIFTS_NOW))
        val rowsOut = mine.map { mapOf("json" to it.json().toString(), "key" to it.key) }
        fun lift(session: String, ex: String, name: String, at: String, e1rm: Int) = FriendLift(FRIEND, session, ex, name, OffsetDateTime.parse(at), e1rm)
        val theirs = listOf(
            lift("f1", "squat", "Back squat", "2026-11-03T18:00:00-08:00", 300),
            lift("f2", "squat", "Back squat", "2025-01-03T18:00:00-08:00", 320),
            lift("f1", "bench", "Bench", "2026-11-03T18:00:00-08:00", 239),
            lift("f1", "deadlift", "DL", "2026-11-03T18:00:00-08:00", 315),
            lift("f3", "pull_up", "Pull-up", "2026-11-04T06:00:00Z", 40),
            lift("f3", "assisted_pull_up", "A", "2026-11-04T06:00:00Z", -30),
            lift("f3", "dead_hang", "Hang", "2026-11-04T06:00:00Z", 0),
            lift("f4", "cable_kick", "Kick", "2026-11-10T06:00:00Z", 40),
            lift("f5", "odd_name", "Odd", "2026-11-10T06:00:00Z", 26),
        )
        val ms = matchups(mine, theirs)
        val ties = matchups(mine, mine.map { FriendLift(FRIEND, it.session, it.exercise, it.name, it.startedAt, it.e1rm) })
        val zones = listOf(ZoneOffset.UTC, ZoneOffset.ofHours(-8), ZoneOffset.ofHoursMinutes(5, 30))
        val trends = ms.flatMap { m ->
            zones.map { z ->
                val (a, b) = trend(m.exercise, mine, theirs, z)
                mapOf("exercise" to m.exercise, "zone" to z.totalSeconds, "mine" to a.map { listOf(it.t.format(TS), it.v.toDouble()) }, "theirs" to b.map { listOf(it.t.format(TS), it.v.toDouble()) })
            }
        }
        val manyWeeks = (0 until 60).map { lift("m$it", "squat", "S", OffsetDateTime.parse("2025-01-06T12:00:00Z").plusWeeks(it.toLong()).format(TS), 200 + it) }
        val (wa, wb) = trend("squat", emptyList(), manyWeeks, ZoneOffset.UTC)
        val uis = BackupState.entries.flatMap { b ->
            listOf(
                AccountUi(signedIn = true, backup = b),
                AccountUi(signedIn = true, backup = b, lastBackup = "Mon, Nov 30, 6:42 PM", seq = 1L, liftsFull = true),
                AccountUi(signedIn = true, backup = b, seq = 12_345L, busy = AccountBusy.BackingUp),
            )
        }
        return listOf(
            j(mapOf("in" to mapOf("kind" to "friendCode"), "out" to codes.map { listOf(it, friendCode(it), friendCode(it)?.let(::showCode)) })),
            j(mapOf("in" to mapOf("kind" to "displayName"), "out" to names.map { listOf(it, displayName(it), Lifts.clean(it)) })),
            j(mapOf("in" to mapOf("kind" to "rows", "log" to LIFTING, "now" to LIFTS_NOW), "out" to rowsOut)),
            j(mapOf("in" to mapOf("kind" to "matchups", "theirs" to theirs.map(::friendLift)), "out" to mapOf(
                "matchups" to ms.map { listOf(it.exercise, it.name, it.mine, it.theirs, it.margin, it.share.toDouble()) },
                "score" to score(ms), "lead" to leadSentence(ms, "Zed"), "closest" to closest(ms),
                "ties" to mapOf("score" to score(ties), "lead" to leadSentence(ties, "שלום"), "closest" to closest(ties)),
                "behind" to leadSentence(ms.map { it.copy(mine = it.theirs - 1) }, "Zed"),
            ))),
            j(mapOf("in" to mapOf("kind" to "trend", "theirs" to theirs.map(::friendLift)), "out" to trends)),
            j(mapOf("in" to mapOf("kind" to "trendWeeks", "theirs" to manyWeeks.map(::friendLift)), "out" to mapOf("mine" to wa.size, "theirs" to wb.map { listOf(it.t.format(TS), it.v.toDouble()) }))),
            j(mapOf("in" to mapOf("kind" to "strength", "log" to LIFTING, "today" to "2026-11-30"), "out" to strength(state))),
            j(mapOf("in" to mapOf("kind" to "lines"), "out" to uis.map {
                mapOf("backup" to it.backup.name, "seq" to it.seq, "last" to it.lastBackup, "liftsFull" to it.liftsFull, "started" to backupLine(it, true), "fresh" to backupLine(it, false), "sharing" to sharingLine(it))
            })),
        )
    }
}

