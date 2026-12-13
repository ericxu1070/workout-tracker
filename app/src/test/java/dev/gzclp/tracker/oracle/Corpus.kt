package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.Activity
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Increments
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Scheme
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.food.FoodLog
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.CardioCleared
import dev.gzclp.tracker.log.CardioLogged
import dev.gzclp.tracker.log.CardioStart
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Deletion
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.Exercise
import dev.gzclp.tracker.log.ExerciseMeta
import dev.gzclp.tracker.log.ExerciseDefine
import dev.gzclp.tracker.log.ExerciseRemap
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.ProgramDefine
import dev.gzclp.tracker.log.ProgramStart
import dev.gzclp.tracker.log.ProgressionEvent
import dev.gzclp.tracker.log.SessionDiscard
import dev.gzclp.tracker.log.SessionEdit
import dev.gzclp.tracker.log.SessionEnd
import dev.gzclp.tracker.log.SessionStart
import dev.gzclp.tracker.log.SetCleared
import dev.gzclp.tracker.log.SetKey
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.SplitDay
import dev.gzclp.tracker.log.SplitSlot
import dev.gzclp.tracker.log.StretchCleared
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.log.StretchRoutineDefine
import dev.gzclp.tracker.log.StretchRoutineMove
import dev.gzclp.tracker.log.WaterLog
import dev.gzclp.tracker.log.isCalisthenics
import dev.gzclp.tracker.log.mondayOf
import dev.gzclp.tracker.log.snapshotBodyweight
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.stretch.StretchRoutines
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneOffset
import kotlin.random.Random

/** One generated log: its bytes, and the hazards (oracle/README.md, "Running") it holds. */
class GeneratedLog(val bytes: ByteArray, val hazards: Set<String>)

/**
 * Seeded synthetic logs for the oracle; log [log] (seed, index) is always the same bytes. A simulated user writes each log through
 * [Commands], so its lines are the app's own, and hand-built lines add the shapes the app no longer writes and lines it never
 * writes. Log `index` is built around hazard `HAZARDS[index % HAZARDS.size]`, and holds others at random.
 */
object Corpus {
    val TODAY: LocalDate = LocalDate.of(2030, 3, 15)

    val FILE_HAZARDS = listOf(
        "empty", "blank_only", "garbage_only", "no_final_newline", "truncated_last_line", "crlf_all", "crlf_some", "lone_cr", "bom",
        "blank_lines", "concatenated", "fold_throws",
    )
    val DECODE_HAZARDS = listOf(
        "unknown_type", "unknown_field", "wrong_v", "missing_field", "wrong_json_type", "null_required", "number_as_string", "float_for_int",
        "huge_number", "duplicate_key", "seq_odd", "ts_edge", "whitespace_json", "escapes", "case_key", "trailing_garbage", "truncated_json",
        "non_ascii",
    )
    val LINE_HAZARDS = listOf(
        "not_object", "v1_line", "optional_absent", "quick_session", "open_session", "no_mode", "counts_false", "top_in_program",
        "hold_without_seconds", "one_sided_without_sides", "old_end_no_sets", "clock_back", "same_ts_burst", "same_instant_offsets",
        "offset_travel", "undo_earlier_ts", "undo_after_clear", "late_clear", "delete_exercise_after_progression", "session_never_ended",
        "two_sessions_open", "discarded_session", "discard_last", "stray_after_discard", "discard_not_active", "split_removed_in_use",
        "split_edited_in_use", "remap_chain", "remap_merge", "odd_program_start", "invalid_split", "odd_stretch_routine", "cardio_left_open",
        "cardio_while_lifting", "distance_overflow", "top_sets_overflow", "huge_duration", "streak_run", "streak_broken", "weigh_in_ties",
        "invalid_utf8",
    )
    val HAZARDS: List<String> = FILE_HAZARDS + DECODE_HAZARDS + LINE_HAZARDS

    fun log(seed: Long, index: Int): GeneratedLog {
        val r = Random(seed * 1_000_003L + index)
        val forced = HAZARDS[index % HAZARDS.size]
        val hz = sortedSetOf<String>()
        val lines: List<ByteArray> = when (forced) {
            "empty" -> return GeneratedLog(ByteArray(0), setOf(forced))
            "blank_only" -> List(r.nextInt(1, 6)) { BLANKS.random(r).toByteArray() }.also { hz += forced }
            "garbage_only" -> List(r.nextInt(1, 8)) { GARBAGE.random(r).toByteArray() }.also { hz += forced }
            else -> {
                val long = index % 1000 == 500
                val sim = Sim(r, forced, hz, long)
                var first = sim.run()
                if (forced == "fold_throws" && index / HAZARDS.size % 2 == 0) {
                    hz += forced
                    first = first + sim.poison()
                }
                if (forced == "concatenated" || r.nextDouble() < 0.01) {
                    hz += "concatenated"
                    first + Sim(r, forced, hz, false).run()
                } else first
            }
        }
        return GeneratedLog(assemble(lines, r, forced, hz), hz)
    }

    private val BLANKS = listOf(
        "", " ", "\t", "  \t ", "\u000b", "\u000c", "\u001c", "\u001f", "\u0085", "\u00a0", "\u1680", "\u2007", "\u2028", "\u2029", "\u202f",
        "\u3000", "\ufeff", "\u200b",
    )

    private val GARBAGE = listOf(
        "[]", "null", "42", "\"string\"", "{", "}", "{}", "garbage", "{\"v\":2", "{\"v\":2,\"seq\":1}", "{'v':2}", "NaN", "{\"v\":2,\"seq\":1,\"ts\":null}",
        "<html>", "\u0000", "{\"v\":2,\"seq\":1,\"ts\":\"2026-11-10T18:42:05-08:00\",\"type\":\"water\"", "{\"v\":2}{\"v\":2}", "true",
        "{\"type\":\"water\",\"id\":\"w\",\"at\":\"x\",\"ml\":1}", "\u00e9\u00e8", "\ud83d\udcaa",
    )

    private fun assemble(lines: List<ByteArray>, r: Random, forced: String, hz: MutableSet<String>): ByteArray {
        fun has(h: String, p: Double) = (forced == h || r.nextDouble() < p).also { if (it) hz += h }
        val crlfAll = has("crlf_all", 0.02)
        val crlfSome = !crlfAll && has("crlf_some", 0.02)
        val blanks = has("blank_lines", 0.04)
        val loneCr = lines.size > 1 && has("lone_cr", 0.01)
        val out = java.io.ByteArrayOutputStream()
        if (has("bom", 0.01)) out.write(byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()))
        val loneAt = if (loneCr) r.nextInt(lines.size) else -1
        lines.forEachIndexed { i, b ->
            if (blanks && r.nextDouble() < 0.05) out.write((BLANKS.random(r) + if (crlfAll) "\r\n" else "\n").toByteArray())
            out.write(b)
            out.write(
                when {
                    i == loneAt -> "\r"
                    crlfAll || (crlfSome && r.nextDouble() < 0.3) -> "\r\n"
                    else -> "\n"
                }.toByteArray(),
            )
        }
        val bytes = out.toByteArray()
        if (bytes.isEmpty()) return bytes
        return when {
            has("truncated_last_line", 0.02) -> {
                var start = bytes.size - 1
                while (start > 0 && bytes[start - 1] != '\n'.code.toByte()) start--
                bytes.copyOf(start + r.nextInt(0, maxOf(1, bytes.size - 1 - start)))
            }
            has("no_final_newline", 0.02) -> bytes.copyOf(bytes.size - if (crlfAll && bytes.size > 1) 2 else 1)
            else -> bytes
        }
    }
}

private val TIME_KEYS = setOf("at", "started_at")
private val PARSED_TIME_TYPES = setOf("\"body_weight\"", "\"cardio\"", "\"session_end\"", "\"session_edit\"")
private val OFFSETS = listOf("-08:00", "-07:00", "-05:00", "Z", "+01:00", "+05:30", "+05:45", "+09:00", "+13:00", "+14:00", "-12:00", "-09:30").map { ZoneOffset.of(it) }
private val NAMES = listOf(
    "Cable kickback", "Pull ups", "DB curls", "Band pull-apart", "Sissy squat", "Landmine press", "\u00dcberzug", "\u8155\u7acb\u3066\u4f0f\u305b",
    "Zercher squat \ud83d\udcaa", "Hip thrust machine", "Seated leg curls", "plank", "PUSH-UP", "Bench press", "  Face   pull ", "Weighted dips",
    "Assisted band pull up", "Copenhagen plank", "Reverse hyper", "incl", "Knee pushups", "Wrist curl", "Cable crunches", "Nordics",
)
private val QUICK_MOVES = listOf(
    "push_up", "pull_up", "plank", "side_plank", "pistol_squat", "bulgarian_split_squat", "dip", "assisted_pull_up", "weighted_dip", "handstand_press",
    "squat", "bench", "dumbbell_curl", "wall_sit", "single_arm_dumbbell_curl", "l_sit",
)
private val LABELS = listOf("Chicken rice bowl", "Caf\u00e9 au lait", "\u30e9\u30fc\u30e1\u30f3", "Salad \"big\"", "Toast\\jam", "Oats", "Meal", "Pho \ud83c\udf5c")
private val NOTES = listOf("Pickup at the Y", "Tempo \u00e0 5:00/km", "  windy  ", "\u5c71\u767b\u308a", "Felt \"great\"", "a\\b", "")
private val SPLIT_NAMES = listOf("My PPL", "Upper/Lower 2", "Torso & limbs", "Sprint split \u26a1", "Split", "\u00c9t\u00e9")
private val ROUTINE_NAMES = listOf("Evening", "Morning flow 2", "\u00c9tirements", "\ud83e\uddd8 Wind down", "Hips")
private val CUSTOM_ACTIVITIES = listOf(Activity("spikeball", "Spikeball"), Activity("canoe_polo", "Canoe polo \u26f5"), Activity("kendo", "\u5263\u9053"))
private val NON_ASCII = listOf("\"\u00dcberzug\"", "\"\u8155\u7acb\u3066\"", "\"\ud83d\udcaa\"", "\"\\u00e9t\\u00e9\"", "\"\\ud800\"", "\"a\\u0000b\"", "\"\u05e9\u05dc\u05d5\u05dd\"", "\"e\u0301\"")
private val MUTATIONS = Corpus.DECODE_HAZARDS
private val HUGE = listOf("2147483647", "2147483648", "-2147483648", "-2147483649", "9223372036854775807", "9223372036854775808", "1e309", "-1", "0")

private class Sim(private val r: Random, private val forced: String, private val hz: MutableSet<String>, private val long: Boolean) {
    private val out = ArrayList<ByteArray>()
    private val entries = ArrayList<Entry>()
    private val recent = ArrayDeque<String>()
    private var state = AppState()
    private var offset: ZoneOffset = OFFSETS.random(r)
    private var now: OffsetDateTime = OffsetDateTime.of(2026, 1, 1, 8, 0, 0, 0, offset)
    private val restTargets: Map<Tier, Int> = Tier.entries.associateWith { if (r.nextDouble() < 0.2) r.nextInt(30, 300) else it.defaultRestSec }
    private val end: LocalDate
    private val start: LocalDate
    private val pWorkout = if (long) 0.85 else r.nextDouble(0.05, 0.8)
    private val pWeigh = if (long) 0.8 else r.nextDouble()
    private val pWater = if (long) 0.8 else r.nextDouble()
    private val pFood = if (long) 0.7 else r.nextDouble()
    private val pCardio = r.nextDouble(0.0, 0.4)
    private val pStretch = r.nextDouble(0.0, 0.4)
    private val pOneOff = r.nextDouble(0.0, 0.3)
    private val pSettings = r.nextDouble(0.0, 0.15)
    private val pHistory = if (long) 0.01 else r.nextDouble(0.0, 0.15)
    private val pHazard = if (long) 0.01 else r.nextDouble(0.0, 0.08)
    private val pOld = if (r.nextDouble() < 0.3) r.nextDouble(0.1, 0.6) else 0.0
    private val pTop = r.nextDouble(0.0, 0.3)
    private val pTravel = if (r.nextDouble() < 0.2) 0.05 else 0.0
    private val budget = if (long) Int.MAX_VALUE else 8000

    init {
        val habits = forced == "streak_run" || forced == "streak_broken"
        end = when {
            long || habits -> LocalDate.of(2030, 3, 14)
            r.nextDouble() < 0.55 -> LocalDate.of(2030, 3, 14)
            r.nextDouble() < 0.4 -> LocalDate.of(2030, 3, r.nextInt(1, 14))
            else -> LocalDate.of(2026, 1, 1).plusDays(r.nextLong(0, 1519))
        }
        val days = when {
            long -> r.nextLong(4200, 4600)
            habits -> r.nextLong(20, 60)
            else -> when (r.nextInt(20)) {
                in 0..6 -> r.nextLong(1, 15)
                in 7..14 -> r.nextLong(15, 61)
                in 15..18 -> r.nextLong(61, 201)
                else -> r.nextLong(201, 501)
            }
        }
        start = end.minusDays(days - 1)
    }

    private fun chance(p: Double) = r.nextDouble() < p
    private fun has(h: String, p: Double) = (forced == h || chance(p))
    private fun fired(h: String) { hz += h }
    private fun <T> pick(xs: List<T>): T = xs[r.nextInt(xs.size)]
    private fun ts(t: OffsetDateTime) = LogCodec.TS.format(t)
    private fun tick(minSec: Long, maxSec: Long) {
        now = minOf(now.plusSeconds(r.nextLong(minSec, maxSec + 1)), now.toLocalDate().atTime(23, 59, 59).atOffset(now.offset))
    }

    private fun ok(t: OffsetDateTime) = t.toLocalDate().isBefore(Corpus.TODAY)
    private fun elsewhere(t: OffsetDateTime) = t.withOffsetSameInstant(pick(OFFSETS)).takeIf(::ok) ?: t

    fun run(): List<ByteArray> {
        now = start.atTime(7, r.nextInt(60), r.nextInt(60)).atOffset(offset)
        if (forced == "odd_program_start" || chance(0.03)) oddProgramStart() else setup()
        var d = start
        while (!d.isAfter(end) && out.size < budget) {
            day(d)
            d = d.plusDays(1)
        }
        now = end.atTime(18, r.nextInt(60), r.nextInt(60)).atOffset(offset)
        act { finale() }
        return out
    }

    private fun emit(events: List<Event>, at: OffsetDateTime = now): List<Entry> {
        if (events.isEmpty()) return emptyList()
        var seq = state.lastSeq
        val es = events.map { Entry(++seq, at, it) }
        for (e in es) {
            val line = LogCodec.encode(e)
            out += line.toByteArray()
            recent.addLast(line)
            if (recent.size > 64) recent.removeFirst()
        }
        absorb(es)
        return es
    }

    private fun emit1(e: Event, at: OffsetDateTime = now) = emit(listOf(e), at)

    private fun absorb(es: List<Entry>) {
        val before = state
        entries += es
        val refold = es.any { e -> e.event is ExerciseRemap || e.event.let { it is SetCleared && it.sessionId != before.active?.id } }
        state = if (refold) AppState.fold(entries) else es.fold(before) { s, e -> s.apply(e) }
    }

    private fun raw(bytes: ByteArray) {
        out += bytes
        LogCodec.decode(String(bytes, Charsets.UTF_8))?.let { absorb(listOf(it)) }
    }

    private fun raw(line: String) = raw(line.toByteArray())

    private fun act(block: () -> Unit) {
        try {
            block()
        } catch (e: RuntimeException) {
            hz += "app_threw"
        }
    }

    private fun fields(line: String): MutableList<Pair<String, String>> =
        Json.parseToJsonElement(line).jsonObject.entries.mapTo(ArrayList()) { it.key to it.value.toString() }

    private fun join(fs: List<Pair<String, String>>, sep: String = ",", colon: String = ":"): String =
        fs.joinToString(sep, "{", "}") { (k, v) -> "\"$k\"$colon$v" }

    private fun encodeEdited(e: Event, at: OffsetDateTime = now, edit: (MutableList<Pair<String, String>>) -> Unit): String {
        val fs = fields(LogCodec.encode(Entry(state.lastSeq + 1, at, e)))
        edit(fs)
        return join(fs)
    }

    private fun setup() {
        val rm = Lift.entries.associateWith { r.nextInt(8, 60) * 5 }
        emit(Commands.setup(rm, if (chance(0.5)) Programs.GZCLP else pick(Programs.all).id))
        if (chance(0.3)) emit(Commands.setIncrements(state, Increments(r.nextInt(0, 4) * 5, r.nextInt(1, 5) * 5, r.nextInt(0, 3) * 5)))
    }

    private fun oddProgramStart() {
        fired("odd_program_start")
        when (r.nextInt(4)) {
            0 -> emit(Commands.setup(Lift.entries.take(r.nextInt(0, 4)).associateWith { r.nextInt(8, 60) * 5 }, Programs.GZCLP))
            1 -> emit(Commands.setup(Lift.entries.associateWith { r.nextInt(8, 60) * 5 }, "no_such_program"))
            2 -> {
                setup()
                tick(60, 600)
                emit1(ProgramStart(mapOf("squat" to 300, "bench" to 200), pick(Programs.all).id))
            }
            else -> {
                emit1(ProgramStart(emptyMap(), Programs.GZCLP))
                setup()
            }
        }
    }

    private fun day(d: LocalDate) {
        if (pTravel > 0 && chance(pTravel) || (forced == "offset_travel" && d == start.plusDays(1))) {
            val o = pick(OFFSETS)
            if (o != offset) fired("offset_travel")
            offset = o
        }
        now = d.atTime(6 + r.nextInt(3), r.nextInt(60), r.nextInt(60)).atOffset(offset)
        val habits = (forced == "streak_run" || (forced == "streak_broken" && d != end)) && !d.isBefore(end.minusDays(14))
        val steps = buildList<() -> Unit> {
            add { emit(Commands.merge(state)) }
            if (habits || chance(pWeigh)) add(::weighIn)
            val dry = forced == "streak_broken" && d == end
            repeat(if (dry) 0 else if (habits) 1 + r.nextInt(3) else if (chance(pWater)) r.nextInt(1, 6) else 0) { add(::water) }
            if (habits || chance(pFood)) add(::food)
            if (chance(pWorkout)) add(::workoutOfTheDay)
            if (chance(pOneOff)) add(::oneOff)
            if (chance(pCardio)) add(::cardio)
            if (chance(pStretch)) add(::stretch)
            if (chance(pSettings)) add(::settings)
            if (chance(pHistory)) add(::history)
            if (chance(pHazard)) add { hazard(pick(RANDOM_HAZARDS)) }
        }
        if (habits) {
            fired(forced)
        }
        for (step in steps) {
            if (now.toLocalDate() != d || now.hour >= 20) break
            act(step)
            tick(60, 2400)
        }
    }

    private fun weighIn() {
        val lb = r.nextInt(1200, 2600) / 10.0
        val at = if (chance(0.15)) now.minusDays(r.nextLong(1, 4)) else now
        val es = emit(Commands.logBodyWeight(state, null, at, lb))
        val id = (es.firstOrNull()?.event as? BodyWeightLogged)?.entryId ?: return
        when {
            chance(0.05) -> emit(Commands.logBodyWeight(state, id, at, lb + r.nextInt(-20, 20) / 10.0))
            chance(0.03) -> emit(Commands.undoBodyWeight(state, id, null))
            has("weigh_in_ties", 0.02) -> {
                fired("weigh_in_ties")
                emit(Commands.logBodyWeight(state, null, at, lb + 1.0).ifEmpty { listOf(BodyWeightLogged("w_tie", ts(at), lb + 1.0)) }, at)
            }
        }
    }

    private fun water() {
        val at = if (chance(0.1)) now.minusDays(1) else now
        emit(WaterLog.logWater(state, if (chance(0.03)) r.nextInt(-100, 1) else r.nextInt(50, 1000), at))
        if (chance(0.03)) state.water.keys.lastOrNull()?.let { emit(WaterLog.clearWater(if (chance(0.2)) "wt_none" else it)) }
    }

    private fun food() {
        if (chance(0.25)) {
            val kcal = r.nextInt(50, 900)
            val brand = if (chance(0.6)) "Brand \u00e9" else null
            val meal = FoodLog.scanName(now)
            emit1(FoodEstimate(meal, pick(LABELS), kcal, kcal, true, r.nextLong(1_000_000_000_000L, 9_999_999_999_999L).toString(), brand, r.nextInt(1, 7) / 2.0))
            if (chance(0.1)) emit1(FoodEstimate(meal, pick(LABELS), kcal, kcal, false, "000", brand, 1.0))
            return
        }
        val photos = if (chance(0.2)) r.nextInt(2, 4) else 1
        for (i in 1..photos) {
            val low = r.nextInt(100, 900)
            emit1(FoodEstimate(FoodLog.name(now, i), pick(LABELS), low, low + r.nextInt(0, 400), chance(0.85)))
        }
        if (chance(0.05)) emit1(FoodEstimate(FoodLog.name(now, 1), "Edited", 10, 20, true))
    }

    private fun weightFor(ex: Exercise): Int = when {
        chance(0.03) -> 0
        isCalisthenics(ex.id) -> r.nextInt(0, 5) * 5
        else -> r.nextInt(4, 60) * 5
    }

    private fun ensureWeights() {
        repeat(40) {
            val ex = Commands.missingWeight(state) ?: return
            emit(Commands.startingWeight(state, ex, weightFor(ex)))
        }
    }

    private fun repsFor(ex: Exercise): Int {
        val target = ex.scheme.reps
        return when {
            chance(0.05) -> 0
            ex.scheme.amrap && chance(0.3) -> target + r.nextInt(0, 15)
            chance(0.7) -> target + r.nextInt(0, 2)
            else -> maxOf(0, target - r.nextInt(1, 4))
        }
    }

    private fun logSet(ex: Exercise, i: Int, at: OffsetDateTime = now, sets: Int? = null): List<Entry> {
        val base = Commands.setWeight(state, ex, i) ?: weightFor(ex)
        val weight = if (chance(0.2)) base + r.nextInt(-2, 3) * 5 else base
        val rpe = if (chance(0.25)) r.nextInt(1, 23) / 2.0 else null
        val reps = repsFor(ex)
        val right = if (ex.id in Catalog.oneSided && chance(0.8)) maxOf(0, reps + r.nextInt(-2, 3)) else null
        return emit(Commands.logSet(state, ex, i, reps, weight, at, restTargets, rpe, sets = sets, right = right), at)
    }

    private fun workoutOfTheDay() {
        if (state.active != null) return
        val roll = r.nextDouble()
        when {
            pOld > 0 && roll < pOld * 0.3 -> oldQuick()
            pOld > 0 && roll < pOld * 0.6 -> oldOpen()
            pOld > 0 && roll < pOld * 0.8 -> programWorkout(mode = if (chance(0.5)) "none" else "counts_false")
            roll < pOld + pTop -> topWorkout()
            else -> programWorkout()
        }
    }

    private fun startSession(mode: String) {
        when (mode) {
            "none" -> {
                if (Commands.start(state, now).isEmpty()) return
                fired("no_mode")
                raw(encodeEdited(SessionStart("s" + now.toEpochSecond(), state.programId, state.nextDay.id)) { fs -> fs.removeAll { it.first == "mode" || it.first == "counts" } })
            }
            "counts_false" -> {
                if (Commands.start(state, now).isEmpty()) return
                fired("counts_false")
                emit1(SessionStart("s" + now.toEpochSecond(), state.programId, state.nextDay.id, "program", false))
            }
            else -> emit(Commands.start(state, now))
        }
    }

    private fun programWorkout(mode: String = "program", leaveOpen: Boolean = false) {
        ensureWeights()
        startSession(mode)
        val a = state.active ?: return
        val exercises = state.sessionExercises()
        val skipAll = chance(0.04)
        for ((slot, first) in exercises.withIndex()) {
            var ex = first
            if (skipAll || chance(0.08)) continue
            if (chance(0.06)) {
                emit(Commands.swap(state, ex, if (chance(0.5)) pick(NAMES) else pick(Catalog.all).name))
                ex = state.sessionExercises().getOrNull(slot) ?: ex
                if (ex.swappedFrom != null && chance(0.2)) {
                    emit(Commands.swap(state, ex, state.name(ex.swappedFrom!!)))
                    ex = state.sessionExercises().getOrNull(slot) ?: ex
                }
            }
            if (chance(0.03)) emit(Commands.editWeight(state, ex, weightFor(ex)))
            val burst = has("same_ts_burst", 0.03)
            for (i in 1..ex.scheme.sets) {
                if (chance(0.06)) continue
                if (!burst) tick(20, 300)
                logSet(ex, i)
                if (burst) fired("same_ts_burst")
                if (chance(0.06)) {
                    tick(5, 60)
                    logSet(ex, i)
                }
                if (has("same_instant_offsets", 0.01) && i < ex.scheme.sets) {
                    fired("same_instant_offsets")
                    logSet(ex, i + 1, elsewhere(now))
                }
                if (has("top_in_program", if (pOld > 0) 0.01 else 0.0)) {
                    fired("top_in_program")
                    emit1(SetLogged(a.id, ex.id, ex.tier.id, ex.scheme.label, i, ex.scheme.reps, ex.scheme.reps, ex.weight ?: 0, ex.weight ?: 0, false, sets = r.nextInt(1, 6)))
                }
                clearings(ex, i)
            }
        }
        if (has("hold_without_seconds", pOld * 0.05)) {
            fired("hold_without_seconds")
            tick(30, 120)
            val hold = pick(Catalog.hold.sorted())
            emit1(SetLogged(a.id, hold, Tier.CUSTOM.id, "1x40", 1, 40, r.nextInt(10, 90), 0, 0, false))
        }
        if (has("one_sided_without_sides", pOld * 0.05)) {
            fired("one_sided_without_sides")
            tick(30, 120)
            val move = pick(Catalog.oneSided.sorted())
            emit1(SetLogged(a.id, move, Tier.CUSTOM.id, "3x8", 1, 8, r.nextInt(0, 12), 0, r.nextInt(0, 10) * 5, false))
        }
        if (has("two_sessions_open", 0.01)) twoOpen()
        if (leaveOpen || state.active == null) return
        tick(60, 1800)
        endWorkout(mode == "counts_false")
    }

    private fun clearings(ex: Exercise, i: Int) {
        val a = state.active ?: return
        val key = SetKey(ex.id, ex.tier, i)
        val saved = a.sets[key] ?: return
        when {
            has("undo_earlier_ts", 0.04) -> {
                tick(5, 60)
                emit(Commands.clearSet(state, ex, i))
                tick(5, 120)
                if (chance(0.5)) logSet(ex, minOf(i + 1, ex.scheme.sets))
                if (emit(Commands.restoreSet(state, saved.event), saved.ts).isNotEmpty()) fired("undo_earlier_ts")
            }
            has("undo_after_clear", 0.02) -> {
                tick(5, 60)
                emit(Commands.clearSet(state, ex, i))
                tick(5, 60)
                logSet(ex, i)
                emit(Commands.restoreSet(state, saved.event), saved.ts)
                emit1(saved.event, saved.ts)
                fired("undo_after_clear")
            }
            chance(0.03) -> emit(Commands.clearSet(state, ex, i))
        }
    }

    private fun twoOpen() {
        val a = state.active ?: return
        fired("two_sessions_open")
        tick(60, 600)
        val id = "s" + now.toEpochSecond()
        emit1(SessionStart(id, state.programId, pick(state.program.days).id))
        tick(30, 200)
        a.sets.values.firstOrNull()?.let { emit1(it.event.copy(setIndex = it.event.setIndex + 1)) }
        val ex = state.sessionExercises().firstOrNull() ?: return
        logSet(ex, 1)
    }

    private fun endWorkout(countsFalse: Boolean = false) {
        val rm = Commands.pendingFiveRm(state)?.let { r.nextInt(8, 60) * 5 }
        val evs = Commands.end(state, now, rm)
        val ended = emit(if (countsFalse) evs.map { if (it is SessionEnd) it.copy(counts = false) else it } else evs)
        val discard = ended.lastOrNull()?.event as? SessionDiscard
        if (discard != null) {
            fired("discarded_session")
            if (has("stray_after_discard", 0.1)) {
                fired("stray_after_discard")
                tick(10, 120)
                emit1(SetLogged(discard.sessionId, "squat", "t1", "5x3+", 1, 3, 3, 100, 100, false))
                if (chance(0.5)) emit1(SessionEnd(discard.sessionId, state.programId, state.nextDay.id, ts(now.minusSeconds(600)), 600))
            }
            return
        }
        val sessionEnd = ended.lastOrNull()?.event as? SessionEnd ?: return
        if (chance(0.12)) {
            tick(60, 7200)
            val record = state.sessions.lastOrNull { it.id == sessionEnd.sessionId } ?: return
            val startedAt = if (chance(0.5)) record.startedAt.minusSeconds(r.nextLong(-1800, 1800)).takeIf(::ok) else null
            emit(Commands.editSession(state, record.id, r.nextLong(30, 90_000), startedAt))
        }
    }

    private fun topWorkout() {
        val day = if (chance(0.3)) pick(state.program.days) else state.nextDay
        if (emit(Commands.startTop(state, now, day)).isEmpty()) return
        for (ex in state.sessionExercises()) {
            if (chance(0.15)) continue
            tick(120, 900)
            logSet(ex, 1, sets = if (chance(0.03)) r.nextInt(-3, 30) else r.nextInt(1, 8))
        }
        if (chance(0.3)) {
            tick(60, 300)
            val id = pick(QUICK_MOVES)
            val reps = r.nextInt(1, 20)
            val added = Exercise(id, state.name(id), Tier.CUSTOM, Scheme(r.nextInt(1, 5), reps, false), null)
            logSet(added, 1, sets = added.scheme.sets)
        }
        tick(60, 600)
        emit(Commands.endTop(state, now, r.nextLong(0, 10_000)))
    }

    private fun oldQuick() {
        if (state.active != null || !state.started) return
        fired("quick_session")
        val ex = pick(QUICK_MOVES)
        val id = "s" + now.toEpochSecond()
        val n = r.nextInt(1, 6)
        val reps = r.nextInt(1, 30)
        val w = if (chance(0.5)) 0 else r.nextInt(1, 20) * 5
        val bw = isCalisthenics(ex)
        val snap = state.snapshotBodyweight(now)
        val sets = (1..n).map { i ->
            SetLogged(id, ex, Tier.CUSTOM.id, "${n}x$reps", i, reps, reps, 0, w, false, addedLb = if (bw) w.toDouble() else null, bodyweightLb = if (bw) snap else null)
        }
        val dur = r.nextLong(60, 1200)
        emit(listOf(SessionStart(id, state.programId, state.nextDay.id, "quick", false)) + sets + SessionEnd(id, state.programId, state.nextDay.id, ts(now.minusSeconds(dur)), dur, false))
    }

    private fun oldOpen() {
        if (state.active != null || !state.started) return
        fired("open_session")
        val id = "s" + now.toEpochSecond()
        val started = now
        emit1(SessionStart(id, state.programId, state.nextDay.id, "open", chance(0.6)))
        val list = state.sessionExercises().filter { chance(0.6) } + List(r.nextInt(0, 3)) {
            val m = pick(QUICK_MOVES)
            Exercise(m, state.name(m), Tier.CUSTOM, Scheme(3, r.nextInt(5, 15), false), null)
        }
        for (ex in list) for (i in 1..minOf(ex.scheme.sets, 5)) {
            tick(30, 240)
            logSet(ex, i)
        }
        tick(60, 900)
        val a = state.active ?: return
        val counts = when (r.nextInt(3)) { 0 -> true; 1 -> false; else -> null }
        emit1(SessionEnd(a.id, a.program.id, a.day.id, ts(started), java.time.Duration.between(started, now).seconds, counts))
    }

    private fun oneOff() {
        if (!state.started) return
        val name = if (chance(0.7)) state.name(pick(QUICK_MOVES)) else pick(NAMES)
        val sets = if (chance(0.03)) 11 else r.nextInt(1, 6)
        val reps = if (chance(0.03)) 0 else r.nextInt(1, 40)
        val right = if (chance(0.3)) r.nextInt(1, 30) else null
        val sameInstant = has("same_instant_offsets", 0.005) && state.sessions.isNotEmpty()
        val at = if (sameInstant) elsewhere(state.sessions.last().startedAt) else now
        if (emit(Commands.quickLog(state, name, sets, reps, if (chance(0.5)) null else r.nextInt(0, 20) * 5, at, right), at).isNotEmpty() && sameInstant) fired("same_instant_offsets")
        if (chance(0.05)) state.oneOffs.keys.lastOrNull()?.let { emit(Commands.delete(state, Deletion.Workout(it))) }
    }

    private fun cardio() {
        if (state.active != null) return
        val act = if (chance(0.85)) pick(Activities.all) else pick(CUSTOM_ACTIVITIES)
        when (r.nextInt(10)) {
            in 0..4 -> {
                val started = emit(Commands.startCardio(state, act, now)).isNotEmpty()
                if (!started) return
                val dur = r.nextLong(60, 5400)
                tick(dur, dur + 600)
                if (chance(0.1)) emit(Commands.clearCardio(state, state.cardioActive!!.id))
                else emit(Commands.stopCardio(state, now, if (chance(0.05)) 0 else dur, distance(), rpe(), notes()))
            }
            in 5..6 -> emit(Commands.logCardio(state, null, act, now.minusHours(r.nextLong(1, 72)), r.nextLong(1, 7200), distance(), rpe(), notes(), now))
            7 -> state.cardio.values.lastOrNull()?.let { c -> emit(Commands.logCardio(state, c.id, act, c.startedAt, c.durationSec + 60, distance(), rpe(), notes(), now)) }
            8 -> state.cardio.values.lastOrNull()?.let { c ->
                emit(Commands.delete(state, Deletion.Cardio(c.id)))
                if (chance(0.5)) emit(Commands.restoreCardio(state, c))
            }
            else -> emit(Commands.logCardio(state, null, act, now.minusMinutes(90), 3600, 1_000_000, 10.0, "x".repeat(250), now))
        }
    }

    private fun distance() = if (chance(0.5)) r.nextInt(-10, 50_000) else null
    private fun rpe() = if (chance(0.5)) r.nextInt(0, 24) / 2.0 else null
    private fun notes() = if (chance(0.3)) pick(NOTES) else null

    private fun stretch() {
        val routine = if (state.customStretches.isNotEmpty() && chance(0.4)) pick(state.customStretches.keys.toList()) else pick(StretchRoutines.IDS.sorted())
        val moves = List(r.nextInt(0, 6)) { pick(StretchMoves.ALL).id }
        emit1(StretchLogged("st" + now.toEpochSecond(), ts(now), routine, r.nextLong(1, 1800), moves))
        if (chance(0.05)) emit1(StretchCleared(if (chance(0.8)) "st" + now.toEpochSecond() else "st0"))
    }

    private fun settings() {
        val program = state.program
        when (r.nextInt(12)) {
            0 -> emit(Commands.chooseProgram(state, if (state.customPrograms.isNotEmpty() && chance(0.4)) pick(state.customPrograms.keys.toList()) else pick(Programs.all).id))
            1 -> emit(Commands.setIncrements(state, Increments(r.nextInt(0, 4) * 5, r.nextInt(0, 5) * 5, r.nextInt(-1, 3) * 5)))
            2 -> if (!program.custom) emit(Commands.addExercise(state, program, pick(program.days), if (chance(0.5)) pick(NAMES) else pick(Catalog.all).name))
            3 -> if (!program.custom) {
                val day = pick(program.days)
                Commands.dayList(state, program, day).randomOrNull(r)?.let { emit(Commands.removeExercise(state, program, day, it)) }
            }
            4 -> {
                val from = pick(Programs.all.drop(1)).id
                val es = emit(Commands.copySplit(state, from, pick(SPLIT_NAMES)))
                (es.firstOrNull()?.event as? ProgramDefine)?.let { if (chance(0.6)) emit(Commands.chooseProgram(state, it.program)) }
            }
            5 -> editSplit()
            6 -> state.customPrograms.keys.randomOrNull(r)?.let { emit(Commands.deleteSplit(state, it)) }
            7 -> emit(Commands.newStretchRoutine(state, pick(ROUTINE_NAMES), StretchMoves.ALL.shuffled(r).take(r.nextInt(0, 5))))
            8 -> editRoutine()
            9 -> state.customStretches.keys.randomOrNull(r)?.let { emit(Commands.deleteStretchRoutine(state, it)) }
            10 -> meta()
            else -> state.exercises(state.nextDay).randomOrNull(r)?.let { emit(Commands.editWeight(state, it, weightFor(it))) }
        }
    }

    private fun editSplit() {
        val id = state.customPrograms.keys.randomOrNull(r) ?: return
        val p = state.customPrograms.getValue(id)
        val day = pick(p.days)
        emit(
            when (r.nextInt(11)) {
                0 -> Commands.renameSplit(state, id, pick(SPLIT_NAMES))
                1 -> Commands.addDay(state, id, pick(listOf("Day", "Arms", "\u00c9paules", "Extra")))
                2 -> Commands.renameDay(state, id, day.id, pick(listOf("Heavy", "Light", "Volume \ud83d\udd25")))
                3 -> Commands.removeDay(state, id, day.id)
                4 -> Commands.moveDay(state, id, r.nextInt(p.days.size), r.nextInt(p.days.size))
                5 -> Commands.addSplitExercise(state, id, day.id, if (chance(0.5)) pick(NAMES) else pick(Catalog.all).name)
                6 -> day.slots.randomOrNull(r)?.let { Commands.removeSplitExercise(state, id, day.id, it.ex) }.orEmpty()
                7 -> if (day.slots.isEmpty()) emptyList() else Commands.moveSplitExercise(state, id, day.id, r.nextInt(day.slots.size), r.nextInt(day.slots.size))
                8 -> day.slots.randomOrNull(r)?.let { Commands.setWave(state, id, day.id, it.ex, wave()) }.orEmpty()
                9 -> Commands.setAll(state, id, wave())
                else -> Commands.addDay(state, id, "")
            },
        )
    }

    private fun wave() = Wave(r.nextInt(1, 11), List(3) { r.nextInt(1, 51) }).let { if (chance(0.05)) Wave(0, listOf(5)) else it }

    private fun editRoutine() {
        val id = state.customStretches.keys.randomOrNull(r) ?: return
        val routine = state.customStretches.getValue(id)
        emit(
            when (r.nextInt(6)) {
                0 -> Commands.renameStretchRoutine(state, id, pick(ROUTINE_NAMES))
                1 -> Commands.addStretchMove(state, id, pick(StretchMoves.ALL).id)
                2 -> Commands.removeStretchMove(state, id, r.nextInt(maxOf(1, routine.moves.size)))
                3 -> Commands.moveStretchMove(state, id, r.nextInt(maxOf(1, routine.moves.size)), r.nextInt(maxOf(1, routine.moves.size)))
                4 -> Commands.setStretchHold(state, id, r.nextInt(maxOf(1, routine.moves.size)), r.nextInt(0, 400))
                else -> Commands.renameStretchRoutine(state, id, " ")
            },
        )
    }

    private fun meta() {
        val ex = if (chance(0.6)) pick(QUICK_MOVES) else state.moves.keys.toList().let { it[r.nextInt(it.size)] }
        emit1(
            when (r.nextInt(3)) {
                0 -> ExerciseMeta(exercise = ex, bodyweightFactor = r.nextInt(1, 20) / 10.0)
                1 -> ExerciseMeta(ex, null, pick(listOf("pull_up", "assisted_pull_up", "bench", "push_up")), r.nextInt(1, 15) / 10.0)
                else -> ExerciseMeta(ex, if (chance(0.5)) 0.65 else null, if (chance(0.5)) "assisted_dip" else null, null)
            },
        )
    }

    private fun history() {
        when (r.nextInt(6)) {
            0 -> state.sessions.randomOrNull(r)?.let { s ->
                val startedAt = if (chance(0.5)) s.startedAt.plusSeconds(r.nextLong(-3600, 3600)).takeIf(::ok) else null
                emit(Commands.editSession(state, s.id, r.nextLong(30, 90_000), startedAt))
            }
            1 -> lateClear(workout = true)
            2 -> lateClear(workout = false)
            3 -> state.bodyWeights.keys.randomOrNull(r)?.let { emit(Commands.delete(state, Deletion.WeighIn(it))) }
            4 -> state.stretches.keys.randomOrNull(r)?.let { emit1(StretchCleared(it)) }
            else -> state.oneOffs.values.randomOrNull(r)?.let { o -> emit(Commands.delete(state, Deletion.Exercise(o.id, o.sets[0].exercise, o.sets[0].tier))) }
        }
    }

    private fun lateClear(workout: Boolean): Boolean {
        val s = state.sessions.randomOrNull(r) ?: return false
        if (workout) {
            if (emit(Commands.delete(state, Deletion.Workout(s.id))).isNotEmpty()) fired("late_clear")
            return true
        }
        val progressed = entries.mapNotNull { (it.event as? ProgressionEvent)?.takeIf { p -> p.sessionId == s.id } }
        val target = progressed.firstOrNull { p -> s.sets.any { it.exercise == p.exercise && it.tier == p.tier } }
        val (ex, tier) = target?.let { it.exercise to it.tier } ?: s.sets[0].let { it.exercise to it.tier }
        if (emit(Commands.delete(state, Deletion.Exercise(s.id, ex, tier))).isNotEmpty()) {
            fired("late_clear")
            if (target != null) fired("delete_exercise_after_progression")
        }
        return true
    }

    private fun mutant(kind: String): String? {
        val src = recent.toList().filter { it.length < 4000 }.randomOrNull(r) ?: return null
        val fs = fields(src)
        val seqAt = fs.indexOfFirst { it.first == "seq" }
        if (seqAt >= 0) fs[seqAt] = "seq" to (state.lastSeq + 1).toString()
        val type = fs.firstOrNull { it.first == "type" }?.second
        val parsedTime = type in PARSED_TIME_TYPES
        val body = fs.indices.filter { fs[it].first !in setOf("v", "seq", "ts", "type") && !(parsedTime && fs[it].first in TIME_KEYS) }
        val numeric = fs.indices.filter { i -> fs[i].second.firstOrNull()?.let { it == '-' || it.isDigit() } == true && !(parsedTime && fs[i].first in TIME_KEYS) }
        fun set(i: Int, v: String) { fs[i] = fs[i].first to v }
        when (kind) {
            "unknown_type" -> fs.indexOfFirst { it.first == "type" }.takeIf { it >= 0 }?.let { set(it, pick(listOf("\"future_thing\"", "\"SET\"", "\"set_v3\"", "\"\"", "\"session-start\""))) } ?: return null
            "unknown_field" -> fs.add(r.nextInt(fs.size + 1), pick(listOf("zz_future", "\u00fcnicode", "note")) to pick(listOf("1", "\"x\"", "{\"a\":[1,2,{}]}", "null", "[]", "true")))
            "wrong_v" -> {
                val i = fs.indexOfFirst { it.first == "v" }
                if (i < 0) return null
                if (chance(0.1)) fs.removeAt(i) else set(i, pick(listOf("1", "3", "0", "\"2\"", "2.0", "null", "\"02\"", "\"+2\"", "true", "2e0", "-2", "\" 2\"", "20e-1", "02")))
            }
            "missing_field" -> fs.removeAt(if (body.isNotEmpty() && chance(0.8)) pick(body) else r.nextInt(fs.size))
            "wrong_json_type" -> set(body.randomOrNull(r) ?: return null, pick(listOf("[]", "{}", "true", "\"str\"", "[1]", "{\"x\":1}", "0", "[\"a\"]")))
            "null_required" -> set(body.randomOrNull(r) ?: return null, "null")
            "number_as_string" -> numeric.randomOrNull(r)?.let { set(it, "\"${fs[it].second}\"") } ?: return null
            "float_for_int" -> numeric.randomOrNull(r)?.let { set(it, fs[it].second + pick(listOf(".0", "e0", ".5", "E+0", "0e-1"))) } ?: return null
            "huge_number" -> numeric.randomOrNull(r)?.let { i ->
                val safe = parsedTime && fs[i].first == "duration_sec"
                set(i, if (safe) pick(listOf("999999999999", "9223372036854775808", "-1", "0")) else pick(HUGE))
            } ?: return null
            "duplicate_key" -> {
                val i = (body.ifEmpty { fs.indices.toList() }).random(r)
                val dup = fs[i].first to (fs.getOrNull(r.nextInt(fs.size))?.second ?: "1")
                if (parsedTime && dup.first in TIME_KEYS) return null
                fs.add(if (chance(0.5)) 0 else fs.size, dup)
            }
            "seq_odd" -> {
                if (seqAt < 0) return null
                val seq = state.lastSeq + 1
                set(seqAt, pick(listOf("\"$seq\"", "-1", "0", "${seq - 5}", "${seq - 1}", "${seq + 1000}", "9223372036854775807", "1.0", "1e3", "null", "${seq}0")))
            }
            "ts_edge" -> {
                val i = fs.indices.filter { fs[it].first == "ts" || fs[it].first in TIME_KEYS }.randomOrNull(r) ?: return null
                val text = fs[i].second.trim('"')
                val t = runCatching { OffsetDateTime.parse(text, LogCodec.TS) }.getOrNull() ?: return null
                val valid = listOf(
                    ts(t.withOffsetSameInstant(ZoneOffset.UTC)), ts(t.withOffsetSameInstant(ZoneOffset.UTC)).replace("Z", "-00:00"), ts(t.withOffsetSameInstant(ZoneOffset.ofHours(14))),
                    ts(t.withOffsetSameInstant(ZoneOffset.ofHours(-12))), text.substring(0, 8) + "31" + text.substring(10), text.substring(0, 11) + "24:00:00" + text.substring(19),
                    ts(t.withOffsetSameInstant(ZoneOffset.ofHoursMinutes(5, 45))),
                )
                val invalid = listOf(text.replace("T", " "), text.replace("T", "t"), text.substring(0, 19) + ".500" + text.substring(19), text.substring(0, 16) + text.substring(19), text.substring(0, 19), text.replace(":", ""), "")
                val strict = parsedTime && fs[i].first in TIME_KEYS
                val safe = valid.filter { v -> runCatching { OffsetDateTime.parse(v, LogCodec.TS) }.getOrNull()?.let(::ok) == true }
                set(i, "\"" + (if (strict || chance(0.5)) safe.randomOrNull(r) ?: return null else pick(invalid)) + "\"")
            }
            "whitespace_json" -> return pick(listOf("", " ", "\t")) + join(fs, pick(listOf(", ", " ,", ",\t")), pick(listOf(" : ", ":  ", "\t:"))) + pick(listOf("", " ", "  \t"))
            "escapes" -> {
                val i = body.filter { fs[it].second.startsWith("\"") }.randomOrNull(r) ?: return null
                set(i, fs[i].second.map { c -> if (c.isLetter() && chance(0.5)) "\\u%04x".format(c.code) else if (c == '/') "\\/" else c.toString() }.joinToString(""))
            }
            "case_key" -> fs.indexOfFirst { it.first in setOf("type", "v", "seq", "ts") }.takeIf { it >= 0 }?.let { fs[it] = fs[it].first.uppercase() to fs[it].second } ?: return null
            "trailing_garbage" -> return join(fs) + pick(listOf(" x", "}", ",", "{}", " // c", "\u0000", "]"))
            "truncated_json" -> return join(fs).let { it.substring(0, r.nextInt(1, it.length)) }
            "non_ascii" -> set(body.filter { fs[it].second.startsWith("\"") }.randomOrNull(r) ?: return null, pick(NON_ASCII))
        }
        return join(fs)
    }

    private fun hazard(kind: String) {
        if (kind in Corpus.DECODE_HAZARDS) {
            val line = mutant(kind) ?: return
            fired(kind)
            raw(line)
            return
        }
        when (kind) {
            "not_object" -> { fired(kind); raw(pick(GARBAGE_LINES)) }
            "v1_line" -> {
                fired(kind)
                raw(
                    pick(
                        listOf(
                            "{\"v\":1,\"seq\":${state.lastSeq + 1},\"ts\":\"${ts(now)}\",\"type\":\"set\",\"session_id\":\"s1\",\"lift\":\"squat\",\"tier\":\"t1\",\"stage\":\"5x3+\",\"set_index\":1,\"target_reps\":3,\"actual_reps\":3,\"target_weight\":100,\"weight\":100,\"amrap\":false}",
                            "{\"v\":1,\"seq\":${state.lastSeq + 1},\"ts\":\"${ts(now)}\",\"type\":\"program_start\",\"five_rm\":{\"squat\":200}}",
                            "{\"v\":1,\"seq\":${state.lastSeq + 1},\"ts\":\"${ts(now)}\",\"type\":\"water\",\"id\":\"wv1\",\"at\":\"${ts(now)}\",\"ml\":300}",
                        ),
                    ),
                )
            }
            "optional_absent" -> {
                if (chance(0.5)) {
                    fired(kind)
                    raw(encodeEdited(StretchLogged("st" + now.toEpochSecond(), ts(now), pick(StretchRoutines.IDS.sorted()), r.nextLong(60, 900))) { fs -> fs.removeAll { it.first == "moves" } })
                    raw(encodeEdited(FoodEstimate(FoodLog.name(now), pick(LABELS), 300, 500)) { fs -> fs.removeAll { it.first == "confirmed" } })
                    raw(encodeEdited(ExerciseRemap(pick(listOf("pull_ups", "db_curls", "my_row")), pick(listOf("pull_up", "dumbbell_curl", "barbell_row")))) { fs -> fs.removeAll { it.first == "bodyweight" } })
                    return
                }
                val src = recent.toList().randomOrNull(r) ?: return
                val fs = fields(src)
                val type = fs.firstOrNull { it.first == "type" }?.second?.trim('"') ?: return
                val optional = OPTIONAL[type].orEmpty()
                if (fs.none { it.first in optional }) return
                fs.removeAll { it.first in optional }
                fs.indexOfFirst { it.first == "seq" }.takeIf { it >= 0 }?.let { fs[it] = "seq" to (state.lastSeq + 1).toString() }
                fired(kind)
                raw(join(fs))
            }
            "quick_session" -> oldQuick()
            "open_session" -> oldOpen()
            "no_mode", "counts_false" -> if (state.active == null) programWorkout(mode = if (kind == "no_mode") "none" else "counts_false")
            "old_end_no_sets" -> if (state.active == null) {
                ensureWeights()
                emit(Commands.start(state, now))
                val a = state.active ?: return
                tick(60, 600)
                fired(kind)
                emit1(SessionEnd(a.id, a.program.id, a.day.id, ts(a.startedAt), java.time.Duration.between(a.startedAt, now).seconds))
            }
            "top_in_program", "hold_without_seconds", "one_sided_without_sides", "two_sessions_open", "same_ts_burst", "undo_earlier_ts", "undo_after_clear" ->
                if (state.active == null) programWorkout()
            "same_instant_offsets" -> oneOff()
            "offset_travel" -> {
                val o = OFFSETS.filter { it != offset }.random(r)
                if (!ok(now.withOffsetSameInstant(o))) return
                fired(kind)
                offset = o
                now = now.withOffsetSameInstant(o)
                emit(WaterLog.logWater(state, 200, now))
            }
            "clock_back" -> {
                fired(kind)
                now = now.minusHours(r.nextLong(1, 49))
                emit(WaterLog.logWater(state, 250, now))
            }
            "late_clear" -> lateClear(workout = chance(0.5))
            "delete_exercise_after_progression" -> lateClear(workout = false)
            "session_never_ended" -> if (state.active == null) {
                programWorkout(leaveOpen = true)
                if (state.active != null) fired(kind)
            }
            "discarded_session", "discard_last" -> {
                if (kind == "discard_last") {
                    if (state.active != null) endWorkout()
                    state.cardioActive?.let { emit(Commands.clearCardio(state, it.id)) }
                }
                if (state.active != null) return
                ensureWeights()
                if (emit(Commands.start(state, now)).isEmpty()) emit1(SessionStart("s" + now.toEpochSecond(), state.programId, state.nextDay.id))
                state.active?.let { a ->
                    if (chance(0.4)) state.sessionExercises().firstOrNull()?.let { ex ->
                        tick(30, 200)
                        logSet(ex, 1)
                        tick(5, 60)
                        emit(Commands.clearSet(state, ex, 1))
                    }
                    tick(60, 600)
                    if (emit(Commands.end(state, now, null)).any { it.event is SessionDiscard && (it.event as SessionDiscard).sessionId == a.id }) {
                        fired("discarded_session")
                        if (kind == "discard_last") fired(kind)
                    }
                }
            }
            "stray_after_discard" -> {
                hazard("discarded_session")
                val id = (entries.lastOrNull()?.event as? SessionDiscard)?.sessionId ?: return
                fired(kind)
                tick(10, 60)
                emit1(SetLogged(id, "bench", "t1", "5x3+", 1, 3, 3, 100, 100, false))
                if (chance(0.5)) emit1(SessionEnd(id, state.programId, state.nextDay.id, ts(now.minusSeconds(900)), 900))
            }
            "discard_not_active" -> {
                fired(kind)
                emit1(SessionDiscard(state.sessions.randomOrNull(r)?.id ?: "s0"))
            }
            "split_removed_in_use", "split_edited_in_use" -> splitInUse(kind)
            "remap_chain" -> remapChain()
            "remap_merge" -> {
                emit(Commands.quickLog(state, pick(listOf("Pull ups", "DB curls", "Knee pushups", "incl", "Seated leg curls", "Cable crunches", "Nordics")), 2, 8, null, now))
                if (emit(Commands.merge(state)).isNotEmpty()) fired(kind)
            }
            "odd_program_start" -> {
                fired(kind)
                emit1(ProgramStart(mapOf("squat" to r.nextInt(8, 60) * 5), pick(listOf("gzclp", "ppl", "nope"))))
            }
            "invalid_split" -> {
                fired(kind)
                val slot = SplitSlot("bench", 3, listOf(12, 10, 8))
                emit1(
                    pick(
                        listOf(
                            ProgramDefine("bad_split", "Bad", "ppl", emptyList()),
                            ProgramDefine("bad_split", "Bad", "ppl", listOf(SplitDay("a", "A", listOf(slot)), SplitDay("a", "B", listOf(slot)))),
                            ProgramDefine("bad_split", "Bad", "ppl", listOf(SplitDay("a", "A", listOf(slot.copy(sets = 0))))),
                            ProgramDefine("ppl", "Shadow", "ppl", listOf(SplitDay("a", "A", listOf(slot)))),
                            ProgramDefine("bad_split", " ", "ppl", listOf(SplitDay("a", "A", listOf(slot)))),
                            ProgramDefine("bad_split", "Bad", "ppl", listOf(SplitDay("a", "A", listOf(slot, slot)))),
                        ),
                    ),
                )
            }
            "odd_stretch_routine" -> {
                fired(kind)
                emit1(
                    pick(
                        listOf(
                            StretchRoutineDefine("odd", "Odd", listOf(StretchRoutineMove("no_such_move", 30), StretchRoutineMove(StretchMoves.ALL[0].id, 1000), StretchRoutineMove(StretchMoves.ALL[1].id, 45))),
                            StretchRoutineDefine(StretchRoutines.IDS.sorted().first(), "Shadow", listOf(StretchRoutineMove(StretchMoves.ALL[0].id, 30))),
                            StretchRoutineDefine("odd", "", emptyList()),
                        ),
                    ),
                )
            }
            "cardio_left_open" -> if (state.active == null) {
                if (emit(Commands.startCardio(state, pick(Activities.all), now)).isNotEmpty()) fired(kind)
            }
            "cardio_while_lifting" -> {
                if (state.active == null) programWorkout(leaveOpen = true)
                fired(kind)
                emit1(CardioStart("c" + now.toEpochSecond(), "running", "Running"))
                if (chance(0.5)) {
                    tick(600, 1800)
                    emit1(CardioCleared("c" + now.toEpochSecond()))
                }
            }
            "distance_overflow" -> {
                fired(kind)
                val monday = mondayOf(now.toLocalDate())
                for (k in 0..1) emit1(CardioLogged("cx$k${now.toEpochSecond()}", "cycling", "Cycling", ts(monday.atTime(9 + k, 0).atOffset(offset)), 3600, 2_000_000_000, null, null))
            }
            "top_sets_overflow" -> if (state.active == null) topWorkoutOverflow()
            "huge_duration" -> {
                val s = state.sessions.randomOrNull(r)
                fired(kind)
                if (s != null) emit1(SessionEdit(s.id, pick(listOf(999_999_999_999L, 86_401L, 0L, -60L))))
                emit1(StretchLogged("st_huge", ts(now), "flexibility", pick(listOf(Long.MAX_VALUE, 999_999_999_999L)), emptyList()))
                emit1(CardioLogged("c_huge", "walking", "Walking", ts(now.minusHours(1)), pick(listOf(Long.MAX_VALUE, 999_999_999_999L))))
            }
            "invalid_utf8" -> {
                val bytes = LogCodec.encode(Entry(state.lastSeq + 1, now, ExerciseDefine("utf8_" + now.toEpochSecond(), "Caf\u00e9 \u00e9", false))).toByteArray()
                val at = bytes.indexOfFirst { it == 0xC3.toByte() }
                if (at < 0) return
                val bad = pick(listOf(byteArrayOf(0xFF.toByte()), byteArrayOf(0xC3.toByte()), byteArrayOf(0xE2.toByte(), 0x82.toByte()), byteArrayOf(0xC0.toByte(), 0xAF.toByte()), byteArrayOf(0xED.toByte(), 0xA0.toByte(), 0x80.toByte()), byteArrayOf(0xF0.toByte(), 0x80.toByte(), 0x80.toByte())))
                fired(kind)
                raw(bytes.copyOfRange(0, at) + bad + bytes.copyOfRange(at + 2, bytes.size))
                if (chance(0.3)) raw(bytes + byteArrayOf(0xFF.toByte()))
            }
            "weigh_in_ties" -> {
                val at = now
                emit(Commands.logBodyWeight(state, null, at, 180.0))
                emit1(BodyWeightLogged("w_tie_" + at.toEpochSecond(), ts(at), 175.0))
                emit1(BodyWeightLogged("w_tie2_" + at.toEpochSecond(), ts(elsewhere(at)), 177.0))
                fired(kind)
            }
        }
    }

    private fun topWorkoutOverflow() {
        if (emit(Commands.startTop(state, now)).isEmpty()) return
        val a = state.active ?: return
        fired("top_sets_overflow")
        for (ex in state.sessionExercises().take(2)) {
            tick(60, 300)
            emit1(SetLogged(a.id, ex.id, ex.tier.id, ex.scheme.label, 1, ex.scheme.reps, ex.scheme.reps, 0, ex.weight ?: 0, false, sets = Int.MAX_VALUE))
        }
        tick(60, 300)
        emit(Commands.endTop(state, now, 3600))
    }

    private fun splitInUse(kind: String) {
        if (state.active != null || !state.started) return
        val from = pick(Programs.all.drop(1)).id
        val define = emit(Commands.copySplit(state, from, pick(SPLIT_NAMES))).firstOrNull()?.event as? ProgramDefine ?: return
        emit(Commands.chooseProgram(state, define.program))
        ensureWeights()
        if (emit(Commands.start(state, now)).isEmpty()) return
        val exercises = state.sessionExercises()
        exercises.take(1).forEach { ex -> for (i in 1..ex.scheme.sets) { tick(30, 200); logSet(ex, i) } }
        tick(60, 300)
        if (kind == "split_removed_in_use") emit(Commands.deleteSplit(state, define.program))
        else {
            val p = state.customPrograms.getValue(define.program)
            val day = state.active!!.day
            emit(if (chance(0.5) && p.days.size > 1) Commands.removeDay(state, p.id, day.id) else Commands.setAll(state, p.id, Wave(5, listOf(8, 6, 5))))
        }
        fired(kind)
        exercises.drop(1).take(2).forEach { ex -> for (i in 1..ex.scheme.sets) { tick(30, 200); logSet(ex, i) } }
        tick(60, 300)
        endWorkout()
    }

    private fun remapChain() {
        if (!state.started) return
        val names = listOf("Band curls", "Rope curls", "Bar dips")
        for (n in names) emit(Commands.quickLog(state, n, 2, r.nextInt(5, 15), r.nextInt(0, 10) * 5, now))
        val ids = names.map { n -> state.moves.values.firstOrNull { it.name == n }?.id ?: return }
        tick(60, 600)
        emit1(ExerciseRemap(ids[0], ids[1]))
        tick(60, 600)
        emit(Commands.quickLog(state, names[1], 1, 10, 20, now))
        emit1(ExerciseRemap(ids[1], pick(listOf("cable_curl", "dumbbell_curl", ids[0]))))
        emit1(ExerciseRemap(ids[2], "dip", bodyweight = true))
        if (chance(0.3)) emit1(ExerciseRemap("squat", "front_squat"))
        if (chance(0.3)) emit1(ExerciseRemap("no_such", "bench"))
        fired("remap_chain")
    }

    fun poison(): ByteArray {
        val s = state.sessions.lastOrNull { it.sets.isNotEmpty() }
        val bad = pick(listOf("", "x", "2029-13-01T00:00:00Z", "2029-01-01 10:00:00"))
        val e = when (if (s == null) r.nextInt(2) else r.nextInt(4)) {
            0 -> BodyWeightLogged("bw_bad", bad, 180.0)
            1 -> CardioLogged("c_bad", "walking", "Walking", bad, 600)
            2 -> SessionEdit(s!!.id, s.durationSec, bad)
            else -> SessionEdit(s!!.id, Long.MAX_VALUE)
        }
        return LogCodec.encode(Entry(state.lastSeq + 1, now, e)).toByteArray()
    }

    private fun finale() {
        val wantsOpen = forced == "session_never_ended" || chance(0.15)
        if (forced == "discard_last") {
            act { hazard(forced) }
            return
        }
        if (forced !in hz && forced !in Corpus.FILE_HAZARDS && forced != "streak_run" && forced != "streak_broken") {
            if (state.sessions.isEmpty() && state.active == null) act { programWorkout() }
            repeat(4) { if (forced !in hz) act { hazard(forced) } }
        }
        if (wantsOpen && state.active == null && state.cardioActive == null) {
            programWorkout(leaveOpen = true)
            if (state.active != null) fired("session_never_ended")
        }
    }

    private companion object {
        val RANDOM_HAZARDS = Corpus.DECODE_HAZARDS + Corpus.LINE_HAZARDS - "discard_last"
        val GARBAGE_LINES = listOf("[]", "null", "42", "{", "}", "{}", "garbage", "{\"v\":2", "{'v':2}", "NaN", "<html>", "true", "{\"v\":2}{\"v\":2}", "\u00e9")
        val OPTIONAL: Map<String, Set<String>> by lazy {
            val d = Event.serializer().descriptor.getElementDescriptor(1)
            (0 until d.elementsCount).associate { i ->
                val sub = d.getElementDescriptor(i)
                sub.serialName to (0 until sub.elementsCount).filter(sub::isElementOptional).map { snake(sub.getElementName(it)) }.toSet()
            }
        }

        fun snake(name: String) = name.replace(Regex("[A-Z]")) { "_" + it.value.lowercase() }
    }
}
