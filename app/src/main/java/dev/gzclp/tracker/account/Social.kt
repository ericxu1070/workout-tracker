package dev.gzclp.tracker.account

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.net.URLEncoder
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/** Someone on the server: their user id and the name they chose, which is their text, not proof of who they are. */
data class Person(val id: String, val name: String)

/**
 * One of a friend's `lifts` rows as their phone sent it: one exercise of one session. Shown as text and paired with this phone's own
 * exercise of the same [exercise] id on the chart; never written into this phone's log.
 */
data class FriendLift(
    val user: String, val session: String, val exercise: String, val name: String, val startedAt: OffsetDateTime, val durationSec: Long,
    val topWeight: Int, val topReps: Int, val sets: Int, val e1rm: Int,
)

/** The signed-in person's side of Social. [name] is null until they choose one, and they have no [code] or friends until then. */
data class Circle(
    val name: String? = null,
    val code: String? = null,
    val friends: List<Person> = emptyList(),
    /** Requests to this person, each with the name its sender chose. */
    val incoming: List<Person> = emptyList(),
    /** Requests from this person, by addressee id: the server shows no name until they accept. */
    val outgoing: List<String> = emptyList(),
)

/** `request_friend`'s answer. */
enum class RequestAnswer { Requested, Friends, NotFound, OwnCode, TooManyPending, RateLimited }

/** Profiles, friend codes, friendships and friends' lifts, as `supabase/README.md` "Who can do what" describes them. */
class Social(private val api: Supabase, private val account: Account) {
    private val me get() = account.session?.userId ?: throw SignedOut()

    fun circle(): Circle {
        val name = rows(get("profiles?select=display_name&user_id=eq.${enc(me)}")).firstNotNullOfOrNull { it.str("display_name") } ?: return Circle()
        val code = rows(get("friend_codes?select=code")).firstNotNullOfOrNull { it.str("code") }
        val pairs = rows(get("friendships?select=requester,addressee,status&order=requester,addressee&limit=1000")).mapNotNull {
            Triple(it.str("requester") ?: return@mapNotNull null, it.str("addressee") ?: return@mapNotNull null, it.str("status") ?: return@mapNotNull null)
        }
        val friendIds = pairs.filter { it.third == "accepted" }.map { if (it.first == me) it.second else it.first }
        val incomingIds = pairs.filter { it.third == "pending" && it.second == me }.map { it.first }
        val names = names(friendIds + incomingIds)
        // Someone whose name cannot be read (their account was deleted a moment ago) is left out until the next look.
        return Circle(
            name, code,
            friendIds.mapNotNull { id -> names[id]?.let { Person(id, it) } }.sortedBy { it.name.lowercase() },
            incomingIds.mapNotNull { id -> names[id]?.let { Person(id, it) } },
            pairs.filter { it.third == "pending" && it.first == me }.map { it.second },
        )
    }

    /** Makes this person's profile, and with it their friend code; renames it when another phone made it first. */
    fun createProfile(name: String) {
        val body = buildJsonObject { put("display_name", name) }.toString()
        val r = account.call { api.rest("POST", "profiles", it, body, "return=minimal") }
        if (r.code == 409) rename(name) else r.orWait("Profile")
    }

    fun rename(name: String) {
        val body = buildJsonObject { put("display_name", name) }.toString()
        account.call { api.rest("PATCH", "profiles?user_id=eq.${enc(me)}", it, body, "return=minimal") }.orWait("Profile")
    }

    /** Sends a request to the owner of [code]. Two people asking each other at once can clash (409); asked again, it answers Friends. */
    fun request(code: String): RequestAnswer {
        val body = buildJsonObject { put("friend_code", code) }.toString()
        var r = account.call { api.rest("POST", "rpc/request_friend", it, body) }
        if (r.code == 409) r = account.call { api.rest("POST", "rpc/request_friend", it, body) }
        val word = runCatching { Json.parseToJsonElement(r.orWait("Request").body).jsonPrimitive.contentOrNull }.getOrNull()
        return when (word) {
            "requested" -> RequestAnswer.Requested
            "friends" -> RequestAnswer.Friends
            "not_found" -> RequestAnswer.NotFound
            "own_code" -> RequestAnswer.OwnCode
            "too_many_pending" -> RequestAnswer.TooManyPending
            "rate_limited" -> RequestAnswer.RateLimited
            else -> throw Waits("Request: $word")
        }
    }

    /** Accepts [them]'s request; from then on each reads the other's lifts. */
    fun accept(them: String) {
        account.call { api.rest("PATCH", "friendships?requester=eq.${enc(them)}&addressee=eq.${enc(me)}", it, """{"status":"accepted"}""", "return=minimal") }
            .orWait("Accept")
    }

    /** Declines, cancels or removes, whichever way the pair's one row runs: sharing stops at once. */
    fun remove(them: String) {
        for ((a, b) in listOf(them to me, me to them)) {
            account.call { api.rest("DELETE", "friendships?requester=eq.${enc(a)}&addressee=eq.${enc(b)}", it) }.orWait("Remove")
        }
    }

    /** [friends]' rows from [since] on, newest first, a few friends a request; a row that does not parse is left out. */
    fun feed(friends: List<String>, since: OffsetDateTime): List<FriendLift> {
        val from = since.withOffsetSameInstant(ZoneOffset.UTC).format(DateTimeFormatter.ISO_OFFSET_DATE_TIME)
        return friends.chunked(FRIENDS_A_REQUEST).flatMap { ids ->
            val out = mutableListOf<FriendLift>()
            var offset = 0
            // shortcut: stops at FEED_MAX rows a few friends; load further pages as the list scrolls if friends ever train that much.
            while (offset < FEED_MAX) {
                val page = rows(
                    get(
                        "lifts?user_id=in.(${enc(ids.joinToString(","))})&started_at=gte.${enc(from)}&select=$LIFT" +
                            "&order=started_at.desc,user_id,session_id,exercise&limit=$FEED_PAGE&offset=$offset",
                    ),
                )
                out += page.mapNotNull(::lift)
                if (page.size < FEED_PAGE) break
                offset += FEED_PAGE
            }
            out
        }.distinctBy { Triple(it.user, it.session, it.exercise) }.sortedByDescending { it.startedAt }
    }

    /** All of [friend]'s rows, oldest first, for the chart. */
    fun history(friend: String): List<FriendLift> {
        val out = mutableListOf<FriendLift>()
        var offset = 0
        while (true) {
            val page = rows(get("lifts?user_id=eq.${enc(friend)}&select=$LIFT&order=started_at,session_id,exercise&limit=$PAGE&offset=$offset"))
            out += page.mapNotNull(::lift)
            if (page.size < PAGE) return out.distinctBy { it.session to it.exercise }
            offset += PAGE
        }
    }

    private fun get(path: String) = account.call { api.rest("GET", path, it) }.orWait("Social")

    /** Display names by user id, read a few at a time. */
    private fun names(ids: List<String>): Map<String, String> = ids.distinct().chunked(FRIENDS_A_REQUEST).flatMap { chunk ->
        rows(get("profiles?select=user_id,display_name&user_id=in.(${enc(chunk.joinToString(","))})")).mapNotNull { o ->
            (o.str("user_id") ?: return@mapNotNull null) to (o.str("display_name") ?: return@mapNotNull null)
        }
    }.toMap()

    companion object {
        private const val LIFT = "user_id,session_id,exercise,name,started_at,duration_sec,top_weight_lb,top_reps,set_count,e1rm_lb"
        private const val FRIENDS_A_REQUEST = 20
        private const val FEED_PAGE = 200
        private const val FEED_MAX = 1000
        private const val PAGE = 1000

        private fun enc(s: String) = URLEncoder.encode(s, "UTF-8").replace("+", "%20")

        /** The rows of a Data API answer; an answer that is not a list of objects reads as none. */
        private fun rows(r: Reply): List<JsonObject> = runCatching { (Json.parseToJsonElement(r.body) as JsonArray).filterIsInstance<JsonObject>() }.getOrDefault(emptyList())

        private fun JsonObject.str(k: String) = runCatching { get(k)?.jsonPrimitive?.takeIf { it.isString }?.contentOrNull }.getOrNull()
        private fun JsonObject.int(k: String) = runCatching { get(k)?.jsonPrimitive?.takeIf { !it.isString }?.intOrNull }.getOrNull()

        /** One row, or null when any value is missing, of the wrong kind or out of what a lift can be. */
        internal fun lift(o: JsonObject): FriendLift? = runCatching {
            FriendLift(
                o.str("user_id")!!, o.str("session_id")!!, o.str("exercise")!!, o.str("name")!!, OffsetDateTime.parse(o.str("started_at")!!),
                o.int("duration_sec")!!.toLong(), o.int("top_weight_lb")!!, o.int("top_reps")!!, o.int("set_count")!!, o.int("e1rm_lb")!!,
            ).takeIf {
                it.durationSec in 0..604_800 && it.topWeight in -10_000..10_000 && it.e1rm in -10_000..10_000 && it.topReps in 1..10_000 &&
                    it.sets in 1..10_000 && it.name.isNotBlank() && it.name.length <= 128
            }
        }.getOrNull()
    }
}
