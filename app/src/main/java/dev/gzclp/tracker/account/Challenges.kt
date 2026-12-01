package dev.gzclp.tracker.account

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset

/** What a challenge counts: days with a lift, or how far one lift's estimated one-rep max rose. */
enum class ChallengeKind(val wire: String) { Days("days"), Strength("strength") }

/** Where a challenge stands for the user, as `my_challenges` works it out from its dates each time it is read. */
enum class ChallengeState(val wire: String) { Invited("invited"), Upcoming("upcoming"), Running("running"), Ended("ended"), CalledOff("called_off") }

/**
 * One challenge the user is in or invited to, as `supabase/README.md` "Challenges" lists it. [starter] and [name] were typed on
 * other phones. Its days are counted in [zone], the starter's, for every member.
 */
data class Challenge(
    val id: String,
    val starter: String,
    val mine: Boolean,
    val kind: ChallengeKind,
    /** Strength gain's lift id and the starter's name for it; null for days lifted. */
    val exercise: String?,
    val name: String?,
    val startsOn: LocalDate,
    val weeks: Int,
    val zone: ZoneId,
    val startsAt: Instant,
    /** Midnight ending the start date: invites lapse, the starter can no longer cancel, and too few in calls it off. */
    val joinsClose: Instant,
    val endsAt: Instant,
    /** How many have joined, the starter included. */
    val members: Int,
    val state: ChallengeState,
) {
    /** The last day it counts, in [zone]. */
    val lastDay: LocalDate get() = startsOn.plusDays(7L * weeks - 1)
}

/** One member on a board, best first. [score] and [place] are null when they have no baseline for the lift. */
data class Standing(val name: String, val score: Double?, val place: Int?, val me: Boolean)

/** Why the server turned a challenge request down, by its word in `supabase/README.md` "Challenges". */
enum class Refusal(val word: String) {
    BadTimeZone("bad_time_zone"), BadStartDate("bad_start_date"), NoInvites("no_invites"), TooManyMembers("too_many_members"),
    NotAFriend("not_a_friend"), TooManyChallenges("too_many_challenges"), ServerFull("server_full"), NotInvited("not_invited"),
    JoiningClosed("joining_closed"), UnknownLift("unknown_lift"), TooManyStarted("too_many_started"),
}

class Refused(val why: Refusal) : AccountException(why.word)

/** The five challenge requests. Every answer is parsed as another phone's input: a row that does not parse is left out. */
class Challenges(private val api: Supabase, private val account: Account) {
    fun list(): List<Challenge> = rows(rpc("my_challenges", "{}")).mapNotNull(::challenge)

    fun board(id: String): List<Standing> = rows(rpc("challenge_board", body(id))).mapNotNull(::standing)

    /** Starts a challenge with [invite] (friends' user ids) and returns its id. [exercise] is strength gain's lift; the server names it from the user's backed-up lifts. */
    fun start(kind: ChallengeKind, exercise: String?, startsOn: LocalDate, weeks: Int, zone: ZoneId, invite: List<String>): String {
        val body = buildJsonObject {
            put("kind", kind.wire)
            exercise?.let { put("exercise", it) }
            put("starts_on", startsOn.toString())
            put("weeks", weeks)
            put("time_zone", wire(zone))
            putJsonArray("invite") { invite.forEach { add(JsonPrimitive(it)) } }
        }.toString()
        val reply = rpc("start_challenge", body)
        val id = runCatching { Json.parseToJsonElement(reply.body).jsonPrimitive.contentOrNull }.getOrNull()
        return id?.takeIf(::uuid) ?: throw Waits("Start: no id")
    }

    fun join(id: String) {
        rpc("join_challenge", body(id))
    }

    /** Declines, leaves, or (the starter, before joining closes) cancels for everyone. */
    fun leave(id: String) {
        rpc("leave_challenge", body(id))
    }

    private fun rpc(function: String, body: String): Reply {
        val r = account.call { api.rest("POST", "rpc/$function", it, body) }
        if (!r.ok && r.code == 400) Refusal.entries.firstOrNull { it.word == r.word }?.let { throw Refused(it) }
        return r.orWait("Challenges")
    }

    companion object {
        /**
         * [z] as the server's zone list names it. A fixed offset (a phone set to "GMT+03:00") goes as its `Etc/GMT` zone, whose sign
         * runs the other way; any other id goes as it is, and one the server lacks is refused with `bad_time_zone`.
         */
        internal fun wire(z: ZoneId): String {
            val s = z.rules.takeIf { it.isFixedOffset }?.getOffset(Instant.EPOCH)?.totalSeconds ?: return z.id
            return when {
                s == 0 -> "UTC"
                s % 3600 == 0 && s / 3600 in -12..14 -> "Etc/GMT%+d".format(java.util.Locale.ROOT, -s / 3600)
                else -> z.id
            }
        }

        private fun body(id: String) = buildJsonObject { put("challenge", id) }.toString()

        private val UUID = Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")
        private fun uuid(s: String) = UUID.matches(s)

        private fun rows(r: Reply): List<JsonObject> = runCatching { (Json.parseToJsonElement(r.body) as JsonArray).filterIsInstance<JsonObject>() }.getOrDefault(emptyList())

        private fun JsonObject.str(k: String) = (get(k) as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
        private fun JsonObject.int(k: String) = (get(k) as? JsonPrimitive)?.takeIf { !it.isString }?.intOrNull
        private fun JsonObject.bool(k: String) = (get(k) as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull

        /** Text someone typed, as the server keeps it: 1 to 64 characters, no control characters. */
        private fun text(s: String?) = s?.takeIf { it.isNotBlank() && it.codePointCount(0, it.length) <= 64 && it == Lifts.clean(it) }

        private fun instant(s: String?) = OffsetDateTime.parse(s!!).toInstant()

        /**
         * [id] as a zone, or when this phone's time zone data lacks it (a zone newer than its tzdb), the fixed offset its start date
         * began at: right until the next change of clocks there.
         */
        private fun zone(id: String, startsOn: LocalDate, startsAt: Instant): ZoneId = runCatching { ZoneId.of(id) }.getOrElse {
            ZoneOffset.ofTotalSeconds(Duration.between(startsAt, startsOn.atStartOfDay().toInstant(ZoneOffset.UTC)).seconds.toInt())
        }

        internal fun challenge(o: JsonObject): Challenge? = runCatching {
            val kind = ChallengeKind.entries.first { it.wire == o.str("kind") }
            val startsOn = LocalDate.parse(o.str("starts_on")!!)
            val startsAt = instant(o.str("starts_at"))
            val lift = if (kind == ChallengeKind.Strength) text(o.str("exercise"))!! to text(o.str("name"))!! else null
            Challenge(
                o.str("id")!!.also { require(uuid(it)) }, text(o.str("starter_name"))!!, o.bool("started_by_me")!!, kind, lift?.first, lift?.second,
                startsOn, o.int("weeks")!!.also { require(it in listOf(1, 2, 4)) }, zone(o.str("time_zone")!!, startsOn, startsAt),
                startsAt, instant(o.str("joins_close")), instant(o.str("ends_at")), o.int("members")!!.also { require(it in 0..20) },
                ChallengeState.entries.first { it.wire == o.str("state") },
            ).takeIf { it.startsAt < it.joinsClose && it.joinsClose <= it.endsAt }
        }.getOrNull()

        internal fun standing(o: JsonObject): Standing? = runCatching {
            val score = when (val s = o["score"]) {
                null, JsonNull -> null
                else -> (s as JsonPrimitive).also { require(!it.isString) }.doubleOrNull!!.also { require(it.isFinite() && it in -1_000_000.0..1_000_000.0) }
            }
            val place = when (o["place"]) {
                null, JsonNull -> null
                else -> o.int("place")!!.also { require(it in 1..20) }
            }
            require((score == null) == (place == null))
            Standing(text(o.str("display_name"))!!, score, place, o.bool("me")!!)
        }.getOrNull()
    }
}
