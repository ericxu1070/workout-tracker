package dev.gzclp.tracker.account

import android.content.SharedPreferences
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import java.io.IOException

/**
 * A signed-in Supabase session: the [access] token every request carries until [expiresAt] (epoch seconds), and the [refresh]
 * token that gets the next one. [email] and [name] come from the Google account and are shown only on this phone.
 */
@Serializable
data class Session(val access: String, val refresh: String, val expiresAt: Long, val userId: String, val email: String? = null, val name: String? = null)

/**
 * Who is signed in, kept in its own private preferences file ([FILE]): never in the log, the sync folder or a backup
 * (`data_extraction_rules.xml` keeps it off a new phone too). Signed out until [signIn]; [token] refreshes the session as it expires.
 */
class Account(private val api: Supabase, private val prefs: SharedPreferences, private val now: () -> Long = { System.currentTimeMillis() / 1000 }) {
    @Volatile var session: Session? = prefs.getString(SESSION, null)?.let { runCatching { json.decodeFromString(Session.serializer(), it) }.getOrNull() }
        private set

    /** The server refused the refresh token, so nothing goes up until the user signs in again; who it was stays on screen. */
    @Volatile var expired: Boolean = prefs.getBoolean(EXPIRED, false)
        private set

    /** Counts sign-outs, so a sign-in or refresh that began before one keeps nothing when it ends. Guarded by [lock], never held over the network. */
    @Volatile private var generation = 0
    private val lock = Any()

    /** Exchanges a Google ID token, requested with the SHA-256 of [nonce], for a session (README, Google sign-in, step 6). */
    fun signIn(idToken: String, nonce: String): Session {
        val body = buildJsonObject {
            put("provider", "google")
            put("id_token", idToken)
            put("nonce", nonce)
        }
        val g = generation
        val r = try {
            api.auth("token?grant_type=id_token", body.toString())
        } catch (e: IOException) {
            throw Waits("No connection", offline = true)
        }
        if (!r.ok) throw AccountException(r.errorText() ?: "Sign-in failed (HTTP ${r.code})")
        return keep(parse(r.body, null), g)
    }

    /** Signs in as [s] as it is, for a session made some other way (the debug build's local test user). */
    fun adopt(s: Session) = keep(s, generation)

    /**
     * [request] sent with a token good for at least a minute, and sent once more with a new one if the server finds the token stale
     * (a phone clock that runs behind). Throws [SignedOut], [Expired] when the server refuses the refresh token, and [Waits] when
     * there is no connection.
     */
    fun call(request: (String) -> Reply): Reply = try {
        val r = request(token(force = false))
        if (r.code == 401) request(token(force = true)) else r
    } catch (e: IOException) {
        throw Waits("No connection", offline = true)
    }

    /** An access token, refreshed first when it has under a minute left or [force]d. One at a time: each refresh token works once. */
    @Synchronized
    private fun token(force: Boolean): String {
        val g = generation
        val s = session ?: throw SignedOut()
        if (expired) throw Expired()
        if (!force && s.expiresAt - 60 > now()) return s.access
        val r = api.auth("token?grant_type=refresh_token", buildJsonObject { put("refresh_token", s.refresh) }.toString())
        // Refused outright (revoked, used, signed out elsewhere, account deleted); a 429 or a server error only waits.
        if (r.code in REFUSED) {
            synchronized(lock) {
                if (g != generation) throw SignedOut()
                expired = true
                prefs.edit().putBoolean(EXPIRED, true).apply()
            }
            throw Expired()
        }
        r.orWait("Refresh")
        return keep(parse(r.body, s), g).access
    }

    /**
     * Forgets the session here at once and returns it, for [logout] to end on the server off the main thread: a server that cannot
     * be reached is no reason to stay signed in.
     */
    fun signOut(): Session? {
        val s = session
        clear()
        return s
    }

    /** Best effort: asks the server to end [s], which this phone has already forgotten. */
    fun logout(s: Session) {
        if (s.expiresAt > now()) runCatching { api.auth("logout?scope=local", "{}", s.access) }
    }

    /** Forgets the session without asking the server. A refresh still in flight then keeps nothing ([generation]). */
    fun clear() = synchronized(lock) {
        generation++
        session = null
        expired = false
        prefs.edit().remove(SESSION).remove(EXPIRED).apply()
    }

    private fun keep(s: Session, g: Int): Session = synchronized(lock) {
        if (g != generation) throw SignedOut()
        session = s
        expired = false
        prefs.edit().putString(SESSION, json.encodeToString(Session.serializer(), s)).putBoolean(EXPIRED, false).apply()
        s
    }

    /** A session from Auth's token answer; a refresh's answer may leave out who it is, which [old] then keeps. */
    private fun parse(body: String, old: Session?): Session {
        val o = json.parseToJsonElement(body).jsonObject
        fun str(obj: JsonObject?, k: String) = obj?.get(k)?.let { runCatching { it.jsonPrimitive.contentOrNull }.getOrNull() }
        val user = o["user"] as? JsonObject
        val meta = user?.get("user_metadata") as? JsonObject
        val expiresAt = o["expires_at"]?.jsonPrimitive?.longOrNull ?: (now() + (o["expires_in"]?.jsonPrimitive?.longOrNull ?: 3600))
        return Session(
            access = str(o, "access_token") ?: error("No access token in the answer"),
            refresh = str(o, "refresh_token") ?: error("No refresh token in the answer"),
            expiresAt = expiresAt,
            userId = str(user, "id") ?: old?.userId ?: error("No user in the answer"),
            email = str(user, "email") ?: old?.email,
            name = str(meta, "full_name") ?: str(meta, "name") ?: old?.name,
        )
    }

    /** Auth's own words for a refused sign-in, when it gives any. */
    private fun Reply.errorText(): String? = runCatching {
        val o = json.parseToJsonElement(body).jsonObject
        (o["msg"] ?: o["error_description"] ?: o["message"])?.jsonPrimitive?.contentOrNull
    }.getOrNull()

    companion object {
        /** The preferences file; `data_extraction_rules.xml` names it. */
        const val FILE = "account"
        private const val SESSION = "session"
        private const val EXPIRED = "expired"
        private val REFUSED = setOf(400, 401, 403, 404)

        /** Who is signed in according to [prefs] (the [FILE] preferences), for the push service, which runs without the app. */
        fun userId(prefs: SharedPreferences): String? =
            prefs.getString(SESSION, null)?.let { runCatching { json.decodeFromString(Session.serializer(), it).userId }.getOrNull() }
        private val json = Json { ignoreUnknownKeys = true }
    }
}
