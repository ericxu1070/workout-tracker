package dev.gzclp.tracker.account

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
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
 * Supabase Auth and the Data API for `log_lines`, held in memory, refusing what `supabase/migrations` refuses with the same words:
 * `log_conflict`, `log_gap`, `log_full` and `server_full`. Access tokens expire after [ttl] seconds of [now]; each refresh token
 * works once. [offline] throws as a phone with no network does; [paused] answers as a paused project does.
 */
class FakeSupabase(var now: () -> Long = { System.currentTimeMillis() / 1000 }) : Transport {
    var offline = false
    var paused = false
    var serverFull = false
    var maxLines = 100_000
    var ttl = 3600L
    /** Runs before each POST to `log_lines` is handled: another phone writing between this phone's steps. */
    var beforePost: () -> Unit = {}
    /** Runs while a refresh is in flight. */
    var duringRefresh: () -> Unit = {}
    /** Each request as "METHOD path", the path from `auth/v1/` or `rest/v1/` on. */
    val requests = mutableListOf<String>()
    val logs = mutableMapOf<String, TreeMap<Long, String>>()
    val users = mutableMapOf<String, String>()
    private val access = mutableMapOf<String, Pair<String, Long>>()
    private val refresh = mutableMapOf<String, String>()
    private var minted = 0

    fun log(user: String) = logs.getOrPut(user) { TreeMap() }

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
        if (offline) throw IOException("No route to host")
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
        val q = query.split('&').filter { it.isNotEmpty() }.associate { it.substringBefore('=') to it.substringAfter('=') }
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
                Reply(204, "")
            }
            "POST rpc/delete_account" -> {
                logs.remove(user)
                users.remove(user)
                access.entries.removeIf { it.value.first == user }
                refresh.entries.removeIf { it.value == user }
                Reply(204, "")
            }
            else -> Reply(404, """{"code":"PGRST205","message":"Could not find the table"}""")
        }
    }

    private fun refused(word: String) = Reply(400, """{"code":"P0001","details":null,"hint":null,"message":"$word"}""")
}
