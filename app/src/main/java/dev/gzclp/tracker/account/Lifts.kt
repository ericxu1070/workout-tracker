package dev.gzclp.tracker.account

import android.content.SharedPreferences
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.ExerciseMeta
import dev.gzclp.tracker.log.SessionBest
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.best
import dev.gzclp.tracker.log.bodyweightFactor
import dev.gzclp.tracker.log.done
import dev.gzclp.tracker.log.holdBest
import dev.gzclp.tracker.log.epley
import dev.gzclp.tracker.log.exerciseLogs
import dev.gzclp.tracker.log.signedAdded
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.net.URLEncoder
import java.time.OffsetDateTime
import java.time.ZoneOffset
import kotlin.math.roundToInt
import java.time.format.DateTimeFormatter

/** One `lifts` row: one exercise of one finished session, as `supabase/README.md` "lifts" makes it from the log. */
data class LiftRow(
    val session: String, val exercise: String, val name: String, val startedAt: OffsetDateTime, val durationSec: Long,
    val topWeight: Int, val topReps: Int, val sets: Int, val e1rm: Int,
) {
    val key: String get() = "$session\t$exercise"

    fun json() = buildJsonObject {
        put("session_id", session)
        put("exercise", exercise)
        put("name", name)
        put("started_at", startedAt.format(DateTimeFormatter.ISO_OFFSET_DATE_TIME))
        put("duration_sec", durationSec)
        put("top_weight_lb", topWeight)
        put("top_reps", topReps)
        put("set_count", sets)
        put("e1rm_lb", e1rm)
    }
}

/** How a lifts sync ended, short of [Waits], [Expired] or [SignedOut], which it throws. */
enum class LiftsResult { Done, ServerFull, Full }

/**
 * Keeps the server's `lifts` rows equal to what this phone's log makes of them: new and changed rows go up, rows of deleted sessions
 * and exercises are deleted, and nothing already there is sent again. What was sent is kept by key in [prefs] (the account's own
 * file), so a run with nothing new sends nothing; a phone that has no record yet reads the server's keys once instead.
 */
class Lifts(private val api: Supabase, private val account: Account, private val prefs: SharedPreferences) {
    fun sync(state: AppState, now: OffsetDateTime): LiftsResult {
        val me = account.session?.userId ?: throw SignedOut()
        val rows = rows(state, now).associateBy { it.key }
        val sent = sent() ?: serverKeys(me)
        fun save() = prefs.edit().putString(SENT, sent.entries.joinToString("\n") { "${it.key}\t${it.value}" }).apply()

        val gone = sent.keys - rows.keys
        val kept = rows.keys.map { it.substringBefore('\t') }.toSet()
        val (whole, part) = gone.partition { it.substringBefore('\t') !in kept }
        for (ids in whole.map { it.substringBefore('\t') }.distinct().chunked(DELETE_BATCH)) {
            val list = ids.joinToString(",") { "\"" + it.replace("\\", "\\\\").replace("\"", "\\\"") + "\"" }
            account.call { api.rest("DELETE", "lifts?session_id=in.(${enc(list)})", it) }.orWait("Lifts")
            sent.keys.removeAll { it.substringBefore('\t') in ids }
            save()
        }
        for (key in part) {
            val (session, exercise) = key.split('\t')
            account.call { api.rest("DELETE", "lifts?session_id=eq.${enc(session)}&exercise=eq.${enc(exercise)}", it) }.orWait("Lifts")
            sent.remove(key)
            save()
        }

        // Saved however the run ends, so rows that went up are not sent again.
        try {
            for (batch in rows.values.filter { sent[it.key] != it.hash }.chunked(UPSERT_BATCH)) {
                val r = upsert(batch)
                when {
                    r.ok -> batch.forEach { sent[it.key] = it.hash }
                    r.word == "server_full" -> return LiftsResult.ServerFull
                    r.word == "lifts_full" -> return LiftsResult.Full
                    // A row the server refuses although it passed [rows]: find it, and keep it from being sent again until it changes,
                    // since every refused row leaves the server dead space to clear (README, "When the database is full").
                    r.code == 400 -> for (row in batch) {
                        val one = upsert(listOf(row))
                        when {
                            one.word == "server_full" -> return LiftsResult.ServerFull
                            one.word == "lifts_full" -> return LiftsResult.Full
                            one.ok || one.code == 400 -> sent[row.key] = row.hash
                            else -> one.orWait("Lifts")
                        }
                    }
                    else -> r.orWait("Lifts")
                }
            }
        } finally {
            save()
        }
        return LiftsResult.Done
    }

    /** The server now holds none of this user's rows (after `delete_backup`), so the next sync sends every one. */
    fun cleared() = prefs.edit().putString(SENT, "").apply()

    private fun upsert(batch: List<LiftRow>): Reply {
        val body = buildJsonArray { batch.forEach { add(it.json()) } }.toString()
        return account.call { api.rest("POST", "lifts", it, body, "resolution=merge-duplicates,return=minimal") }
    }

    /** What this phone sent, by key; null when it has no record of it. */
    private fun sent(): MutableMap<String, Int>? = prefs.getString(SENT, null)?.let { text ->
        text.lines().filter { it.isNotEmpty() }.associateTo(mutableMapOf()) { it.substringBeforeLast('\t') to it.substringAfterLast('\t').toInt() }
    }

    /** The keys of the rows the server holds for [me], read in pages, each marked as needing to be sent again. */
    private fun serverKeys(me: String): MutableMap<String, Int> {
        val out = mutableMapOf<String, Int>()
        var offset = 0
        while (true) {
            val r = account.call {
                api.rest("GET", "lifts?user_id=eq.${enc(me)}&select=session_id,exercise&order=session_id,exercise&limit=$PAGE&offset=$offset", it)
            }.orWait("Lifts")
            val page = json.parseToJsonElement(r.body) as JsonArray
            for (row in page) {
                val o = row.jsonObject
                val s = o["session_id"]?.jsonPrimitive?.contentOrNull ?: continue
                val e = o["exercise"]?.jsonPrimitive?.contentOrNull ?: continue
                out["$s\t$e"] = UNKNOWN
            }
            if (page.size < PAGE) return out
            offset += PAGE
        }
    }

    companion object {
        /** The [prefs] key of what was sent; signing in as someone else removes it. */
        const val SENT = "liftsSent"
        private const val UPSERT_BATCH = 500
        private const val DELETE_BATCH = 50
        private const val PAGE = 1000
        /** The hash of a row whose contents this phone does not know, which no row's own hash equals in practice. */
        private const val UNKNOWN = 0
        private val json = kotlinx.serialization.json.Json
        private val EARLIEST = OffsetDateTime.of(2000, 1, 1, 0, 0, 0, 0, ZoneOffset.UTC)

        private val LiftRow.hash get() = json().toString().hashCode().let { if (it == UNKNOWN) 1 else it }

        private fun enc(s: String) = URLEncoder.encode(s, "UTF-8").replace("+", "%20")

        /** [s] as the server takes a name: no control characters (as Postgres's `[[:cntrl:]]` reads them), at most 64 characters. */
        internal fun clean(s: String): String {
            val cps = s.codePoints().filter { Character.getType(it) != Character.CONTROL.toInt() && it != 0x2028 && it != 0x2029 }.limit(64).toArray()
            return String(cps, 0, cps.size).trim()
        }

        private fun ok(id: String) = id.length in 1..64 && id == clean(id)

        /** The best of bodyweight [sets] by what was added alone: the top set by added weight, and the estimate on it. */
        private fun added(at: OffsetDateTime, sets: List<SetLogged>, meta: ExerciseMeta?): SessionBest {
            val added = sets.map { it to signedAdded(it.exercise, it.weight.toDouble(), meta).coerceAtLeast(0.0) }
            val (top, lb) = added.maxWith(compareBy({ it.second }, { it.first.actualReps }))
            return SessionBest(at, lb.roundToInt(), top.actualReps, added.maxOf { (s, a) -> epley(a, s.actualReps) }, left = top.left, right = top.right)
        }

        /**
         * Every row [state]'s finished sessions make, each held to the server's checks: a session that cannot pass (started before
         * 2000 or after [now], run over a week, an id the server refuses, a number out of range) is left out until an edit fixes it.
         * Nothing sent depends on a weigh-in, since friends are promised never to see body weight: a bodyweight move sends only
         * what was added (help is not a load, so an assisted set adds 0), and a plain one sends 0 and still counts as a day lifted.
         * A hold sends its longest hold: the weight on it, its seconds as the reps, and no estimate (0).
         */
        fun rows(state: AppState, now: OffsetDateTime): List<LiftRow> = state.exerciseLogs().flatMap { log ->
            log.sessions.mapNotNull { (s, sets) ->
                val done = sets.filter { it.done }.ifEmpty { return@mapNotNull null }
                val b = when {
                    log.id in Catalog.hold -> holdBest(s.startedAt, done)!!
                    bodyweightFactor(log.id, log.meta[log.id]) == null -> best(s.startedAt, done, log.meta, null)!!
                    else -> added(s.startedAt, done, log.meta[log.id])
                }
                val count = done.sumOf { it.sets ?: 1 }
                val name = clean(state.name(log.id)).ifEmpty { log.id }
                LiftRow(s.id, log.id, name, s.startedAt, s.durationSec, b.topWeight, b.topReps, count, b.e1rm).takeIf {
                    ok(s.id) && ok(log.id) && !s.startedAt.isBefore(EARLIEST) && !s.startedAt.isAfter(now) &&
                        s.durationSec in 0..604_800 && b.topWeight in -10_000..10_000 && b.e1rm in -10_000..10_000 && b.topReps in 1..10_000 && count in 1..10_000
                }
            }
        }
    }
}
