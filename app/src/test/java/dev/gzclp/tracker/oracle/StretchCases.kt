package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.oracle.EngineCasesB.j
import dev.gzclp.tracker.stretch.MoveSchedule
import dev.gzclp.tracker.stretch.Pacing
import dev.gzclp.tracker.stretch.RepPosition
import dev.gzclp.tracker.stretch.StretchMove
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.stretch.StretchPlayerState
import dev.gzclp.tracker.stretch.StretchRoutine
import dev.gzclp.tracker.stretch.StretchRoutines
import kotlinx.serialization.json.JsonElement
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.util.Random

/**
 * Seeded inputs and the Kotlin outputs for the stretch player, one list per `oracle/cases/<name>.json`: each move's pacing, move
 * schedules, the player stepped through pause, skip and advance sequences, and the routine library over seeded logs. A Kotlin
 * Float is written as its exact double.
 */
object StretchCases {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf(
        "stretch_pacing" to ::pacing, "stretch_schedule" to ::schedules, "stretch_player" to ::players, "stretch_routines" to ::routines,
        "stretch_edits" to ::edits,
    )

    private fun case(input: Map<String, Any?>, out: Any?): JsonElement = j(mapOf("in" to input, "out" to out))

    private fun <T> Random.pick(xs: List<T>): T = xs[nextInt(xs.size)]

    private fun pacingOf(p: Pacing?): Any? = p?.let { listOf(it.stretch, it.hold, it.release) }

    private fun pacing(): List<JsonElement> = StretchMoves.ALL.map { case(mapOf("move" to it.id), pacingOf(Motions.pacing(it))) }

    private val HOLDS = listOf(1, 2, 3, 4, 5, 6, 7, 9, 10, 12, 15, 20, 25, 30, 35, 40, 45, 60, 90, 120, 300)

    private fun randomPacing(r: Random, move: StretchMove): Pacing? = when (r.nextInt(6)) {
        0, 1 -> null
        2 -> Motions.pacing(move)
        3 -> Pacing.DYNAMIC
        4 -> Pacing(0.5 + r.nextInt(40) / 10.0, 0.0, 0.0)
        else -> Pacing(r.nextInt(30) / 10.0, r.nextInt(30) / 10.0, 0.1 + r.nextInt(30) / 10.0)
    }

    private fun moveIn(m: StretchMove): Map<String, Any?> = mapOf("move" to m.id, "hold" to m.holdSec, "dynamic" to m.isDynamic)

    private fun rep(r: RepPosition?): Any? = r?.let { listOf(it.rep, it.reps, it.phase.name, it.phaseFraction.toDouble(), it.repFraction.toDouble()) }

    private fun schedules(): List<JsonElement> {
        val r = Random(301)
        return List(600) {
            val move = r.pick(StretchMoves.ALL).copy(holdSec = r.pick(HOLDS), isDynamic = r.nextBoolean())
            val pacing = randomPacing(r, move)
            val s = MoveSchedule(move, pacing)
            val at = (s.spans.flatMap { listOf(it.startMs - 1, it.startMs, it.startMs + 1, it.endMs - 1) } + List(12) { r.nextInt(s.totalMs.toInt() + 2000).toLong() })
                .filter { it >= 0 }.distinct().sorted()
            case(
                moveIn(move) + ("pacing" to pacingOf(pacing)) + ("at" to at),
                mapOf(
                    "spans" to s.spans.map { listOf(it.stage.name, it.side, it.startMs, it.lengthMs) },
                    "total" to s.totalMs,
                    "cues" to s.cues.map { listOf(it.atMs, it.words) },
                    "reps" to s.spans.map { s.reps(it.lengthMs) },
                    "spanAt" to at.map { s.spans.indexOf(s.spanAt(it)) },
                    "repAt" to at.map { rep(s.repAt(it)) },
                ),
            )
        }
    }

    /** Built-in routines, each Flexibility day, and custom-like ones of any hold, dynamic or not, an empty one among them. */
    private fun playerRoutines(r: Random): List<Pair<Map<String, Any?>, StretchRoutine>> {
        val date = LocalDate.of(2030, 3, 14)
        val builtIn = (StretchRoutines.all(null, date) + listOf(StretchRoutines.flexibilityBack(), StretchRoutines.flexibilityRest()))
            .map { mapOf("routine" to it.id, "name" to it.name) to it }
        val custom = List(40) { i ->
            val moves = List(if (i == 0) 0 else r.nextInt(1, 6)) { r.pick(StretchMoves.ALL).copy(holdSec = r.pick(HOLDS), isDynamic = r.nextInt(3) == 0) }
            mapOf("routine" to "c$i", "custom" to moves.map(::moveIn)) to StretchRoutine("c$i", "Custom $i", "", "", moves, custom = true)
        }
        return builtIn + custom
    }

    /** The player as one list, its fields in the order the Dart replay names them. */
    private fun snap(p: StretchPlayerState): List<Any?> = listOf(
        p.moveIndex, p.msIntoMove, p.span?.let { listOf(it.stage.name, it.side, it.startMs, it.lengthMs) }, p.readyRemaining, p.secondsRemaining,
        p.countdownSec, p.countdownMsLeft, rep(p.rep), p.repPhase?.let { listOf(it.first, it.second.name) }, p.elapsedTotalSec, p.isPaused,
        p.isFinished, p.isSecondSide, p.isGettingReady, p.completedMoves, p.progressFraction.toDouble(), p.drainCues().map { listOf(it.atMs, it.words) },
    )

    private val AT: OffsetDateTime = OffsetDateTime.of(2030, 3, 14, 19, 5, 7, 0, ZoneOffset.ofHours(-7))

    private fun players(): List<JsonElement> {
        val r = Random(302)
        val routines = playerRoutines(r)
        return List(260) { i ->
            val (input, routine) = if (i < routines.size) routines[i] else r.pick(routines)
            val start = r.nextInt(routine.moves.size + 5) - 2
            val p = StretchPlayerState(routine, start)
            val ops = mutableListOf<Any?>()
            val steps = mutableListOf<Any?>(snap(p))
            repeat(r.nextInt(5, 30)) {
                val op: List<Any> = when (r.nextInt(14)) {
                    0 -> listOf("pause")
                    1 -> listOf("resume")
                    2 -> listOf("toggle")
                    3 -> listOf("next")
                    4 -> listOf("prev")
                    5 -> listOf("tick")
                    6 -> listOf("advance", p.span?.let { it.endMs - p.msIntoMove } ?: 0L)
                    7 -> listOf("advance", p.schedule?.let { it.totalMs - p.msIntoMove } ?: 0L)
                    8 -> listOf("advance", r.nextInt(120_000).toLong())
                    9 -> listOf("advance", 0L)
                    else -> listOf("advance", r.nextInt(1, 251).toLong())
                }
                when (op[0]) {
                    "pause" -> p.pause()
                    "resume" -> p.resume()
                    "toggle" -> p.togglePause()
                    "next" -> p.skipNext()
                    "prev" -> p.skipPrev()
                    "tick" -> p.tick()
                    else -> p.advance(op[1] as Long)
                }
                ops.add(op)
                steps.add(snap(p))
            }
            val logged = p.createLoggedEvent(at = AT)
            case(
                input + ("start" to start) + ("ops" to ops),
                mapOf("steps" to steps, "line" to LogCodec.encode(Entry(1, AT, logged)), "named" to LogCodec.encode(Entry(2, AT, p.createLoggedEvent("st1", AT)))),
            )
        }
    }

    /** A log a user writes: a program begun, perhaps a workout under way with a lift swapped, and custom routines built and edited. */
    private fun log(r: Random, day: LocalDate): List<String> {
        var state = AppState()
        val lines = mutableListOf<String>()
        var now = day.atTime(7, 0).atOffset(ZoneOffset.ofHours(-8))
        fun emit(events: List<Event>) {
            for (e in events) {
                val entry = Entry(state.lastSeq + 1, now, e)
                lines += LogCodec.encode(entry)
                state = state.apply(entry)
            }
            now = now.plusMinutes(3)
        }
        emit(Commands.setup(Lift.entries.associateWith { r.nextInt(8, 60) * 5 }, r.pick(Programs.all).id))
        if (r.nextBoolean()) {
            emit(Commands.start(state, now))
            state.sessionExercises().firstOrNull()?.let { ex ->
                if (r.nextBoolean()) emit(Commands.swap(state, ex, r.pick(listOf("Leg press", "Calf raise", "Cable row", "Dip", "Good morning", "Curl"))))
                state.sessionExercises().firstOrNull()?.let { emit(Commands.logSet(state, it, 1, 5, it.weight ?: 45, now, emptyMap())) }
            }
        }
        repeat(r.nextInt(4)) {
            emit(Commands.newStretchRoutine(state, r.pick(listOf("Morning", "Hips", "Desk", "Evening")), StretchMoves.ALL.shuffled(r).take(r.nextInt(4))))
            val id = state.customStretches.keys.last()
            repeat(r.nextInt(3)) { emit(Commands.addStretchMove(state, id, r.pick(StretchMoves.ALL).id)) }
            state.customStretches[id]?.moves?.indices?.forEach { if (r.nextBoolean()) emit(Commands.setStretchHold(state, id, it, r.nextInt(1, 61) * 5)) }
        }
        return lines
    }

    private fun routine(x: StretchRoutine): Map<String, Any?> = mapOf(
        "id" to x.id, "name" to x.name, "description" to x.description, "frequency" to x.frequency, "note" to x.note, "custom" to x.custom,
        "goal" to x.goal, "pick" to x.pick, "key" to x.key, "minutes" to x.estimatedMinutes, "total" to x.totalDurationSec,
        "moves" to x.moves.map { listOf(it.id, it.holdSec, it.isDynamic, it.isUnilateral) },
    )

    /** Every routine's key in order, written out whole only where it depends on the log or the day; [routine] cases cover the rest. */
    private fun all(state: AppState?, d: LocalDate): List<Any?> = StretchRoutines.all(state, d).map {
        if (it.custom || it.id == StretchRoutines.ID_AFTER_WORKOUT || state == null) routine(it) else it.key
    }

    private fun routines(): List<JsonElement> {
        val r = Random(303)
        fun case(d: LocalDate, lines: List<String>?, ids: List<String>): JsonElement {
            val state = lines?.let { AppState.fold(it.mapNotNull(LogCodec::decode)) }
            val of = (ids + state?.customStretches?.keys.orEmpty()).associateWith { routine(StretchRoutines.of(it, state, d)) }
            return case(mapOf("date" to d.toString(), "lines" to lines), mapOf("all" to all(state, d), "of" to of))
        }
        val few = listOf(StretchRoutines.ID_AFTER_WORKOUT, StretchRoutines.ID_FLEXIBILITY)
        val dates = listOf(LocalDate.of(2030, 3, 15), LocalDate.of(2030, 3, 16), LocalDate.of(1969, 12, 30), LocalDate.of(1970, 1, 1))
        return listOf(case(LocalDate.of(2030, 3, 14), null, StretchRoutines.IDS.sorted() + listOf("", "nope"))) +
            dates.map { case(it, null, few) } +
            List(30) {
                val d = LocalDate.of(2030, 1, 1).plusDays(r.nextInt(90).toLong())
                case(d, log(r, d), few)
            }
    }

    private val NAMES = listOf(
        "Morning", "Morning", "  Hips  first ", "Desk\treset", "", "   ", "!!!", "After workout", "desk-reset", "Évening flow", "İstanbul",
        "A name well past the forty character limit here", "Sun salutation A", "Routine", "routine_2", "x".repeat(39) + " y",
    )

    private val EDIT_HOLDS = listOf(-5, 0, 1, 4, 5, 6, 30, 45, 299, 300, 301, 600)

    /**
     * A log of custom routines made, edited, logged and deleted, then each stretch command on it in turn. An op's lines are the
     * lines the command writes, each applied before the next op.
     */
    private fun edits(): List<JsonElement> {
        val r = Random(304)
        val at = OffsetDateTime.of(2030, 3, 14, 7, 0, 0, 0, ZoneOffset.ofHours(-8))
        return List(220) {
            var state = AppState()
            val lines = mutableListOf<String>()
            fun emit(events: List<Event>): List<String> = events.map { e ->
                val entry = Entry(state.lastSeq + 1, at, e)
                state = state.apply(entry)
                LogCodec.encode(entry)
            }
            repeat(r.nextInt(4)) {
                lines += emit(Commands.newStretchRoutine(state, r.pick(NAMES), StretchMoves.ALL.shuffled(r).take(r.nextInt(5))))
            }
            if (r.nextInt(3) == 0) {
                lines += emit(listOf(StretchLogged("st$it", at.toString(), r.pick(listOf("morning", "hips_first", "routine", "x")), 60L, emptyList())))
            }
            val before = lines.toList()
            val ops = mutableListOf<Any?>()
            val out = mutableListOf<Any?>()
            repeat(r.nextInt(1, 12)) {
                val custom = state.customStretches.keys.toList()
                val id = if (custom.isNotEmpty() && r.nextInt(5) != 0) r.pick(custom) else r.pick(custom + listOf("nope", StretchRoutines.ID_AFTER_WORKOUT))
                val size = state.customStretches[id]?.moves?.size ?: 2
                fun index() = r.nextInt(size + 2) - 1
                val op: List<Any?> = when (r.nextInt(8)) {
                    0 -> listOf("new", r.pick(NAMES), List(r.nextInt(4)) { listOf(r.pick(StretchMoves.ALL).id, r.pick(EDIT_HOLDS.filter { h -> h in 1..300 })) })
                    1 -> listOf("rename", id, r.pick(NAMES))
                    2 -> listOf("add", id, if (r.nextInt(6) == 0) "nope" else r.pick(StretchMoves.ALL).id)
                    3 -> listOf("remove", id, index())
                    4 -> listOf("move", id, index(), index())
                    5, 6 -> listOf("hold", id, index(), r.pick(EDIT_HOLDS))
                    else -> listOf("delete", id)
                }
                val events = when (op[0]) {
                    "new" -> Commands.newStretchRoutine(
                        state, op[1] as String,
                        (op[2] as List<*>).map { m -> (m as List<*>).let { StretchMoves.of(it[0] as String)!!.copy(holdSec = it[1] as Int) } },
                    )
                    "rename" -> Commands.renameStretchRoutine(state, id, op[2] as String)
                    "add" -> Commands.addStretchMove(state, id, op[2] as String)
                    "remove" -> Commands.removeStretchMove(state, id, op[2] as Int)
                    "move" -> Commands.moveStretchMove(state, id, op[2] as Int, op[3] as Int)
                    "hold" -> Commands.setStretchHold(state, id, op[2] as Int, op[3] as Int)
                    else -> Commands.deleteStretchRoutine(state, id)
                }
                ops.add(op)
                out.add(emit(events))
            }
            case(mapOf("lines" to before, "ops" to ops), out)
        }
    }
}
