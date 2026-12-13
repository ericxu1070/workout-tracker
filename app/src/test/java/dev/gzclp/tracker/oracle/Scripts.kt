package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.Activity
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Increments
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Scheme
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.BodyWeight
import dev.gzclp.tracker.log.Cardio
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Deletion
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.Exercise
import dev.gzclp.tracker.log.ExerciseMeta
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.SetKey
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.log.StretchCleared
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.log.WaterCleared
import dev.gzclp.tracker.log.WaterLogged
import dev.gzclp.tracker.log.adaptSessionStartEvents
import dev.gzclp.tracker.log.count
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.stretch.StretchRoutines
import dev.gzclp.tracker.ui.topLines
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.io.File
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.util.Random

/**
 * Command scripts: what a user taps, as a list of steps that each name a [Commands] function, its arguments and the clock.
 * [ScriptRunner] plays a step against a real [Store] the way `MainActivity` and `AppModel` call it, and [ScriptGen] writes
 * seeded scripts by playing them as it goes. The Dart port plays the same scripts and must write the same bytes.
 */
object Scripts {
    val EPOCH: OffsetDateTime = OffsetDateTime.parse("1970-01-01T00:00:00Z")

    fun time(s: String): OffsetDateTime = OffsetDateTime.parse(s, LogCodec.TS)

    /** The script file: one step per line, ASCII only, so a lone surrogate survives the file. */
    fun text(seed: Int, steps: List<JsonObject>): String = buildString {
        append("{\"seed\":").append(seed).append(",\"steps\":[\n")
        append(steps.joinToString(",\n"))
        append("\n]}\n")
    }.let(::ascii)

    fun ascii(s: String): String = buildString { s.forEach { if (it.code < 0x7f) append(it) else append("\\u%04x".format(it.code)) } }

    fun steps(text: String): List<JsonObject> = Json.parseToJsonElement(text).jsonObject.getValue("steps").jsonArray.map { it.jsonObject }

    /**
     * Plays [steps] into [file]; at [restartAt] the store is read back from the file, as after the app is killed. With
     * [from], the file is first replaced by as many lines of [from] as it holds, so the rest is appended to that log.
     */
    fun play(steps: List<JsonObject>, file: File, restartAt: Int = -1, from: ByteArray? = null): List<String> {
        file.delete()
        val runner = ScriptRunner(file)
        return steps.mapIndexed { i, step ->
            if (i == restartAt) {
                if (from != null) file.writeBytes(prefix(from, if (file.exists()) newlines(file.readBytes()).size else 0))
                runner.restart()
            }
            runner.run(step).first
        }
    }

    /** The first [lines] lines of [bytes]. */
    fun prefix(bytes: ByteArray, lines: Int): ByteArray = bytes.copyOf(newlines(bytes).take(lines).lastOrNull()?.plus(1) ?: 0)

    fun newlines(bytes: ByteArray): List<Int> = bytes.indices.filter { bytes[it] == '\n'.code.toByte() }

    fun ex(e: Exercise): JsonObject = buildJsonObject {
        put("id", e.id)
        put("name", e.name)
        put("tier", e.tier.id)
        put("sets", e.scheme.sets)
        put("reps", e.scheme.reps)
        put("amrap", e.scheme.amrap)
        put("weight", e.weight)
        put("week", e.week)
        put("swappedFrom", e.swappedFrom)
        put("wave", e.wave?.let(::wave) ?: JsonNull)
    }

    fun wave(w: Wave): JsonObject = buildJsonObject {
        put("sets", w.sets)
        put("reps", JsonArray(w.reps.map(::JsonPrimitive)))
    }

    fun body(e: Event): JsonObject = JsonObject(Json.parseToJsonElement(LogCodec.encode(Entry(0, EPOCH, e))).jsonObject - setOf("v", "seq", "ts"))
}

private fun JsonObject.str(k: String) = getValue(k).jsonPrimitive.content
private fun JsonObject.strOrNull(k: String) = this[k]?.takeIf { it !is JsonNull }?.jsonPrimitive?.content
private fun JsonObject.int(k: String) = getValue(k).jsonPrimitive.int
private fun JsonObject.intOrNull(k: String) = this[k]?.takeIf { it !is JsonNull }?.jsonPrimitive?.int
private fun JsonObject.long(k: String) = getValue(k).jsonPrimitive.long
private fun JsonObject.dbl(k: String) = getValue(k).jsonPrimitive.double
private fun JsonObject.dblOrNull(k: String) = this[k]?.takeIf { it !is JsonNull }?.jsonPrimitive?.double
private fun JsonObject.obj(k: String) = getValue(k).jsonObject

/** Plays one step. Undo is kept as `MainActivity` keeps it: the last undoable tap, put back by an `undo` step. */
class ScriptRunner(private val file: File) {
    var store = Store(file)
        private set
    private var undo: Pair<String, (OffsetDateTime) -> Unit>? = null
    val state: AppState get() = store.state.value

    fun restart() {
        store = Store(file)
    }

    private fun exercise(o: JsonObject) = Exercise(
        o.str("id"), o.str("name"), Tier.of(o.str("tier"))!!, Scheme(o.int("sets"), o.int("reps"), o.getValue("amrap").jsonPrimitive.boolean),
        o.intOrNull("weight"), o.intOrNull("week"), o.strOrNull("swappedFrom"), o["wave"]?.takeIf { it !is JsonNull }?.jsonObject?.let(::wave),
    )

    private fun wave(o: JsonObject) = Wave(o.int("sets"), o.getValue("reps").jsonArray.map { it.jsonPrimitive.int })

    private fun rest(a: JsonObject) = a.obj("rest").mapKeys { Tier.of(it.key)!! }.mapValues { it.value.jsonPrimitive.int }

    private fun activity(o: JsonObject) = Activity(o.str("id"), o.str("name"))

    private fun deletion(o: JsonObject): Deletion = when (o.str("kind")) {
        "workout" -> Deletion.Workout(o.str("id"))
        "exercise" -> Deletion.Exercise(o.str("id"), o.str("exercise"), o.str("tier"))
        "cardio" -> Deletion.Cardio(o.str("id"))
        else -> Deletion.WeighIn(o.str("id"))
    }

    private fun raw(o: JsonObject, at: OffsetDateTime): Event =
        LogCodec.decode(JsonObject(mapOf("v" to JsonPrimitive(2), "seq" to JsonPrimitive(0), "ts" to JsonPrimitive(LogCodec.TS.format(at))) + o).toString())!!.event

    private fun plates(o: JsonObject?) = if (o == null) Plates() else Plates(o.int("bar"), o.obj("pairs").entries.associate { it.key.toDouble() to it.value.jsonPrimitive.int })

    private fun i(x: Number?): JsonElement = JsonPrimitive(x)

    /** Runs [step]: the [Commands] function it called, and for a query its result. */
    fun run(step: JsonObject): Pair<String, JsonElement?> {
        val at = Scripts.time(step.str("at"))
        val a = step["args"]?.jsonObject ?: JsonObject(emptyMap())
        val s = state
        fun d(build: (AppState) -> List<Event>) = store.dispatch(at, build)
        val cmd = step.str("cmd")
        val result: JsonElement? = when (cmd) {
            "setup" -> d { if (it.started) emptyList() else Commands.setup(a.obj("fiveRm").entries.associate { (k, v) -> Lift.of(k)!! to v.jsonPrimitive.int }, a.str("program")) }.let { null }
            "merge" -> d(Commands::merge).let { null }
            "chooseProgram" -> d { Commands.chooseProgram(it, a.str("id")) }.let { null }
            "setIncrements" -> d { Commands.setIncrements(it, Increments(a.int("upper"), a.int("lower"), a.int("bump"))) }.let { null }
            "startingWeight" -> d { Commands.startingWeight(it, exercise(a.obj("ex")), a.int("weight")) }.let { null }
            "start" -> d { Commands.start(it, at) }.let { null }
            "startAdapt" -> {
                if (Commands.missingWeight(s) == null) d { st ->
                    val adapt = st.adaptSessionStartEvents(st.nextDay)
                    adapt + Commands.start(adapt.fold(st) { x, e -> x.apply(Entry(0, at, e)) }, at)
                }
                null
            }
            "logSet" -> d {
                Commands.logSet(it, exercise(a.obj("ex")), a.int("setIndex"), a.int("reps"), a.int("weight"), at, rest(a), a.dblOrNull("rpe"), a.intOrNull("sets"), a.intOrNull("right"))
            }.let { null }
            "quickLog" -> d { Commands.quickLog(it, a.str("name"), a.int("sets"), a.int("reps"), a.intOrNull("weight"), at, a.intOrNull("right")) }.let { null }
            "clearSet" -> {
                val ex = exercise(a.obj("ex"))
                val saved = s.active?.sets?.get(SetKey(ex.id, ex.tier, a.int("setIndex")))
                d { Commands.clearSet(it, ex, a.int("setIndex")) }
                if (saved != null) undo = "restoreSet" to { _ -> store.dispatch(saved.ts) { Commands.restoreSet(it, saved.event) } }
                null
            }
            "delete" -> {
                val t = deletion(a)
                val run = (t as? Deletion.Cardio)?.let { s.cardio[it.id] }
                val before = (t as? Deletion.WeighIn)?.let { s.bodyWeights[it.id] }
                d { Commands.delete(it, t) }
                if (run != null) undo = "restoreCardio" to { now -> store.dispatch(now) { Commands.restoreCardio(it, run) } }
                if (before != null) undo = "undoBodyWeight" to { now -> store.dispatch(now) { Commands.undoBodyWeight(it, before.id, before) } }
                null
            }
            "editWeight" -> d { Commands.editWeight(it, exercise(a.obj("ex")), a.int("weight")) }.let { null }
            "end" -> d { Commands.end(it, at, a.intOrNull("newFiveRm")) }.let { null }
            "startTop" -> d { Commands.startTop(it, at) }.let { null }
            "endTop" -> d { Commands.endTop(it, at, a.long("durationSec")) }.let { null }
            "editSession" -> d { Commands.editSession(it, a.str("id"), a.long("durationSec"), a.strOrNull("startedAt")?.let(Scripts::time)) }.let { null }
            "addExercise" -> d { st -> st.program.day(a.str("day"))?.let { Commands.addExercise(st, st.program, it, a.str("name")) }.orEmpty() }.let { null }
            "swap" -> d { Commands.swap(it, exercise(a.obj("ex")), a.str("name")) }.let { null }
            "removeExercise" -> d { st -> st.program.day(a.str("day"))?.let { Commands.removeExercise(st, st.program, it, a.str("id")) }.orEmpty() }.let { null }
            "copySplit" -> d { Commands.copySplit(it, a.str("from"), a.str("name")) }.let { null }
            "deleteSplit" -> d { Commands.deleteSplit(it, a.str("id")) }.let { null }
            "renameSplit" -> d { Commands.renameSplit(it, a.str("id"), a.str("name")) }.let { null }
            "addDay" -> d { Commands.addDay(it, a.str("id"), a.str("title")) }.let { null }
            "renameDay" -> d { Commands.renameDay(it, a.str("id"), a.str("day"), a.str("title")) }.let { null }
            "removeDay" -> d { Commands.removeDay(it, a.str("id"), a.str("day")) }.let { null }
            "moveDay" -> d { Commands.moveDay(it, a.str("id"), a.int("from"), a.int("to")) }.let { null }
            "addSplitExercise" -> d { Commands.addSplitExercise(it, a.str("id"), a.str("day"), a.str("name")) }.let { null }
            "removeSplitExercise" -> d { Commands.removeSplitExercise(it, a.str("id"), a.str("day"), a.str("ex")) }.let { null }
            "moveSplitExercise" -> d { Commands.moveSplitExercise(it, a.str("id"), a.str("day"), a.int("from"), a.int("to")) }.let { null }
            "setWave" -> d { Commands.setWave(it, a.str("id"), a.str("day"), a.str("ex"), wave(a.obj("wave"))) }.let { null }
            "setAll" -> d { Commands.setAll(it, a.str("id"), wave(a.obj("wave"))) }.let { null }
            "newStretchRoutine" -> d { st ->
                Commands.newStretchRoutine(st, a.str("name"), a.getValue("moves").jsonArray.map { m -> StretchMoves.of(m.jsonObject.str("move"))!!.copy(holdSec = m.jsonObject.int("holdSec")) })
            }.let { null }
            "renameStretchRoutine" -> d { Commands.renameStretchRoutine(it, a.str("id"), a.str("name")) }.let { null }
            "addStretchMove" -> d { Commands.addStretchMove(it, a.str("id"), a.str("move")) }.let { null }
            "removeStretchMove" -> d { Commands.removeStretchMove(it, a.str("id"), a.int("index")) }.let { null }
            "moveStretchMove" -> d { Commands.moveStretchMove(it, a.str("id"), a.int("from"), a.int("to")) }.let { null }
            "setStretchHold" -> d { Commands.setStretchHold(it, a.str("id"), a.int("index"), a.int("sec")) }.let { null }
            "deleteStretchRoutine" -> d { Commands.deleteStretchRoutine(it, a.str("id")) }.let { null }
            "logBodyWeight" -> d { st ->
                Commands.logBodyWeight(st, a.strOrNull("id"), Scripts.time(a.str("at")), a.dbl("lb")).also { e ->
                    e.filterIsInstance<BodyWeightLogged>().firstOrNull()?.let { w ->
                        val before = st.bodyWeights[w.entryId]
                        undo = "undoBodyWeight" to { now -> store.dispatch(now) { Commands.undoBodyWeight(it, w.entryId, before) } }
                    }
                }
            }.let { null }
            "clearBodyWeight" -> {
                val id = a.str("id")
                s.bodyWeights[id]?.let { before ->
                    d { Commands.clearBodyWeight(it, id) }
                    undo = "undoBodyWeight" to { now -> store.dispatch(now) { Commands.undoBodyWeight(it, id, before) } }
                }
                null
            }
            "startCardio" -> d { Commands.startCardio(it, activity(a.obj("activity")), at) }.let { null }
            "stopCardio" -> d { Commands.stopCardio(it, at, a.long("durationSec"), a.intOrNull("distanceM"), a.dblOrNull("rpe"), a.strOrNull("notes")) }.let { null }
            "logCardio" -> d {
                Commands.logCardio(
                    it, a.strOrNull("id"), activity(a.obj("activity")), Scripts.time(a.str("startedAt")), a.long("durationSec"),
                    a.intOrNull("distanceM"), a.dblOrNull("rpe"), a.strOrNull("notes"), at,
                )
            }.let { null }
            "clearCardio" -> d { Commands.clearCardio(it, a.str("id")) }.let { null }
            "undoBodyWeight" -> d { st ->
                Commands.undoBodyWeight(st, a.str("id"), a["before"]?.takeIf { it !is JsonNull }?.jsonObject?.let { BodyWeight(a.str("id"), Scripts.time(it.str("at")), it.dbl("lb")) })
            }.let { null }
            "restoreCardio" -> d {
                Commands.restoreCardio(it, Cardio(a.str("id"), a.obj("activity").str("id"), a.obj("activity").str("name"), Scripts.time(a.str("startedAt")), a.long("durationSec"), a.intOrNull("distanceM"), a.dblOrNull("rpe"), a.strOrNull("notes")))
            }.let { null }
            "undo" -> {
                undo?.second?.invoke(at)
                null
            }
            "event" -> d { listOf(raw(a.obj("event"), at)) }.let { null }
            "missingWeight" -> Commands.missingWeight(s)?.let(Scripts::ex) ?: JsonNull
            "restSec" -> i(Commands.restSec(Tier.of(a.str("tier"))!!, a.int("reps"), rest(a)))
            "setWeight" -> i(Commands.setWeight(s, exercise(a.obj("ex")), a.int("setIndex")))
            "reps" -> JsonArray(Commands.reps(s, exercise(a.obj("ex"))).map(::i))
            "pendingFiveRm" -> Commands.pendingFiveRm(s)?.let(Scripts::ex) ?: JsonNull
            "lastTop" -> Commands.lastTop(s, a.str("exercise"))?.let { JsonPrimitive(LogCodec.encode(Entry(0, Scripts.EPOCH, it))) } ?: JsonNull
            "topDurationSec" -> i(Commands.topDurationSec(s.active?.sets?.values?.map { it.event }.orEmpty()))
            "suggestWeight" -> i(Commands.suggestWeight(s, a.str("exercise"), a.int("reps")))
            "upcoming" -> buildJsonArray {
                Commands.upcoming(s, a.int("n")).forEach { (day, list) ->
                    add(buildJsonObject { put("day", day.id); put("exercises", JsonArray(list.map(Scripts::ex))) })
                }
            }
            "dayList" -> s.programOf(a.str("program")).let { p -> p.day(a.str("day"))?.let { JsonArray(Commands.dayList(s, p, it).map(::JsonPrimitive)) } } ?: JsonNull
            "estimate" -> i(Commands.estimate(s, exercise(a.obj("ex")), plates(a["plates"]?.jsonObject)))
            "recentActivities" -> JsonArray(Commands.recentActivities(s, a.int("n")).map { buildJsonObject { put("id", it.id); put("name", it.name) } })
            else -> error("unknown command $cmd")
        }
        val name = if (cmd == "undo") undo?.first.also { undo = null } ?: "undo" else cmd
        return name to result
    }
}

/**
 * Writes the script for [seed]: it plays each step as it picks it, so the next pick sees the state the last one left, and
 * mixes plausible taps with edge ones (non-ASCII and 40-char names, zero and huge weights, clocks across DST and zones).
 */
class ScriptGen(private val seed: Int, file: File) {
    private val r = Random(seed.toLong())
    private val runner = ScriptRunner(file.also { it.delete() })
    val steps = mutableListOf<JsonObject>()
    private var zone: ZoneId = ZoneId.of(pick(ZONES))
    private var instant: Instant = Instant.ofEpochSecond(1_704_067_200L + r.nextLong().mod(220_000_000L))
    private var added = mutableListOf<String>()
    private val st: AppState get() = runner.state

    init {
        if (chance(0.4)) zone.rules.nextTransition(instant)?.let { instant = it.instant.minusSeconds(60L + r.nextInt(6 * 3600)) }
    }

    private fun chance(p: Double) = r.nextDouble() < p
    private fun <T> pick(xs: List<T>): T = xs[r.nextInt(xs.size)]
    private fun between(lo: Int, hi: Int) = lo + r.nextInt(hi - lo + 1)
    private fun now(): OffsetDateTime = instant.atZone(zone).toOffsetDateTime()
    private fun ts(t: OffsetDateTime) = LogCodec.TS.format(t)

    private fun tick(lo: Long, hi: Long) {
        instant = instant.plusSeconds(lo + r.nextLong().mod(hi - lo + 1))
        if (chance(0.01)) zone = ZoneId.of(pick(ZONES))
        if (chance(0.005)) instant = instant.minusSeconds(between(1, 3600).toLong())
    }

    private fun emit(cmd: String, args: JsonObject = JsonObject(emptyMap())): JsonElement? {
        val step = buildJsonObject {
            put("at", ts(now()))
            put("cmd", cmd)
            put("args", args)
        }
        val before = st.lastSeq
        val (_, result) = runner.run(step)
        steps += JsonObject(step + (if (cmd in QUERIES) "expect" to (result ?: JsonNull) else "n" to JsonPrimitive(st.lastSeq - before)))
        return result
    }

    fun script(): List<JsonObject> {
        val n = between(10, 30 + r.nextInt(if (chance(0.1)) 400 else 120))
        while (steps.size < n) {
            val a = st.active
            when {
                !st.started -> beforeSetup()
                a != null && a.clock -> inSession()
                a != null -> inTop()
                st.cardioActive != null -> inCardio()
                else -> idle()
            }
        }
        return steps
    }

    private fun args(build: kotlinx.serialization.json.JsonObjectBuilder.() -> Unit) = buildJsonObject(build)

    private fun restArg(): JsonObject = buildJsonObject {
        Tier.entries.forEach { t -> put(t.id, if (chance(0.15)) pick(listOf(0, 30, 45, 75, 150, 240, 300, 600)) else t.defaultRestSec) }
    }

    private fun weight(around: Int?): Int = when {
        chance(0.03) -> 0
        chance(0.02) -> pick(listOf(1, 3, 999_999, Int.MAX_VALUE, -5))
        around != null && chance(0.8) -> (around + 5 * between(-2, 2)).coerceAtLeast(0)
        else -> 5 * between(1, 80)
    }

    private fun rpe(): Double? = if (chance(0.7)) null else pick(listOf(6.0, 7.0, 7.5, 8.0, 8.5, 9.0, 9.5, 10.0, 7.25, 8.74, 0.5, 0.74, 0.75, 10.2, 10.3, 11.0, 1.0, 5.5))

    fun name(): String = when (between(0, 9)) {
        0, 1 -> pick(Catalog.all).name.let { if (chance(0.5)) it else variant(it) }
        2, 3 -> pick(CUSTOM)
        4, 5 -> pick(UNICODE)
        6 -> pick(EDGE)
        7 -> st.moves.values.toList().let { if (it.isEmpty()) "Squat" else variant(pick(it).name) }
        8 -> pick(MERGEABLE)
        else -> long()
    }

    private fun variant(n: String) = when (between(0, 4)) {
        0 -> n.uppercase()
        1 -> n.lowercase()
        2 -> "  $n\t"
        3 -> n.replace(" ", "  \n ")
        else -> " $n "
    }

    private fun long(): String = when (between(0, 3)) {
        0 -> "A very long exercise name that goes on well past forty characters"
        1 -> "x".repeat(39) + "💪 curls"
        2 -> "Thirty eight characters of name, then " + "🏋️‍♀️ lift"
        else -> "Ж".repeat(41)
    }

    private fun title(): String = when (between(0, 6)) {
        0 -> pick(listOf("Push", "Pull", "Legs", "Upper", "Lower", "Arms day", "Full body", "Day A"))
        1 -> pick(UNICODE)
        2 -> pick(EDGE)
        3 -> long()
        4 -> pick(listOf("My split", "PPL 2", "Bro split v2", "Summer", "Übung", "Copy of PPL"))
        else -> "Day ${between(1, 30)}"
    }

    private fun wave(): Wave = when {
        chance(0.1) -> Wave(pick(listOf(0, 11, 3)), listOf(between(0, 60), between(1, 50), between(1, 51)))
        chance(0.05) -> Wave(3, listOf(10, 8))
        chance(0.3) -> Wave.DEFAULT
        else -> Wave(between(1, 10), List(3) { between(1, 50) })
    }

    private fun anyId(): String = when (between(0, 3)) {
        0 -> pick(Catalog.all).id
        1 -> st.moves.keys.toList().let { pick(it) }
        2 -> pick(listOf("pull_ups", "assisted_pull_up", "unknown_move", "handstand_press", "plank", "pistol_squat"))
        else -> pick(st.moves.keys.toList())
    }

    private fun beforeSetup() {
        when (between(0, 9)) {
            0 -> emit("start")
            1 -> emit("logBodyWeight", args { put("id", JsonNull); put("at", ts(now())); put("lb", 150.0 + between(0, 800) / 10.0) })
            2 -> emit("quickLog", args { put("name", "Push-up"); put("sets", 2); put("reps", 10); put("weight", JsonNull) })
            else -> emit("setup", args {
                put("fiveRm", buildJsonObject {
                    val lifts = Lift.entries.shuffled(kotlin.random.Random(r.nextLong())).let { if (chance(0.1)) it.drop(between(0, 4)) else it }
                    lifts.forEach { put(it.id, if (chance(0.05)) pick(listOf(0, 1, 7, 2_000_000, 137)) else 5 * between(9, 100)) }
                })
                put("program", pick(Programs.all).id)
            })
        }
        tick(5, 600)
    }

    private fun startWorkout() {
        val missing = Commands.missingWeight(st)?.let(Scripts::ex)
        if (chance(0.2)) emit("missingWeight")
        if (missing != null) {
            val est = if (chance(0.5)) emit("estimate", args { put("ex", missing); if (chance(0.3)) put("plates", platesArg()) }) else null
            val w = (est as? JsonPrimitive)?.takeIf { it !is JsonNull }?.int ?: weight(null)
            emit(if (chance(0.5)) "editWeight" else "startingWeight", args { put("ex", missing); put("weight", w) })
            tick(2, 30)
            return
        }
        added.clear()
        when (between(0, 9)) {
            0, 1, 2 -> emit("startAdapt")
            3 -> emit("startTop")
            else -> emit("start")
        }
        tick(30, 300)
    }

    private fun platesArg() = buildJsonObject {
        put("bar", pick(listOf(45, 35, 15, 0)))
        put("pairs", buildJsonObject { Plates.SIZES.forEach { put(it.toString(), between(0, 4)) } })
    }

    private fun sessionEx(): Pair<JsonObject, Exercise>? {
        val list = st.sessionExercises()
        if (list.isEmpty()) return null
        val i = r.nextInt(list.size)
        return JsonObject(Scripts.ex(list[i]) + mapOf("src" to JsonPrimitive("session"), "i" to JsonPrimitive(i))) to list[i]
    }

    private fun inSession() {
        val a = st.active!!
        val pair = sessionEx()
        if (pair == null) {
            emit("end", args {})
            return
        }
        val list = st.sessionExercises()
        val next = list.flatMap { e -> (1..e.scheme.sets).map { e to it } }.firstOrNull { (e, i) -> SetKey(e.id, e.tier, i) !in a.sets }
        val roll = between(0, 99)
        when {
            next != null && roll < 62 -> {
                val (e, i) = next
                val j = list.indexOf(e)
                val exArg = JsonObject(Scripts.ex(e) + mapOf("src" to JsonPrimitive("session"), "i" to JsonPrimitive(j)))
                val pre = if (chance(0.2)) emit("setWeight", args { put("ex", exArg); put("setIndex", i) }) else null
                val w = (pre as? JsonPrimitive)?.takeIf { it !is JsonNull }?.int ?: weight(e.weight)
                logSet(exArg, e, i, w)
                tick(if (chance(0.03)) 0 else 45, 300)
            }
            roll < 70 && a.sets.isNotEmpty() -> {
                val key = pick(a.sets.keys.toList())
                val e = list.firstOrNull { it.id == key.exercise && it.tier == key.tier } ?: return
                logSet(Scripts.ex(e), e, key.setIndex, if (chance(0.3)) a.sets.getValue(key).event.weight else weight(e.weight), same = chance(0.3))
                tick(5, 60)
            }
            roll < 75 && a.sets.isNotEmpty() -> {
                val key = pick(a.sets.keys.toList())
                val e = list.firstOrNull { it.id == key.exercise && it.tier == key.tier }?.let(Scripts::ex)
                    ?: buildJsonObject { put("id", key.exercise); put("name", key.exercise); put("tier", key.tier.id); put("sets", 3); put("reps", 10); put("amrap", false); put("weight", JsonNull); put("week", JsonNull); put("swappedFrom", JsonNull); put("wave", JsonNull) }
                emit("clearSet", args { put("ex", e); put("setIndex", key.setIndex) })
                tick(1, 20)
                if (chance(0.5)) {
                    if (chance(0.2)) emit("reps", args { put("ex", e) })
                    emit("undo")
                    tick(1, 10)
                }
            }
            roll < 80 -> {
                emit("swap", args { put("ex", pair.first); put("name", if (chance(0.2)) (pair.second.swappedFrom?.let { st.name(it) } ?: pair.second.name) else name()) })
                tick(5, 60)
            }
            roll < 83 -> {
                emit("editWeight", args { put("ex", pair.first); put("weight", weight(pair.second.weight)) })
                tick(5, 60)
            }
            roll < 86 -> emit(pick(listOf("reps", "setWeight", "pendingFiveRm", "upcoming", "suggestWeight", "estimate", "restSec")), queryArgs(pair))
            roll < 88 -> {
                emit(pick(listOf("start", "startTop", "quickLog", "startCardio", "endTop", "clearSet")), args {
                    put("name", name()); put("sets", 3); put("reps", 10); put("weight", 20); put("activity", activityArg())
                    put("durationSec", 1800); put("ex", pair.first); put("setIndex", between(1, 12))
                })
            }
            roll < 90 && chance(0.2) -> {
                tick(3600, 6 * 3600)
                emit("end", args {})
            }
            next == null || roll >= 94 -> finish()
            else -> tick(10, 120)
        }
    }

    private fun queryArgs(pair: Pair<JsonObject, Exercise>) = args {
        put("ex", pair.first)
        put("setIndex", between(1, 4))
        put("exercise", pair.second.id)
        put("reps", pick(listOf(1, 3, 5, 8, 10, 12, 15)))
        put("n", between(1, 3))
        put("tier", pick(Tier.entries).id)
        put("rest", restArg())
        if (chance(0.3)) put("plates", platesArg())
    }

    private fun finish() {
        val pending = emit("pendingFiveRm") as? JsonObject
        val rm = if (pending != null) (if (chance(0.8)) weight(pending["weight"]?.jsonPrimitive?.int) else null) else if (chance(0.05)) 300 else null
        emit("end", args { put("newFiveRm", rm) })
        tick(600, 3 * 24 * 3600)
    }

    private fun logSet(exArg: JsonObject, e: Exercise, i: Int, w: Int, same: Boolean = false, sets: Int? = null) {
        val target = e.scheme.reps
        val reps = when {
            same -> st.active?.sets?.get(SetKey(e.id, e.tier, i))?.event?.let { it.left ?: it.count } ?: target
            chance(0.05) -> 0
            chance(0.03) -> pick(listOf(100, 600, 1000, Int.MAX_VALUE, -3))
            chance(0.6) -> target
            else -> (target + between(-4, 6)).coerceAtLeast(0)
        }
        emit("logSet", args {
            put("ex", exArg)
            put("setIndex", i)
            put("reps", reps)
            put("weight", w)
            put("rest", restArg())
            rpe()?.let { put("rpe", it) }
            sets?.let { put("sets", it) }
            if (e.id in Catalog.oneSided && chance(0.7)) put("right", (reps + between(-2, 2)).coerceAtLeast(-1))
        })
    }

    private fun inTop() {
        val a = st.active!!
        val lines = topLines(st, added)
        val open = lines.filter { SetKey(it.id, it.tier, 1) !in a.sets }
        val roll = between(0, 99)
        when {
            open.isNotEmpty() && roll < 55 -> {
                val e = pick(open)
                val w = if (chance(0.3)) emit("suggestWeight", args { put("exercise", e.id); put("reps", e.scheme.reps) })?.jsonPrimitive?.int ?: weight(e.weight) else weight(e.weight)
                logSet(Scripts.ex(e), e, 1, w, sets = if (chance(0.05)) pick(listOf(0, 21, 50, -1)) else between(1, 6))
                tick(30, 300)
            }
            roll < 65 -> {
                added += if (chance(0.5)) pick(Catalog.all).id else anyId()
                if (chance(0.3)) emit("lastTop", args { put("exercise", added.last()) })
                tick(5, 30)
            }
            roll < 72 && a.sets.isNotEmpty() -> {
                val key = pick(a.sets.keys.toList())
                val e = lines.firstOrNull { it.id == key.exercise && it.tier == key.tier } ?: return
                if (chance(0.4)) logSet(Scripts.ex(e), e, 1, weight(e.weight), same = chance(0.4), sets = between(1, 8))
                else {
                    emit("clearSet", args { put("ex", Scripts.ex(e)); put("setIndex", 1) })
                    if (chance(0.5)) emit("undo")
                }
                tick(5, 60)
            }
            roll < 76 -> emit(pick(listOf("start", "startTop", "logBodyWeight")), args { put("id", JsonNull); put("at", ts(now())); put("lb", 181.37) })
            else -> {
                val est = emit("topDurationSec")?.jsonPrimitive?.long ?: 300
                tick(60, 1800)
                emit("endTop", args { put("durationSec", if (chance(0.7)) est else pick(listOf(0L, 59L, 60L, 86_400L, 86_401L, est + 300 * between(-3, 6)))) })
                tick(600, 3 * 24 * 3600)
            }
        }
    }

    private fun activityArg(): JsonObject = buildJsonObject {
        val act = when (between(0, 9)) {
            in 0..5 -> pick(Activities.all)
            6 -> Activities.typed(pick(listOf("Spikeball", "Disc golf", "Parkour", "Sauna 🔥", "Kendo 剣道", "Jump rope")))!!
            7 -> Activity(pick(listOf("", "  ")), "Blank id")
            8 -> Activity("custom_long", "A cardio activity name that is far longer than forty characters")
            else -> Activity("blank_name", pick(listOf("", "   ", " ")))
        }
        put("id", act.id)
        put("name", act.name)
    }

    private fun cardioArgs(startedAt: OffsetDateTime?) = args {
        put("durationSec", if (chance(0.1)) pick(listOf(0L, 1L, 86_400L, 86_401L, -5L)) else between(300, 7200).toLong())
        put("distanceM", if (chance(0.5)) JsonNull else JsonPrimitive(if (chance(0.1)) pick(listOf(0, 1, 1_000_000, 1_000_001)) else between(500, 42_195)))
        rpe()?.let { put("rpe", it) }
        put("notes", if (chance(0.6)) JsonNull else JsonPrimitive(pick(NOTES)))
        startedAt?.let { put("startedAt", ts(it)) }
    }

    private fun inCardio() {
        tick(300, 5400)
        when (between(0, 9)) {
            in 0..5 -> emit("stopCardio", cardioArgs(null))
            6 -> emit("clearCardio", args { put("id", st.cardioActive!!.id) })
            7 -> emit(pick(listOf("start", "startTop", "startCardio")), args { put("activity", activityArg()) })
            else -> emit("recentActivities", args { put("n", between(1, 5)) })
        }
    }

    private fun idle() {
        val roll = between(0, 99)
        when {
            roll < 28 -> startWorkout()
            roll < 32 -> quickLog()
            roll < 40 -> bodyWeight()
            roll < 50 -> cardio()
            roll < 58 -> program()
            roll < 70 -> split()
            roll < 77 -> stretch()
            roll < 83 -> history()
            roll < 88 -> raw()
            roll < 90 -> emit("merge")
            roll < 91 -> noSession()
            roll < 95 -> query()
            else -> tick(3600, 4 * 24 * 3600)
        }
        tick(30, 6 * 3600)
    }

    private fun noSession() {
        val list = st.exercises(st.program.days.first())
        val ex = if (list.isEmpty()) null else Scripts.ex(list[r.nextInt(list.size)])
        when (between(0, 5)) {
            0 -> emit("end", args { put("newFiveRm", JsonNull) })
            1 -> emit("endTop", args { put("durationSec", 600) })
            2 -> if (ex != null) emit("clearSet", args { put("ex", ex); put("setIndex", 1) })
            3 -> if (ex != null) emit("startingWeight", args { put("ex", ex); put("weight", 100) })
            4 -> {
                val w = st.bodyWeights.values.toList().let { if (it.isEmpty() || chance(0.3)) null else pick(it) }
                emit("undoBodyWeight", args {
                    put("id", w?.id ?: "w0")
                    put("before", if (w == null || chance(0.3)) JsonNull else buildJsonObject { put("at", ts(w.at)); put("lb", if (chance(0.5)) w.lb else w.lb + 1) })
                })
            }
            else -> {
                val c = st.cardio.values.toList().let { if (it.isEmpty()) null else pick(it) } ?: return
                emit("restoreCardio", args {
                    put("id", if (chance(0.5)) c.id else "c1")
                    put("activity", buildJsonObject { put("id", c.activity); put("name", c.name) })
                    put("startedAt", ts(c.startedAt)); put("durationSec", c.durationSec); put("distanceM", c.distanceM); put("rpe", c.rpe); put("notes", c.notes)
                })
            }
        }
    }

    private fun quickLog() {
        val n = name()
        emit("quickLog", args {
            put("name", if (chance(0.2)) pick(listOf("Plank", "Pistol squat", "Push-up", "Pull-up", "Side plank", "Handstand press")) else n)
            put("sets", if (chance(0.1)) pick(listOf(0, 11, -1)) else between(1, 10))
            put("reps", if (chance(0.1)) pick(listOf(0, 101, 600, 601)) else between(1, 60))
            put("weight", if (chance(0.5)) JsonNull else JsonPrimitive(weight(null)))
            if (chance(0.3)) put("right", between(0, 30))
        })
    }

    private fun bodyWeight() {
        val ids = st.bodyWeights.keys.toList()
        when (between(0, 5)) {
            0, 1, 2 -> {
                val back = if (chance(0.3)) now().minusDays(between(1, 30).toLong()).minusHours(between(0, 12).toLong()) else now()
                emit("logBodyWeight", args {
                    put("id", JsonNull)
                    put("at", ts(back))
                    put("lb", if (chance(0.1)) pick(listOf(49.94, 49.95, 49.96, 1000.04, 1000.05, 0.0, -180.0, 1e300)) else between(1000, 3000) / 10.0 + pick(listOf(0.0, 0.04, 0.05, 0.06, 0.349999)))
                })
            }
            3 -> if (ids.isNotEmpty()) {
                val w = st.bodyWeights.getValue(pick(ids))
                emit("logBodyWeight", args {
                    put("id", w.id)
                    put("at", ts(if (chance(0.5)) w.at else w.at.plusMinutes(between(-90, 90).toLong())))
                    put("lb", if (chance(0.3)) w.lb else w.lb + between(-30, 30) / 10.0)
                })
            }
            4 -> emit(if (chance(0.5)) "clearBodyWeight" else "delete", args { put("kind", "weighIn"); put("id", if (ids.isEmpty() || chance(0.1)) "w0" else pick(ids)) })
            else -> {}
        }
        if (chance(0.4)) emit("undo")
    }

    private fun cardio() {
        val ids = st.cardio.keys.toList()
        when (between(0, 9)) {
            in 0..3 -> emit("startCardio", args { put("activity", activityArg()) })
            in 4..6 -> emit("logCardio", JsonObject(cardioArgs(now().minusMinutes(between(-30, 3000).toLong())) + mapOf("id" to JsonNull, "activity" to activityArg())))
            7 -> if (ids.isNotEmpty()) {
                val c = st.cardio.getValue(pick(ids))
                val unchanged = chance(0.3)
                emit("logCardio", JsonObject(
                    (if (unchanged) args {
                        put("durationSec", c.durationSec)
                        put("distanceM", c.distanceM)
                        put("rpe", c.rpe)
                        put("notes", c.notes)
                        put("startedAt", ts(c.startedAt))
                    } else cardioArgs(c.startedAt.plusMinutes(between(-60, 60).toLong()))) + mapOf(
                        "id" to JsonPrimitive(c.id),
                        "activity" to buildJsonObject { put("id", c.activity); put("name", c.name) },
                    ),
                ))
            }
            8 -> {
                emit("delete", args { put("kind", "cardio"); put("id", if (ids.isEmpty() || chance(0.1)) "c0" else pick(ids)) })
                if (chance(0.5)) emit("undo")
            }
            else -> emit("clearCardio", args { put("id", if (ids.isEmpty()) "c0" else pick(ids)) })
        }
    }

    private fun program() {
        val p = st.program
        when (between(0, 9)) {
            0, 1 -> emit("chooseProgram", args { put("id", if (chance(0.2)) st.programId else pick(Programs.all.map { it.id } + st.customPrograms.keys)) })
            2 -> emit("setIncrements", if (chance(0.3)) args { put("upper", st.increments.upperStep); put("lower", st.increments.lowerStep); put("bump", st.increments.cycleBump) }
            else args { put("upper", pick(listOf(0, 2, 5, 10))); put("lower", pick(listOf(5, 10, 20))); put("bump", pick(listOf(0, 5, 10, -5))) })
            3, 4, 5 -> emit("addExercise", args { put("day", pick(p.days).id); put("name", name()) })
            6, 7 -> {
                val d = pick(p.days)
                val list = Commands.dayList(st, p, d)
                emit("removeExercise", args { put("day", d.id); put("id", if (list.isEmpty() || chance(0.1)) "squat" else pick(list)) })
            }
            8 -> emit("dayList", args { put("program", pick(Programs.all.map { it.id } + st.customPrograms.keys)); put("day", pick(listOf("A1", "push_a", "chest", "a", "upper_a", "nope"))) })
            else -> {
                val list = st.exercises(p.days.first())
                if (list.isNotEmpty()) {
                    val i = r.nextInt(list.size)
                    emit("editWeight", args { put("ex", JsonObject(Scripts.ex(list[i]))); put("weight", weight(list[i].weight)) })
                }
            }
        }
    }

    private fun split() {
        val splits = st.customPrograms.values.toList()
        if (splits.isEmpty() || chance(0.15)) {
            emit("copySplit", args { put("from", pick(Programs.all.map { it.id } + st.customPrograms.keys + listOf("nope"))); put("name", if (chance(0.5)) "My " + pick(Programs.all).name.lowercase() else title()) })
            return
        }
        val p = pick(splits)
        val d = pick(p.days)
        val exIds = d.slots.map { it.ex }
        when (between(0, 12)) {
            0 -> emit("renameSplit", args { put("id", p.id); put("name", if (chance(0.3)) p.name else title()) })
            1 -> emit("addDay", args { put("id", if (chance(0.1)) "nope" else p.id); put("title", if (chance(0.15)) "  " else title()) })
            2 -> emit("renameDay", args { put("id", p.id); put("day", d.id); put("title", if (chance(0.3)) d.title else title()) })
            3 -> emit("removeDay", args { put("id", p.id); put("day", if (chance(0.1)) "nope" else d.id) })
            4 -> emit("moveDay", args { put("id", p.id); put("from", between(-1, p.days.size)); put("to", between(-1, p.days.size)) })
            5, 6 -> emit("addSplitExercise", args { put("id", p.id); put("day", d.id); put("name", name()) })
            7 -> emit("removeSplitExercise", args { put("id", p.id); put("day", d.id); put("ex", if (exIds.isEmpty() || chance(0.2)) "nope" else pick(exIds)) })
            8 -> emit("moveSplitExercise", args { put("id", p.id); put("day", d.id); put("from", between(-1, exIds.size)); put("to", between(-1, exIds.size)) })
            9, 10 -> emit("setWave", args {
                put("id", p.id)
                put("day", d.id)
                put("ex", if (exIds.isEmpty()) "squat" else pick(exIds))
                put("wave", Scripts.wave(if (chance(0.2)) d.slots.firstOrNull()?.wave ?: Wave.DEFAULT else wave()))
            })
            11 -> emit("setAll", args { put("id", p.id); put("wave", Scripts.wave(wave())) })
            else -> {
                emit("deleteSplit", args { put("id", if (chance(0.1)) "nope" else p.id) })
            }
        }
        if (chance(0.3)) emit("chooseProgram", args { put("id", p.id) })
    }

    private fun stretch() {
        val routines = st.customStretches.values.toList()
        if (routines.isEmpty() || chance(0.2)) {
            emit("newStretchRoutine", args {
                put("name", if (chance(0.3)) pick(listOf("Evening", "Desk reset", "Morning flow")) else title())
                put("moves", buildJsonArray {
                    if (chance(0.5)) pick(StretchRoutines.popular).moves.forEach { m ->
                        add(buildJsonObject { put("move", m.id); put("holdSec", if (chance(0.1)) pick(listOf(1, 4, 5, 300)) else m.holdSec) })
                    }
                })
            })
            return
        }
        val rt = pick(routines)
        val n = rt.moves.size
        when (between(0, 7)) {
            0 -> emit("renameStretchRoutine", args { put("id", rt.id); put("name", if (chance(0.3)) rt.name else title()) })
            1, 2 -> emit("addStretchMove", args { put("id", rt.id); put("move", if (chance(0.1)) "not_a_move" else pick(StretchMoves.ALL).id) })
            3 -> emit("removeStretchMove", args { put("id", rt.id); put("index", between(-1, n)) })
            4 -> emit("moveStretchMove", args { put("id", rt.id); put("from", between(-1, n)); put("to", between(-1, n)) })
            5, 6 -> emit("setStretchHold", args { put("id", rt.id); put("index", between(-1, n)); put("sec", if (chance(0.2)) pick(listOf(0, 4, 5, 300, 301)) else 5 * between(1, 60)) })
            else -> emit("deleteStretchRoutine", args { put("id", if (chance(0.3)) "nope" else rt.id) })
        }
    }

    private fun history() {
        val sessions = st.sessions
        val roll = between(0, 9)
        when {
            roll < 3 && sessions.isNotEmpty() -> {
                val s = pick(sessions)
                emit("editSession", args {
                    put("id", if (chance(0.05)) "s0" else s.id)
                    put("durationSec", when (between(0, 4)) {
                        0 -> s.durationSec
                        1 -> pick(listOf(0L, 59L, 60L, 86_400L, 86_401L))
                        else -> between(600, 7200).toLong()
                    })
                    when (between(0, 3)) {
                        0 -> put("startedAt", ts(s.startedAt.withOffsetSameInstant(java.time.ZoneOffset.ofHours(between(-12, 14)))))
                        1 -> put("startedAt", ts(s.startedAt.minusMinutes(between(1, 120).toLong())))
                        else -> {}
                    }
                })
            }
            roll < 6 -> {
                val ids = sessions.map { it.id } + st.oneOffs.keys
                emit("delete", args { put("kind", "workout"); put("id", if (ids.isEmpty() || chance(0.1)) "s0" else pick(ids)) })
            }
            roll < 9 -> {
                val all = sessions + st.oneOffs.values
                if (all.isEmpty()) return
                val s = pick(all)
                val set = s.sets.firstOrNull()
                emit("delete", args { put("kind", "exercise"); put("id", s.id); put("exercise", set?.exercise ?: "squat"); put("tier", set?.tier ?: "t1") })
            }
            else -> if (sessions.isNotEmpty()) emit("lastTop", args { put("exercise", pick(pick(sessions).sets).exercise) })
        }
    }

    private fun raw() {
        val t = now()
        val e: Event = when (between(0, 7)) {
            0, 1 -> ExerciseMeta(anyId(), bodyweightFactor = pick(listOf(1.0, 0.65, 0.5, 0.95, 0.1 + 0.2)), parent = if (chance(0.3)) pick(listOf("assisted_pull_up", "pull_up", "bench")) else null, parentRatio = if (chance(0.3)) 0.7 else null)
            2 -> WaterLogged("wt${t.toEpochSecond()}", ts(t), pick(listOf(250, 350, 500, 1)))
            3 -> WaterCleared(st.water.keys.toList().let { if (it.isEmpty()) "wt0" else pick(it) })
            4 -> StretchLogged("st${t.toEpochSecond()}", ts(t), pick(StretchRoutines.IDS.toList() + st.customStretches.keys + "gone_routine"), between(60, 1200).toLong(), listOf("hips_pigeon", "lats_childs_pose").take(between(0, 2)))
            5 -> StretchCleared(st.stretches.keys.toList().let { if (it.isEmpty()) "st0" else pick(it) })
            6 -> FoodEstimate("20261201T123000-0800.jpg", pick(UNICODE + CUSTOM), 400, 650, chance(0.5))
            else -> FoodEstimate("20261205T153000-0800.scan", "Greek yogurt", 225, 225, true, "0012345678905", if (chance(0.5)) "Plain Dairy" else null, pick(listOf(0.5, 1.0, 1.5, 2.25)))
        }
        emit("event", args { put("event", Scripts.body(e)) })
    }

    private fun query() {
        val p = st.program
        val list = st.exercises(p.days.first())
        val ex = if (list.isEmpty()) null else list[r.nextInt(list.size)]
        when (between(0, 6)) {
            0 -> emit("missingWeight")
            1 -> emit("upcoming", args { put("n", between(1, 3)) })
            2 -> emit("suggestWeight", args { put("exercise", anyId()); put("reps", pick(listOf(1, 5, 8, 12, 20))) })
            3 -> emit("recentActivities", args { put("n", between(0, 6)) })
            4 -> if (ex != null) emit("estimate", args { put("ex", Scripts.ex(ex)); if (chance(0.5)) put("plates", platesArg()) })
            5 -> emit("restSec", args { put("tier", pick(Tier.entries).id); put("reps", between(1, 20)); put("rest", restArg()) })
            else -> emit("lastTop", args { put("exercise", anyId()) })
        }
    }

    companion object {
        val QUERIES = setOf("missingWeight", "restSec", "setWeight", "reps", "pendingFiveRm", "lastTop", "topDurationSec", "suggestWeight", "upcoming", "dayList", "estimate", "recentActivities")
        val ZONES = listOf(
            "America/Los_Angeles", "Europe/London", "Australia/Sydney", "Asia/Kolkata", "Pacific/Chatham", "America/St_Johns", "UTC",
            "Pacific/Kiritimati", "America/Sao_Paulo", "Europe/Berlin", "Asia/Tokyo", "Pacific/Pago_Pago", "Asia/Kathmandu", "America/New_York",
        )
        val CUSTOM = listOf(
            "Cable kickback", "Cable-kickback", "Landmine press", "Zercher squat", "Sissy squat", "Assisted pull-up", "Assisted dip",
            "Weighted pull-up", "Copenhagen plank", "Bench press", "bench press", "123", "Push ups", "Dips",
        )
        val MERGEABLE = listOf("Pull ups", "DB curl", "incl", "Shrugs", "Bulgarian split squats", "Skull crushers", "Lunges", "Wall sits", "Side planks", "Hip thrusts")
        val UNICODE = listOf(
            "Übungsbank Drücken", "übungsbank drücken", "Жим лёжа", "ЖИМ ЛЁЖА",
            "Ελληνική κωπηλασία", "ΕΛΛΗΝΙΚΉ ΚΩΠΗΛΑΣΊΑ",
            "İnce sıra", "ince sıra", "INCE SIRA", "Kelvin curl", "Kelvin curl", "ﬁnisher", "FInisher",
            "スクワット", "深蹲", "💪 Curls", "Curl 🏋️‍♀️", "Deseret 𐐀", "deseret 𐐨",
            "Café curl", "Café curl", "straße row", "STRASSE ROW", "Straẞe row", "σοφία", "ΣΟΦΙΑΣ",
        )
        val EDGE = listOf(
            "", "   ", "\t\n", "!!!", "Tab\tsquat", "Line\nbreak", "\u0001ctrl", "Quote \"press\"", "Back\\slash", "\u007fdel", "nbsp row",
            "sep line", "  trailing  ", "a", "_", "--", "Bench\r\npress",
        )
        val NOTES = listOf(
            "Pickup at the Y", "", "   ", "Felt great 💪", "Line one\nline two", "Quote \" and backslash \\", "n".repeat(250),
            " padded ", "Tab\there", "Ctrl \u0002 char",
        )
    }
}
