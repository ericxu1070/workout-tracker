package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.ChangeKind
import dev.gzclp.tracker.engine.Cycle
import dev.gzclp.tracker.engine.CycleState
import dev.gzclp.tracker.engine.Increments
import dev.gzclp.tracker.engine.LiftState
import dev.gzclp.tracker.engine.Move
import dev.gzclp.tracker.engine.Program
import dev.gzclp.tracker.engine.ProgramDay
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Progression
import dev.gzclp.tracker.engine.Scheme
import dev.gzclp.tracker.engine.Schemes
import dev.gzclp.tracker.engine.Slot
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.stretch.StretchRoutine
import dev.gzclp.tracker.stretch.StretchRoutines
import java.time.Duration
import java.time.OffsetDateTime

data class SetKey(val exercise: String, val tier: Tier, val setIndex: Int)

data class LoggedSet(val event: SetLogged, val ts: OffsetDateTime)

/**
 * The session in progress: its sets come from [day]'s plan or are added freely. [swaps] maps a slot (exercise, tier) to the exercise
 * done in its place this session. Without a [clock] its start is only known at its end, and its sets are top sets.
 */
data class ActiveSession(
    val id: String, val program: Program, val day: ProgramDay, val startedAt: OffsetDateTime, val sets: Map<SetKey, LoggedSet>,
    val swaps: Map<Pair<String, Tier>, String> = emptyMap(),
    val clock: Boolean = true,
)

/**
 * [setTimes] holds when each of [sets] was logged, in the same order. Without a [clock], [startedAt] was given at the end and
 * [setTimes] are estimates: a [top] session's sets are each one exercise's top set, and a [quick] log, which logs from before
 * one-off sets hold, is exercise done off the program, whose program and day are only those due when it was logged.
 */
data class SessionRecord(
    val id: String, val program: Program, val day: ProgramDay, val startedAt: OffsetDateTime, val durationSec: Long, val sets: List<SetLogged>,
    val setTimes: List<OffsetDateTime> = emptyList(),
    val clock: Boolean = true,
) {
    val top: Boolean get() = sets.any { it.sets != null }
    val quick: Boolean get() = !clock && !top

    /** What History calls it: its day's title, or "Quick log" for a quick log, whose day means nothing. */
    val title: String get() = if (quick) "Quick log" else day.title

    /** Seconds from the set before each set (the start, for the first) to that set, by (exercise, tier, set index). */
    val setGaps: Map<Triple<String, String, Int>, Long>
        get() = sets.zip(setTimes).withIndex().associate { (i, p) ->
            Triple(p.first.exercise, p.first.tier, p.first.setIndex) to Duration.between(if (i == 0) startedAt else setTimes[i - 1], p.second).seconds
        }

    /** This workout without the set [c] clears. */
    fun without(c: SetCleared): SessionRecord {
        val keep = sets.indices.filterNot { sets[it].let { x -> x.exercise == c.exercise && x.tier == c.tier && x.setIndex == c.setIndex } }
        return copy(sets = keep.map(sets::get), setTimes = keep.mapNotNull(setTimes::getOrNull))
    }

    /** Seconds the workout ran after its last set was logged; null with no sets. */
    val afterLastSet: Long?
        get() = setTimes.maxOrNull()?.let { Duration.between(it, startedAt.plusSeconds(durationSec)).seconds.coerceAtLeast(0) }
}

/** The cardio session in progress, started at [startedAt]. */
data class CardioRun(val id: String, val activity: String, val name: String, val startedAt: OffsetDateTime)

/** A finished cardio session as its newest `cardio` line has it. */
data class Cardio(
    val id: String, val activity: String, val name: String, val startedAt: OffsetDateTime, val durationSec: Long,
    val distanceM: Int? = null, val rpe: Double? = null, val notes: String? = null,
)

/** A one-off as every reader takes a set: tier custom, its own target, no rest; the fold names its stage after its group, as a quick log's. */
fun OneOff.asSet() = SetLogged(
    id, exercise, Tier.CUSTOM.id, "", setIndex, actualReps, actualReps, 0, weight, false,
    addedLb = addedLb, bodyweightLb = bodyweightLb, left = left, right = right, seconds = seconds, targetSeconds = seconds,
).asHold()

fun SetLogged.asOneOff() = OneOff(sessionId, exercise, setIndex, actualReps, weight, addedLb, bodyweightLb, left, right, seconds)

fun CardioLogged.toCardio() = Cardio(entryId, activity, name, OffsetDateTime.parse(startedAt, LogCodec.TS), durationSec, distanceM, rpe, notes)

/**
 * One exercise as prescribed in a workout. [weight] is null until the user gives its starting weight;
 * [week] is the 0-based cycle week for a cyclic tier. [swappedFrom] is the slot's own exercise when this one stands in for it.
 * [wave] is set for [Tier.CUSTOM] only.
 */
data class Exercise(
    val id: String, val name: String, val tier: Tier, val scheme: Scheme, val weight: Int?, val week: Int? = null, val swappedFrom: String? = null,
    val wave: Wave? = null,
) {
    val key: Pair<String, Tier> get() = id to tier
    val weeks: List<Scheme> get() = wave?.weeks ?: Cycle.weeks
}

fun ProgramDefine.toProgram() = Program(
    program, name, days.map { d -> ProgramDay(d.day, d.title, d.exercises.map { Slot(it.exercise, Tier.CUSTOM, Wave(it.sets, it.reps)) }) }, from,
)

fun Program.toDefine() = ProgramDefine(
    id, name, from!!, days.map { d -> SplitDay(d.id, d.title, d.slots.map { SplitSlot(it.ex, it.wave!!.sets, it.wave.reps) }) },
)

/** A move this version does not know, or a hold out of range, is left out. */
fun StretchRoutineDefine.toRoutine() = StretchRoutine(
    routine, name, "", "",
    moves.mapNotNull { m -> StretchMoves.of(m.move)?.takeIf { m.holdSec in StretchRoutines.HOLD_SEC }?.copy(holdSec = m.holdSec) },
    custom = true,
)

fun StretchRoutine.toDefine() = StretchRoutineDefine(id, name, moves.map { StretchRoutineMove(it.id, it.holdSec) })

/** Everything the app knows, rebuilt by folding the log from the start. */
data class AppState(
    val fiveRm: Map<String, Int> = emptyMap(),
    val programId: String = Programs.GZCLP,
    val moves: Map<String, Move> = Catalog.all.associateBy { it.id },
    val increments: Increments = Increments(),
    /** GZCLP state per (exercise, tier). */
    val gz: Map<Pair<String, Tier>, LiftState> = emptyMap(),
    /** Cycle state per exercise, shared by every cycle program. */
    val cycle: Map<String, CycleState> = emptyMap(),
    /** Custom split state per (exercise, wave key): each sets × reps scheme runs its own cycle. */
    val custom: Map<Pair<String, String>, CycleState> = emptyMap(),
    /** Custom splits by id, in the order first defined. */
    val customPrograms: Map<String, Program> = emptyMap(),
    /** Custom exercise lists per (program, day): T3s for GZCLP, every exercise for cycle programs. */
    val dayLists: Map<Pair<String, String>, List<String>> = emptyMap(),
    /** The id of the day each program does next. By id, so editing a split's days keeps the rotation's place. */
    val next: Map<String, String> = emptyMap(),
    val active: ActiveSession? = null,
    /** Finished sessions, each with at least one set. */
    val sessions: List<SessionRecord> = emptyList(),
    /** One-off sets by id: each id's sets as one record with no clock and no length, in the order first logged. */
    val oneOffs: Map<String, SessionRecord> = emptyMap(),
    /** Weigh-ins by entry id. */
    val bodyWeights: Map<String, BodyWeight> = emptyMap(),
    /** Finished cardio sessions by entry id. */
    val cardio: Map<String, Cardio> = emptyMap(),
    /** At most one cardio session runs, independent of [active]; commands keep the two from overlapping. */
    val cardioActive: CardioRun? = null,
    val exerciseMeta: Map<String, ExerciseMeta> = emptyMap(),
    val stretches: Map<String, StretchLogged> = emptyMap(),
    /** Custom stretch routines by id, in the order first defined. */
    val customStretches: Map<String, StretchRoutine> = emptyMap(),
    val water: Map<String, WaterLogged> = emptyMap(),
    val foodEstimates: Map<String, FoodEstimate> = emptyMap(),
    /** Estimated 1RMs from finished sessions and weight edits, in log order; see [strengthModel]. */
    val strength: StrengthState = StrengthState(),
    /** Exercise ids an [ExerciseRemap] has merged into another. */
    val remappedFrom: Set<String> = emptySet(),
    val lastSeq: Long = 0,
) {
    val started: Boolean get() = fiveRm.isNotEmpty()
    val program: Program get() = programOf(programId)
    val nextDay: ProgramDay get() = rotation(program, next[programId]).first()

    fun programOf(id: String): Program = customPrograms[id] ?: Programs.of(id)

    /** [sessions] and [oneOffs] in time order: every set logged, as lift stats read them. */
    val records: List<SessionRecord> get() = if (oneOffs.isEmpty()) sessions else (sessions + oneOffs.values).sortedBy { it.startedAt }

    /** [p]'s days in rotation order from [dayId] (the first day when null or gone), skipping days with no exercises unless all are empty. */
    fun rotation(p: Program, dayId: String?): List<ProgramDay> {
        val i = p.days.indexOfFirst { it.id == dayId }.coerceAtLeast(0)
        val order = p.days.drop(i) + p.days.take(i)
        return order.filter { slots(p, it).isNotEmpty() }.ifEmpty { order }
    }

    /** Cycle state for [ex]: per exercise in the cycle programs, per (exercise, wave) in custom splits. */
    fun cycleState(ex: String, wave: Wave?): CycleState? = if (wave == null) cycle[ex] else custom[ex to wave.key]

    fun name(id: String): String = moves[id]?.name ?: id
    /** A cycle week's change in [id]'s weight: an assisted move's weight is help, so a heavier week has less of it. */
    fun step(id: String): Int = if (id in Catalog.hold) 0 else increments.step(moves[id]?.lower ?: false).let { if (isAssisted(id, exerciseMeta[id])) -it else it }

    /** The cycle bump for [id], by the same rule as [step]. */
    fun bump(id: String): Int = increments.cycleBump.let { if (isAssisted(id, exerciseMeta[id])) -it else it }

    fun slots(program: Program, day: ProgramDay): List<Slot> {
        if (program.custom) return day.slots
        val custom = dayLists[program.id to day.id]
        return if (program.gzclp) day.slots.filter { it.tier != Tier.T3 } + (custom ?: day.slots.filter { it.tier == Tier.T3 }.map { it.ex }).map { Slot(it, Tier.T3) }
        else custom?.map { Slot(it, Tier.CYCLE) } ?: day.slots
    }

    fun exercise(slot: Slot): Exercise {
        val (id, tier) = slot
        if (tier.cyclic) {
            val c = cycleState(id, slot.wave)
            val weeks = slot.wave?.weeks ?: Cycle.weeks
            return Exercise(id, name(id), tier, weeks[c?.week ?: 0], c?.let { Cycle.weight(it, step(id)) }, c?.week ?: 0, wave = slot.wave)
        }
        val g = gz[id to tier]
        return Exercise(id, name(id), tier, Schemes.of(tier)[g?.stage ?: 0], g?.weight)
    }

    fun exercises(program: Program, day: ProgramDay): List<Exercise> = slots(program, day).map(::exercise)
    fun exercises(day: ProgramDay): List<Exercise> = exercises(program, day)

    /**
     * [ex] as done in the active session: its substitute when swapped, keeping the slot's tier and scheme,
     * suggested at the substitute's last logged weight. The substitute has no progression of its own.
     */
    fun performed(ex: Exercise): Exercise {
        val sub = active?.swaps?.get(ex.key) ?: return ex
        val last = records.asReversed().firstNotNullOfOrNull { s -> s.sets.lastOrNull { it.exercise == sub }?.weight }
        return ex.copy(id = sub, name = name(sub), weight = last, swappedFrom = ex.id)
    }

    /** The active session's exercises as done, swaps applied. */
    fun sessionExercises(): List<Exercise> = active?.let { a -> exercises(a.program, a.day).map(::performed) }.orEmpty()

    fun apply(entry: Entry): AppState {
        val s = copy(lastSeq = maxOf(lastSeq, entry.seq))
        return when (val e = entry.event) {
            is ProgramStart -> s.copy(fiveRm = e.fiveRm, programId = e.program)
            is ProgramChosen -> s.copy(programId = e.program)
            is IncrementsSet -> s.copy(increments = Increments(e.upperStep, e.lowerStep, e.cycleBump))
            is ExerciseDefine -> s.copy(moves = moves + (e.exercise to Move(e.exercise, e.name, e.lower)))
            is DayExercises -> s.copy(dayLists = dayLists + ((e.program to e.day) to e.exercises))
            is ProgramDefine -> {
                val p = e.toProgram()
                if (Programs.all.any { it.id == p.id } || !p.validSplit) return s
                s.copy(customPrograms = customPrograms + (p.id to p), next = repoint(customPrograms[p.id], p))
            }
            is ProgramRemove -> {
                val p = customPrograms[e.program] ?: return s
                s.copy(customPrograms = customPrograms - p.id, programId = if (programId == p.id) p.from!! else programId)
            }
            is ProgressionEvent -> s.progress(e).copy(strength = strength.observeProgression(e, exerciseMeta[e.exercise]))
            is SessionStart -> {
                val program = programOf(e.program)
                program.day(e.day)?.let { s.copy(active = ActiveSession(e.sessionId, program, it, entry.ts, emptyMap(), clock = e.mode != "top" && e.mode != "quick")) } ?: s
            }
            is SetLogged -> {
                val a = active?.takeIf { it.id == e.sessionId } ?: return s
                val tier = Tier.of(e.tier) ?: return s
                val key = SetKey(e.exercise, tier, e.setIndex)
                s.copy(active = a.copy(sets = a.sets + (key to LoggedSet(e.asHold(), a.sets[key]?.ts ?: entry.ts))))
            }
            is ExerciseSwap -> {
                val a = active?.takeIf { it.id == e.sessionId } ?: return s
                val key = e.exercise to (Tier.of(e.tier) ?: return s)
                s.copy(active = a.copy(swaps = if (e.substitute == null) a.swaps - key else a.swaps + (key to e.substitute)))
            }
            is SetCleared -> {
                val tier = Tier.of(e.tier) ?: return s
                val a = active?.takeIf { it.id == e.sessionId }
                    ?: return s.copy(sessions = sessions.mapNotNull { if (it.id == e.sessionId) it.without(e).takeIf { r -> r.sets.isNotEmpty() } else it })
                s.copy(active = a.copy(sets = a.sets - SetKey(e.exercise, tier, e.setIndex)))
            }
            is BodyWeightLogged -> s.copy(bodyWeights = bodyWeights + (e.entryId to BodyWeight(e.entryId, OffsetDateTime.parse(e.at, LogCodec.TS), e.weight)))
            is BodyWeightCleared -> s.copy(bodyWeights = bodyWeights - e.entryId)
            is CardioStart -> s.copy(cardioActive = CardioRun(e.entryId, e.activity, e.name, entry.ts))
            is CardioLogged -> s.copy(
                cardio = cardio + (e.entryId to e.toCardio()),
                cardioActive = cardioActive?.takeIf { it.id != e.entryId },
            )
            is CardioCleared -> s.copy(cardio = cardio - e.entryId, cardioActive = cardioActive?.takeIf { it.id != e.entryId })
            is SessionEdit -> s.copy(
                sessions = sessions.map {
                    if (it.id == e.sessionId) it.copy(durationSec = e.durationSec, startedAt = e.startedAt?.let { t -> OffsetDateTime.parse(t, LogCodec.TS) } ?: it.startedAt)
                    else it
                },
            )
            is SessionEnd -> {
                val a = active?.takeIf { it.id == e.sessionId } ?: return s
                if (a.sets.isEmpty()) return s.copy(active = null)
                val logged = a.sets.values.sortedBy { it.ts }
                val start = if (a.clock) a.startedAt else OffsetDateTime.parse(e.startedAt, LogCodec.TS)
                val record = SessionRecord(a.id, a.program, a.day, start, e.durationSec, logged.map { it.event }, logged.map { it.ts }, a.clock)
                s.copy(
                    active = null,
                    sessions = sessions + record,
                    next = if (e.counts == false || record.quick) next else advanced(a),
                    strength = if (record.quick) strength else strength.observeSets(record.sets, exerciseMeta) { dailyBodyWeight().inEffect(start.toLocalDate()) },
                )
            }
            is SessionDiscard -> if (active?.id == e.sessionId) s.copy(active = null) else s
            is OneOff -> {
                val r = oneOffs[e.id] ?: SessionRecord(e.id, program, nextDay, entry.ts, 0, emptyList(), clock = false)
                val sets = (r.sets.filter { it.setIndex != e.setIndex } + e.asSet()).sortedBy { it.setIndex }
                val stage = sets[0].let { "${sets.size}x${it.left ?: it.seconds ?: it.actualReps}" }
                s.copy(oneOffs = oneOffs + (e.id to r.copy(sets = sets.map { it.copy(stage = stage) }, setTimes = sets.map { r.startedAt })))
            }
            is OneOffCleared -> s.copy(oneOffs = oneOffs - e.id)
            is ExerciseMeta -> s.copy(exerciseMeta = exerciseMeta + (e.exercise to e))
            is StretchLogged -> s.copy(stretches = stretches + (e.id to e))
            is StretchCleared -> s.copy(stretches = stretches - e.id)
            is StretchRoutineDefine -> if (e.routine in StretchRoutines.IDS) s else s.copy(customStretches = customStretches + (e.routine to e.toRoutine()))
            is StretchRoutineRemove -> s.copy(customStretches = customStretches - e.routine)
            is WaterLogged -> s.copy(water = water + (e.id to e))
            is WaterCleared -> s.copy(water = water - e.id)
            is FoodEstimate -> s.copy(foodEstimates = foodEstimates + (e.meal to e))
            is ExerciseRemap -> s.copy(remappedFrom = remappedFrom + e.from)
        }
    }

    /** The rotation after finishing [a]: the day after it in the program as defined now, which a mid-workout edit may have changed. */
    private fun advanced(a: ActiveSession): Map<String, String> {
        val p = customPrograms[a.program.id] ?: a.program
        val i = p.days.indexOfFirst { it.id == a.day.id }
        return if (i < 0) next else next + (p.id to p.days[(i + 1) % p.days.size].id)
    }

    /** [next] once split [old] becomes [new]: the day due next stays due unless deleted, and then the first surviving day after it is. */
    private fun repoint(old: Program?, new: Program): Map<String, String> {
        val at = next[new.id] ?: return next
        if (new.day(at) != null) return next
        val i = old?.days?.indexOfFirst { it.id == at } ?: -1
        val after = if (i < 0) null else (old!!.days.drop(i + 1) + old.days.take(i)).firstOrNull { new.day(it.id) != null }
        return if (after == null) next - new.id else next + (new.id to after.id)
    }

    private fun progress(e: ProgressionEvent): AppState {
        val tier = Tier.of(e.tier) ?: return this
        if (tier.cyclic) {
            val c = CycleState(e.cycleBase ?: return this, (e.cycleWeek ?: 1) - 1)
            if (tier == Tier.CYCLE) return copy(cycle = cycle + (e.exercise to c))
            return copy(custom = custom + ((e.exercise to (e.scheme ?: return this)) to c))
        }
        val kind = ChangeKind.of(e.kind)
        val stage = Schemes.stageIndex(tier, e.toStage)
        val prev = gz[e.exercise to tier]
        val state = when {
            prev == null || kind == ChangeKind.INITIAL || kind == ChangeKind.RESET -> LiftState(e.toWeight, stage, e.toWeight)
            kind == ChangeKind.MANUAL_EDIT -> Progression.manualEdit(prev, e.toWeight).copy(stage = stage)
            else -> prev.copy(weight = e.toWeight, stage = stage)
        }
        val fiveRms = if (e.fiveRm != null && tier == Tier.T1) fiveRm + (e.exercise to e.fiveRm) else fiveRm
        return copy(gz = gz + ((e.exercise to tier) to state), fiveRm = fiveRms)
    }

    companion object {
        fun fold(entries: Iterable<Entry>): AppState = withoutDeleted(remapped(entries.toList())).fold(AppState()) { s, e -> s.apply(e) }
    }
}
