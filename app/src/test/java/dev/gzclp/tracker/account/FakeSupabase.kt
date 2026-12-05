package dev.gzclp.tracker.account

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import kotlinx.serialization.json.addJsonObject
import java.io.IOException
import java.util.TreeMap

/**
 * Supabase Auth and the Data API for `log_lines`, `profiles`, `friend_codes`, `friendships`, `request_friend` and `lifts`, held in
 * memory, reading and refusing what `supabase/migrations` lets each user read and refuses, with the same words: `log_conflict`,
 * `log_gap`, `log_full`, `server_full` and `lifts_full`. Access tokens expire after [ttl] seconds of [now]; each refresh token works
 * once. [offline] throws as a phone with no network does; [paused] answers as a paused project does.
 */
class FakeSupabase(var now: () -> Long = { System.currentTimeMillis() / 1000 }) : Transport {
    var offline = false
    /** Thrown by every request while set: a failure the app has no words for, such as a bug in reading an answer. */
    var fails: RuntimeException? = null
    var paused = false
    var serverFull = false
    var maxLines = 100_000
    var maxLifts = 10_000
    /** A lifts row the server refuses although it looks right to the phone (a clock a day ahead of the server's, say). */
    var refuseLift: (JsonObject) -> Boolean = { false }
    var ttl = 3600L
    /** Runs before each POST to `log_lines` is handled: another phone writing between this phone's steps. */
    var beforePost: () -> Unit = {}
    /** What `my_challenges` answers each user with, and each challenge's board by id, as JSON arrays the server would send. */
    val challengeLists = mutableMapOf<String, String>()
    val boards = mutableMapOf<String, String>()
    /** The word every challenge start, join and leave is refused with, while set. */
    var refuseChallenge: String? = null
    /** Runs while a refresh is in flight. */
    var duringRefresh: () -> Unit = {}
    /** Each request as "METHOD path", the path from `auth/v1/` or `rest/v1/` on; tests read it while the app's thread adds to it. */
    val requests: MutableList<String> = java.util.concurrent.CopyOnWriteArrayList()

    /** Runs on the caller's thread as each request arrives, before it is answered: a test can hold one there. */
    @Volatile var arrived: (String) -> Unit = {}
    val logs = mutableMapOf<String, TreeMap<Long, String>>()
    val users = mutableMapOf<String, String>()
    val profiles = mutableMapOf<String, String>()
    val codes = mutableMapOf<String, String>()
    /** (requester, addressee) to status. */
    val friendships = mutableMapOf<Pair<String, String>, String>()
    /** Each user's rows by (session_id, exercise). */
    val lifts = mutableMapOf<String, TreeMap<Pair<String, String>, JsonObject>>()
    private val access = mutableMapOf<String, Pair<String, Long>>()
    private val refresh = mutableMapOf<String, String>()
    private var minted = 0

    fun log(user: String) = logs.getOrPut(user) { TreeMap() }
    fun lifts(user: String) = lifts.getOrPut(user) { TreeMap(compareBy<Pair<String, String>> { it.first }.thenBy { it.second }) }

    /** A profile for [user] as `POST profiles` makes it, with its friend [code]. */
    fun profile(user: String, name: String, code: String = "C" + (codes.size + 1).toString().padStart(7, '0')) {
        profiles[user] = name
        codes[user] = code
    }

    private fun friends(a: String, b: String) = friendships[a to b] == "accepted" || friendships[b to a] == "accepted"

    /** A session for [user] as Auth would answer a sign-in. */
    fun session(user: String = "u1", email: String = "lifter@example.com", name: String? = "Sam Lifter"): Session {
        users[user] = email
        val a = "access-${++minted}"
        val r = "refresh-$minted"
        access[a] = user to now() + ttl
        refresh[r] = user
        return Session(a, r, now() + ttl, user, email, name)
    }

    /** What Google signs: the hashed nonce rides inside the ID token, as Supabase reads it. */
    fun idToken(email: String, hashedNonce: String) = "google|$email|$hashedNonce"

    @Synchronized
    override fun send(method: String, url: String, headers: Map<String, String>, body: String?): Reply {
        val path = url.substringAfter("/auth/v1/", "").let { if (it.isNotEmpty()) "auth/v1/$it" else "rest/v1/" + url.substringAfter("/rest/v1/") }
        requests += "$method $path"
        arrived("$method $path")
        if (offline) throw IOException("No route to host")
        fails?.let { throw it }
        if (paused) return Reply(540, """{"message":"Project paused"}""")
        check(headers["apikey"]?.startsWith("sb_publishable_") == true) { "No publishable key" }
        return when {
            path.startsWith("auth/v1/token?grant_type=id_token") -> signIn(body!!)
            path.startsWith("auth/v1/token?grant_type=refresh_token") -> refresh(body!!)
            path.startsWith("auth/v1/logout") -> {
                user(headers)?.let { u -> access.entries.removeIf { it.value.first == u }; refresh.entries.removeIf { it.value == u } }
                Reply(204, "")
            }
            else -> {
                val token = headers["Authorization"]?.removePrefix("Bearer ")
                val (user, exp) = access[token] ?: return Reply(401, """{"code":"PGRST301","message":"JWSError JWSInvalidSignature"}""")
                if (exp <= now()) return Reply(401, """{"code":"PGRST303","message":"JWT expired"}""")
                rest(method, path.removePrefix("rest/v1/"), user, body)
            }
        }
    }

    private fun user(headers: Map<String, String>) = access[headers["Authorization"]?.removePrefix("Bearer ")]?.first

    private fun signIn(body: String): Reply {
        val o = Json.parseToJsonElement(body).jsonObject
        val (_, email, hashed) = o.getValue("id_token").jsonPrimitive.content.split('|')
        if (GoogleSignIn.sha256(o.getValue("nonce").jsonPrimitive.content) != hashed) {
            return Reply(400, """{"code":400,"error_code":"bad_jwt","msg":"Nonces mismatch"}""")
        }
        val id = users.entries.firstOrNull { it.value == email }?.key ?: "u${users.size + 1}"
        return answer(session(id, email))
    }

    private fun refresh(body: String): Reply {
        val r = Json.parseToJsonElement(body).jsonObject.getValue("refresh_token").jsonPrimitive.content
        duringRefresh()
        val user = refresh.remove(r) ?: return Reply(400, """{"code":400,"error_code":"refresh_token_not_found","msg":"Invalid Refresh Token: Refresh Token Not Found"}""")
        val s = session(user, users.getValue(user))
        // A refresh answer carries the user too; the client must not need it.
        return answer(s, withUser = false)
    }

    private fun answer(s: Session, withUser: Boolean = true) = Reply(
        200,
        buildJsonObject {
            put("access_token", s.access)
            put("token_type", "bearer")
            put("expires_in", ttl)
            put("expires_at", s.expiresAt)
            put("refresh_token", s.refresh)
            if (withUser) putJsonObject("user") {
                put("id", s.userId)
                put("email", s.email)
                putJsonObject("user_metadata") { put("full_name", s.name) }
            }
        }.toString(),
    )

    private fun rest(method: String, path: String, user: String, body: String?): Reply {
        val (table, query) = path.split('?', limit = 2).let { it[0] to it.getOrElse(1) { "" } }
        val q = query.split('&').filter { it.isNotEmpty() }.associate { it.substringBefore('=') to java.net.URLDecoder.decode(it.substringAfter('='), "UTF-8") }
        fun eq(k: String) = q[k]?.removePrefix("eq.")
        fun inList(k: String) = q[k]?.takeIf { it.startsWith("in.(") }?.removePrefix("in.(")?.removeSuffix(")")?.split(',')?.map { it.trim('"') }
        return when ("$method $table") {
            "GET log_lines" -> {
                val lines = log(user)
                val after = q["seq"]?.removePrefix("gt.")?.toLong() ?: 0
                val limit = q.getValue("limit").toInt()
                val rows = if (q["order"] == "seq.desc") lines.descendingMap().entries.take(limit) else lines.tailMap(after, false).entries.take(minOf(limit, 1000))
                Reply(200, buildJsonArray { rows.forEach { (s, l) -> addJsonObject { put("seq", s); put("line", l) } } }.toString())
            }
            "POST log_lines" -> {
                beforePost()
                if (serverFull) return refused("server_full")
                val lines = log(user)
                val next = TreeMap(lines)
                for (row in Json.parseToJsonElement(body!!) as JsonArray) {
                    val o = row.jsonObject
                    check("user_id" !in o) { "user_id is the server's to set" }
                    val seq = o.getValue("seq").jsonPrimitive.long
                    val line = o.getValue("line").jsonPrimitive.content
                    val stored = next[seq]
                    if (stored != null && stored != line) return refused("log_conflict")
                    next[seq] = line
                }
                if (next.isNotEmpty() && next.lastKey() != next.size.toLong()) return refused("log_gap")
                if (next.size > maxLines) return refused("log_full")
                lines.putAll(next)
                Reply(201, "")
            }
            "POST rpc/delete_backup" -> {
                log(user).clear()
                lifts(user).clear()
                Reply(204, "")
            }
            "GET profiles" -> {
                val ids = inList("user_id") ?: listOfNotNull(eq("user_id"))
                val seen = ids.filter { it in profiles && (it == user || friends(it, user) || friendships[it to user] == "pending") }
                Reply(200, buildJsonArray { seen.forEach { id -> addJsonObject { put("user_id", id); put("display_name", profiles[id]) } } }.toString())
            }
            "POST profiles" -> {
                if (user in profiles) return Reply(409, """{"code":"23505","message":"duplicate key value violates unique constraint \"profiles_pkey\""}""")
                val name = Json.parseToJsonElement(body!!).jsonObject.getValue("display_name").jsonPrimitive.content
                if (!nameOk(name)) return Reply(400, """{"code":"23514","message":"new row for relation \"profiles\" violates check constraint \"display_name_shape\""}""")
                profile(user, name, newCode())
                Reply(201, "")
            }
            "PATCH profiles" -> {
                val name = Json.parseToJsonElement(body!!).jsonObject.getValue("display_name").jsonPrimitive.content
                if (!nameOk(name)) return Reply(400, """{"code":"23514","message":"new row for relation \"profiles\" violates check constraint \"display_name_shape\""}""")
                if (eq("user_id") == user && user in profiles) profiles[user] = name
                Reply(204, "")
            }
            "GET friend_codes" -> Reply(200, buildJsonArray { codes[user]?.let { c -> addJsonObject { put("code", c) } } }.toString())
            "GET friendships" -> Reply(
                200,
                buildJsonArray {
                    friendships.filterKeys { user in it.toList() }.toSortedMap(compareBy<Pair<String, String>> { it.first }.thenBy { it.second })
                        .forEach { (k, v) -> addJsonObject { put("requester", k.first); put("addressee", k.second); put("status", v) } }
                }.toString(),
            )
            "PATCH friendships" -> {
                val key = eq("requester")!! to eq("addressee")!!
                if (key.second == user && friendships[key] == "pending") friendships[key] = "accepted"
                Reply(204, "")
            }
            "DELETE friendships" -> {
                val key = eq("requester")!! to eq("addressee")!!
                if (user in key.toList()) friendships.remove(key)
                Reply(204, "")
            }
            "POST rpc/request_friend" -> {
                if (user !in profiles) return Reply(400, """{"code":"P0001","message":"no profile"}""")
                val code = Json.parseToJsonElement(body!!).jsonObject.getValue("friend_code").jsonPrimitive.content
                    .replace(Regex("[^0-9A-Za-z]"), "").uppercase().replace('O', '0').replace('I', '1').replace('L', '1')
                val them = codes.entries.firstOrNull { it.value == code }?.key
                val word = when {
                    them == null -> "not_found"
                    them == user -> "own_code"
                    friends(user, them) -> "friends"
                    friendships[user to them] == "pending" -> "requested"
                    friendships[them to user] == "pending" -> { friendships[them to user] = "accepted"; "friends" }
                    friendships.count { it.key.first == user && it.value == "pending" } >= 20 -> "too_many_pending"
                    else -> { friendships[user to them] = "pending"; "requested" }
                }
                Reply(200, "\"$word\"")
            }
            "GET lifts" -> {
                val ids = inList("user_id") ?: listOfNotNull(eq("user_id"))
                val since = q["started_at"]?.removePrefix("gte.")?.let(java.time.OffsetDateTime::parse)
                var rows = ids.filter { it == user || friends(it, user) }.flatMap { id -> lifts(id).values.map { r -> buildJsonObject { put("user_id", id); r.forEach { (k, v) -> put(k, v) } } } }
                    .filter { since == null || !time(it).isBefore(since) }
                rows = if (q["order"]?.startsWith("started_at.desc") == true) rows.sortedWith(compareByDescending<JsonObject> { time(it) }.thenBy { it.s("user_id") }.thenBy { it.s("session_id") }.thenBy { it.s("exercise") })
                else rows.sortedWith(compareBy<JsonObject> { time(it) }.thenBy { it.s("session_id") }.thenBy { it.s("exercise") })
                val offset = q["offset"]?.toInt() ?: 0
                val limit = minOf(q["limit"]?.toInt() ?: 1000, 1000)
                val select = q["select"]?.split(',')
                Reply(200, buildJsonArray { rows.drop(offset).take(limit).forEach { r -> add(if (select == null) r else JsonObject(r.filterKeys { it in select })) } }.toString())
            }
            "POST lifts" -> {
                if (serverFull) return refused("server_full")
                val mine = lifts(user)
                val next = TreeMap(mine)
                for (row in Json.parseToJsonElement(body!!) as JsonArray) {
                    val o = row.jsonObject
                    check("user_id" !in o) { "user_id is the server's to set" }
                    if (!liftOk(o) || refuseLift(o)) return Reply(400, """{"code":"23514","message":"new row for relation \"lifts\" violates check constraint"}""")
                    next[o.s("session_id") to o.s("exercise")] = o
                }
                if (next.size > maxLifts) return refused("lifts_full")
                mine.putAll(next)
                Reply(201, "")
            }
            "DELETE lifts" -> {
                val sessions = inList("session_id") ?: listOfNotNull(eq("session_id"))
                val exercise = eq("exercise")
                lifts(user).keys.removeIf { it.first in sessions && (exercise == null || it.second == exercise) }
                Reply(204, "")
            }
            "POST rpc/my_challenges" -> Reply(200, challengeLists[user] ?: "[]")
            "POST rpc/challenge_board" -> Reply(200, boards[Json.parseToJsonElement(body!!).jsonObject.s("challenge")] ?: "[]")
            "POST rpc/start_challenge" -> refuseChallenge?.let(::refused) ?: Reply(200, "\"${java.util.UUID.randomUUID()}\"")
            "POST rpc/join_challenge", "POST rpc/leave_challenge" -> refuseChallenge?.let(::refused) ?: Reply(204, "")
            "POST rpc/delete_account" -> {
                logs.remove(user)
                lifts.remove(user)
                profiles.remove(user)
                codes.remove(user)
                friendships.keys.removeIf { user in it.toList() }
                users.remove(user)
                access.entries.removeIf { it.value.first == user }
                refresh.entries.removeIf { it.value == user }
                Reply(204, "")
            }
            else -> Reply(404, """{"code":"PGRST205","message":"Could not find the table"}""")
        }
    }

    private fun newCode(): String = generateSequence { (1..8).map { "0123456789ABCDEFGHJKMNPQRSTVWXYZ".random() }.joinToString("") }.first { it !in codes.values }

    private fun nameOk(n: String) = n.length in 1..40 && n == n.trim() && n.none { Character.getType(it) == Character.CONTROL.toInt() }

    private fun JsonObject.s(k: String) = getValue(k).jsonPrimitive.content
    private fun JsonObject.i(k: String) = getValue(k).jsonPrimitive.content.toInt()
    private fun time(o: JsonObject) = java.time.OffsetDateTime.parse(o.s("started_at"))

    /** The checks `lifts` holds each row to. */
    private fun liftOk(o: JsonObject): Boolean = runCatching {
        fun text(k: String) = o.s(k).let { it.codePointCount(0, it.length) in 1..64 && it.none { c -> Character.getType(c) == Character.CONTROL.toInt() } }
        val at = time(o)
        text("session_id") && text("exercise") && text("name") &&
            !at.isBefore(java.time.OffsetDateTime.parse("2000-01-01T00:00:00Z")) && !at.isAfter(java.time.OffsetDateTime.now().plusDays(1)) &&
            o.i("duration_sec") in 0..604_800 && o.i("top_weight_lb") in -10_000..10_000 && o.i("top_reps") in 1..10_000 &&
            o.i("set_count") in 1..10_000 && o.i("e1rm_lb") in -10_000..10_000
    }.getOrDefault(false)

    private fun refused(word: String) = Reply(400, """{"code":"P0001","details":null,"hint":null,"message":"$word"}""")
}
