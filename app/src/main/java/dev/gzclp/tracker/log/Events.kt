package dev.gzclp.tracker.log

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNamingStrategy
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import java.time.OffsetDateTime
import java.time.format.DateTimeFormatter

/** One line of the log. docs/log-format.md is the contract; keep the two in step. */
@Serializable
sealed interface Event

@Serializable @SerialName("program_start")
data class ProgramStart(val fiveRm: Map<String, Int>, val program: String) : Event

@Serializable @SerialName("program")
data class ProgramChosen(val program: String) : Event

@Serializable @SerialName("increments")
data class IncrementsSet(val upperStep: Int, val lowerStep: Int, val cycleBump: Int) : Event

@Serializable @SerialName("exercise_define")
data class ExerciseDefine(val exercise: String, val name: String, val lower: Boolean) : Event

@Serializable @SerialName("day_exercises")
data class DayExercises(val program: String, val day: String, val exercises: List<String>) : Event

/** Creates or redefines a custom split; the newest line per [program] wins. [days] in rotation order. [from] is the preset it was copied from. */
@Serializable @SerialName("program_define")
data class ProgramDefine(val program: String, val name: String, val from: String, val days: List<SplitDay>) : Event

@Serializable
data class SplitDay(val day: String, val title: String, val exercises: List<SplitSlot>)

/** [reps] is the target for each cycle week, light to heavy. */
@Serializable
data class SplitSlot(val exercise: String, val sets: Int, val reps: List<Int>)

/** Deletes a custom split. Its past sessions keep their names. */
@Serializable @SerialName("program_remove")
data class ProgramRemove(val program: String) : Event

@Serializable @SerialName("progression")
data class ProgressionEvent(
    val exercise: String,
    val tier: String,
    val kind: String,
    val fromWeight: Int? = null,
    val toWeight: Int,
    val fromStage: String? = null,
    val toStage: String,
    val sessionId: String? = null,
    val fiveRm: Int? = null,
    val cycleWeek: Int? = null,
    val cycleBase: Int? = null,
    /** `custom` only: the slot's [dev.gzclp.tracker.engine.Wave.key], which keys its cycle state. */
    val scheme: String? = null,
) : Event

/** [mode] "top" starts a session with no clock, one top-set line per exercise. Logs before one-off sets also hold "open" and "quick". */
@Serializable @SerialName("session_start")
data class SessionStart(
    val sessionId: String,
    val program: String,
    val day: String,
    val mode: String = "program",
    val counts: Boolean = true,
) : Event

@Serializable @SerialName("set")
data class SetLogged(
    val sessionId: String,
    val exercise: String,
    val tier: String,
    val stage: String,
    val setIndex: Int,
    val targetReps: Int,
    val actualReps: Int,
    val targetWeight: Int,
    val weight: Int,
    val amrap: Boolean,
    val restSec: Int? = null,
    val restTargetSec: Int? = null,
    /** Rate of perceived exertion, 1 to 10 in half steps; null when not given. Never affects progression. */
    val rpe: Double? = null,
    val addedLb: Double? = null,
    val bodyweightLb: Double? = null,
    /** Set on a top-sets line only: every set done of the exercise, at any weight. The line's own weight and reps are the best one's. */
    val sets: Int? = null,
    /** A one-sided move's reps on the left and on the right, at the one [weight]. [actualReps] is the lower of the two, so a reader that knows neither field reads a true set. */
    val left: Int? = null,
    val right: Int? = null,
    /**
     * A hold's seconds held, and the seconds it was set to hold; on a one-sided hold [left] and [right] are seconds and this is
     * the lower. A hold's [actualReps] and [targetReps] are 0, so a reader that knows neither field scores no lift from it.
     */
    val seconds: Int? = null,
    val targetSeconds: Int? = null,
) : Event

/** In [sessionId], the slot ([exercise], [tier]) is done as [substitute]; a null [substitute] puts the original back. */
@Serializable @SerialName("exercise_swap")
data class ExerciseSwap(val sessionId: String, val exercise: String, val tier: String, val substitute: String? = null) : Event

/** Every earlier line naming [from] reads as naming [to]; with [bodyweight], [from]'s set weight was the body weight. See [remapped]. */
@Serializable @SerialName("exercise_remap")
data class ExerciseRemap(val from: String, val to: String, val bodyweight: Boolean = false) : Event

@Serializable @SerialName("set_clear")
data class SetCleared(val sessionId: String, val exercise: String, val tier: String, val setIndex: Int) : Event

@Serializable @SerialName("session_end")
data class SessionEnd(
    val sessionId: String,
    val program: String,
    val day: String,
    val startedAt: String,
    val durationSec: Long,
    val counts: Boolean? = null,
) : Event

/** Ends the session in progress with no set logged: it is not a workout. */
@Serializable @SerialName("session_discard")
data class SessionDiscard(val sessionId: String) : Event

/**
 * One set done outside any session, such as push-ups at home. Its fields mean what they mean on [SetLogged]; the lines
 * written together share [id], one per set, and [OneOffCleared] deletes them.
 */
@Serializable @SerialName("one_off")
data class OneOff(
    val id: String,
    val exercise: String,
    val setIndex: Int,
    val actualReps: Int,
    val weight: Int,
    val addedLb: Double? = null,
    val bodyweightLb: Double? = null,
    val left: Int? = null,
    val right: Int? = null,
    val seconds: Int? = null,
) : Event

@Serializable @SerialName("one_off_clear")
data class OneOffCleared(val id: String) : Event

@Serializable @SerialName("exercise_meta")
data class ExerciseMeta(
    val exercise: String,
    val bodyweightFactor: Double? = null,
    val parent: String? = null,
    val parentRatio: Double? = null,
) : Event

@Serializable @SerialName("stretch")
data class StretchLogged(
    val id: String,
    val at: String,
    val routine: String,
    val durationSec: Long,
    val moves: List<String> = emptyList(),
) : Event

@Serializable @SerialName("stretch_clear")
data class StretchCleared(val id: String) : Event

/** Creates or redefines a custom stretch routine; the newest line per [routine] wins. [moves] in play order. */
@Serializable @SerialName("stretch_routine_define")
data class StretchRoutineDefine(val routine: String, val name: String, val moves: List<StretchRoutineMove>) : Event

/** One move of a custom routine: a [dev.gzclp.tracker.stretch.StretchMoves] id held for [holdSec], both sides together. */
@Serializable
data class StretchRoutineMove(val move: String, val holdSec: Int)

/** Deletes a custom stretch routine. Its logged sessions keep its id. */
@Serializable @SerialName("stretch_routine_remove")
data class StretchRoutineRemove(val routine: String) : Event

@Serializable @SerialName("water")
data class WaterLogged(
    val id: String,
    val at: String,
    val ml: Int,
) : Event

@Serializable @SerialName("water_clear")
data class WaterCleared(val id: String) : Event

@Serializable @SerialName("food_estimate")
data class FoodEstimate(
    val meal: String,
    val label: String,
    val kcalLow: Int,
    val kcalHigh: Int,
    val confirmed: Boolean = false,
    /** Set for a food scanned by its barcode: [meal] is then a scan's name (FoodLog.scanName), no photo, and kcalLow == kcalHigh. */
    val barcode: String? = null,
    val brand: String? = null,
    val servings: Double? = null,
) : Event

/** Corrects a finished session's [durationSec], such as one left running, and its start when [startedAt] is set; the newest line per [sessionId] wins. */
@Serializable @SerialName("session_edit")
data class SessionEdit(val sessionId: String, val durationSec: Long, val startedAt: String? = null) : Event

/** One weigh-in. [entryId] is its identity: a later line with the same id is an edit. [at] is when it was weighed. */
@Serializable @SerialName("body_weight")
data class BodyWeightLogged(val entryId: String, val at: String, val weight: Double) : Event

@Serializable @SerialName("body_weight_clear")
data class BodyWeightCleared(val entryId: String) : Event

/** A cardio session started now ([Entry.ts] is its start); open until a [CardioLogged] or [CardioCleared] with its [entryId]. */
@Serializable @SerialName("cardio_start")
data class CardioStart(val entryId: String, val activity: String, val name: String) : Event

/** A finished cardio session, or an edit of one: the newest line per [entryId] wins. [durationSec] is active time. */
@Serializable @SerialName("cardio")
data class CardioLogged(
    val entryId: String,
    val activity: String,
    val name: String,
    val startedAt: String,
    val durationSec: Long,
    val distanceM: Int? = null,
    /** 1 to 10 in half steps, as on [SetLogged]. */
    val rpe: Double? = null,
    val notes: String? = null,
) : Event

/** Deletes a finished cardio session, or discards the one in progress. */
@Serializable @SerialName("cardio_clear")
data class CardioCleared(val entryId: String) : Event

data class Entry(val seq: Long, val ts: OffsetDateTime, val event: Event)

object LogCodec {
    const val VERSION = 2
    val TS: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ssXXX")

    @OptIn(ExperimentalSerializationApi::class)
    private val json = Json {
        classDiscriminator = "type"
        namingStrategy = JsonNamingStrategy.SnakeCase
        ignoreUnknownKeys = true
        explicitNulls = false
        encodeDefaults = true
    }

    fun encode(entry: Entry): String {
        val body = json.encodeToJsonElement(Event.serializer(), entry.event).jsonObject
        val head = mapOf(
            "v" to JsonPrimitive(VERSION),
            "seq" to JsonPrimitive(entry.seq),
            "ts" to JsonPrimitive(TS.format(entry.ts)),
        )
        return JsonObject(head + body).toString()
    }

    /** Null for a line this version cannot read (unknown type, other schema version, garbage). */
    fun decode(line: String): Entry? = runCatching {
        val obj = json.parseToJsonElement(line).jsonObject
        if (obj.getValue("v").jsonPrimitive.int != VERSION) return null
        val event = json.decodeFromJsonElement(Event.serializer(), JsonObject(obj - setOf("v", "seq", "ts")))
        Entry(obj.getValue("seq").jsonPrimitive.long, OffsetDateTime.parse(obj.getValue("ts").jsonPrimitive.content, TS), event)
    }.getOrNull()
}
