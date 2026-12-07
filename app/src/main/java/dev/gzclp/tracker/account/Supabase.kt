package dev.gzclp.tracker.account

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/** One HTTP answer. A request that never got one (no network, a timeout) throws [IOException] instead. */
data class Reply(val code: Int, val body: String) {
    val ok get() = code in 200..299

    /** The one word the database answers a refused request with (`log_gap`, `server_full`, ...), from PostgREST's `message`. */
    val word: String? get() = runCatching { (Json.parseToJsonElement(body) as JsonObject)["message"]?.jsonPrimitive?.contentOrNull }.getOrNull()
}

/** Sends one request: [Http] on the phone, a fake or the JDK's client in tests. */
fun interface Transport {
    fun send(method: String, url: String, headers: Map<String, String>, body: String?): Reply
}

/**
 * Plain [HttpURLConnection], which the platform already has. Android's implementation (OkHttp inside) takes PATCH, which
 * accepting a friend needs; the JDK's does not, so JVM tests bring their own [Transport].
 */
object Http : Transport {
    override fun send(method: String, url: String, headers: Map<String, String>, body: String?): Reply {
        val c = URL(url).openConnection() as HttpURLConnection
        try {
            c.requestMethod = method
            c.connectTimeout = 10_000
            c.readTimeout = 30_000
            c.useCaches = false
            headers.forEach(c::setRequestProperty)
            if (body != null) {
                c.doOutput = true
                c.outputStream.use { it.write(body.toByteArray()) }
            }
            val code = c.responseCode
            val text = (if (code >= 400) c.errorStream else c.inputStream)?.use { it.readBytes().decodeToString() }.orEmpty()
            return Reply(code, text)
        } finally {
            c.disconnect()
        }
    }
}

/** The project's Data API and Auth, as `supabase/README.md` describes them, with the publishable [key] on every request. */
class Supabase(val url: String, private val key: String, private val transport: Transport) {
    /** A Data API request (`/rest/v1/[path]`) as the user whose access [token] it carries. */
    fun rest(method: String, path: String, token: String, body: String? = null, prefer: String? = null): Reply =
        transport.send(method, "$url/rest/v1/$path", headers(token, prefer), body)

    /** An Auth request (`/auth/v1/[path]`), as no one unless [token] is given. */
    fun auth(path: String, body: String, token: String? = null): Reply = transport.send("POST", "$url/auth/v1/$path", headers(token, null), body)

    private fun headers(token: String?, prefer: String?) = buildMap {
        put("apikey", key)
        put("Content-Type", "application/json")
        put("Accept", "application/json")
        token?.let { put("Authorization", "Bearer $it") }
        prefer?.let { put("Prefer", it) }
    }

    companion object {
        /** The most rows the Data API returns to one request (`api.max_rows`), so a read that can hold more asks in pages of this many. */
        const val PAGE = 1000
    }
}

/** Why a request did not do its job: the caller waits ([Waits]), or the account needs signing in again ([Expired]). */
open class AccountException(message: String) : Exception(message)

/** No network ([offline]), a timeout, a paused or unreachable project, or any answer this app does not know: nothing is wrong on the phone. */
class Waits(message: String, val offline: Boolean = false) : AccountException(message)

/** The server refused the refresh token: signed out elsewhere, or the account was deleted. */
class Expired : AccountException("Sign in again")

/** Nobody is signed in on this phone. */
class SignedOut : AccountException("Signed out")

/** [reply], or [Waits] unless it is a success. */
internal fun Reply.orWait(what: String): Reply = if (ok) this else throw Waits("$what: HTTP $code ${word ?: ""}".trim())
