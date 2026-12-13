package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Cycle
import dev.gzclp.tracker.engine.CycleState
import dev.gzclp.tracker.engine.Increments
import dev.gzclp.tracker.engine.Ladders
import dev.gzclp.tracker.engine.LiftState
import dev.gzclp.tracker.engine.Outcome
import dev.gzclp.tracker.engine.Progression
import dev.gzclp.tracker.engine.Schemes
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.engine.e1rm
import dev.gzclp.tracker.engine.rirForSet
import dev.gzclp.tracker.engine.round5
import dev.gzclp.tracker.engine.suggestLoad
import dev.gzclp.tracker.engine.targetRir
import dev.gzclp.tracker.engine.updateEma
import dev.gzclp.tracker.food.Meal
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.BodyWeightCleared
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.CardioCleared
import dev.gzclp.tracker.log.CardioLogged
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.ExerciseMeta
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.Muscles
import dev.gzclp.tracker.log.SessionEnd
import dev.gzclp.tracker.log.SessionStart
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.StrengthState
import dev.gzclp.tracker.log.StretchCleared
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.log.WaterCleared
import dev.gzclp.tracker.log.WaterLog
import dev.gzclp.tracker.log.WaterLogged
import dev.gzclp.tracker.log.bodyweightFactor
import dev.gzclp.tracker.log.calisthenicsProgression
import dev.gzclp.tracker.log.dailyBodyWeight
import dev.gzclp.tracker.log.defaultBodyweightFactor
import dev.gzclp.tracker.log.effectiveLoad
import dev.gzclp.tracker.log.epley
import dev.gzclp.tracker.log.epleyLoad
import dev.gzclp.tracker.log.equipmentOf
import dev.gzclp.tracker.log.harderVariation
import dev.gzclp.tracker.log.isAssisted
import dev.gzclp.tracker.log.isCalisthenics
import dev.gzclp.tracker.log.kcal
import dev.gzclp.tracker.log.kcalText
import dev.gzclp.tracker.log.peer
import dev.gzclp.tracker.log.signedAdded
import dev.gzclp.tracker.log.weightFieldFor
import dev.gzclp.tracker.oracle.EngineCasesB.j
import dev.gzclp.tracker.remind.HabitKind
import dev.gzclp.tracker.remind.HabitModel
import dev.gzclp.tracker.remind.MealTracker
import dev.gzclp.tracker.remind.WeekdayEma
import dev.gzclp.tracker.remind.cachedHabits
import dev.gzclp.tracker.remind.hasStretch
import dev.gzclp.tracker.remind.updateHabitCache
import kotlinx.serialization.json.JsonElement
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.util.Random

/**
 * Seeded inputs and the Kotlin outputs for progression, the cycle, schemes, strength math and load, and for water, habits, the
 * peer and cardio kcal read off folded synthetic logs, one list per `oracle/cases/<name>.json`, written as [EngineCasesB] writes
 * its own. A time of day is `HH:mm:ss` or `HH:mm`. A state case gives the log's lines, and its zone's offset at each instant the
 * habit functions read, so a Dart replay folds the same lines and needs no zone rules.
 */
object EngineCasesA {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf(
        "progression" to ::progression, "cycle" to ::cycle, "schemes" to ::schemes, "round5" to ::round5Cases,
        "strength" to ::strength, "load" to ::load, "water" to ::water,
        "state" to ::state,
    )

    private fun case(input: Map<String, Any?>, out: Any?): JsonElement = j(mapOf("in" to input, "out" to out))

    private fun <T> Random.pick(xs: List<T>): T = xs[nextInt(xs.size)]

    private fun throwing(f: () -> Any?): Any? = try {
        f()
    } catch (_: IndexOutOfBoundsException) {
        "throws"
    } catch (_: IllegalArgumentException) {
        "throws"
    }

    private val edgeInts = listOf(0, 1, -1, 2, 3, 5, 10, 25, 45, 100, -5, -10, Int.MAX_VALUE, Int.MIN_VALUE, Int.MAX_VALUE - 4, Int.MIN_VALUE + 5, 1 shl 30)

    private fun Random.int(): Int = if (nextInt(4) == 0) pick(edgeInts) else nextInt(500) - 50

    private fun lift(s: LiftState) = mapOf("weight" to s.weight, "stage" to s.stage, "cycleStart" to s.cycleStart)

    private fun outcome(o: Outcome): Any = when (o) {
        is Outcome.Change -> mapOf("kind" to o.kind.id, "to" to lift(o.to))
        Outcome.Unchanged -> "unchanged"
        Outcome.NeedsFiveRm -> "needsFiveRm"
    }

    private fun progression(): List<JsonElement> {
        val r = Random(301)
        val out = mutableListOf<JsonElement>()
        fun progress(tier: Tier, s: LiftState, reps: List<Int?>, increment: Int, bump: Int) {
            out += case(
                mapOf("fn" to "progress", "tier" to tier.id, "state" to lift(s), "reps" to reps, "increment" to increment, "bump" to bump),
                throwing { outcome(Progression.progress(tier, s, reps, increment, bump)) },
            )
        }
        fun edit(s: LiftState, weight: Int) {
            out += case(mapOf("fn" to "manualEdit", "state" to lift(s), "weight" to weight), lift(Progression.manualEdit(s, weight)))
        }
        fun fiveRm(f: Int) {
            out += case(
                mapOf("fn" to "fiveRm", "fiveRm" to f),
                mapOf(
                    "t1" to Progression.t1FromFiveRm(f), "t2" to Progression.t2FromFiveRm(f),
                    "cycleBase" to Cycle.baseFromFiveRm(f), "t1Reset" to lift(Progression.t1Reset(f)),
                ),
            )
        }
        for (tier in Tier.entries) {
            val stages = Schemes.of(tier)
            for (stage in -1..stages.size) {
                val s = stages.getOrNull(stage) ?: stages.first()
                val n = s.sets
                val patterns = listOf(
                    emptyList(), List(n) { null }, List(n) { s.reps }, List(n) { s.reps + 1 },
                    List(n) { if (it == n - 1) s.reps - 1 else s.reps }, List(n - 1) { s.reps }, List(n + 1) { s.reps },
                    List(n) { if (it == 0) null else s.reps }, List(n) { if (it == n - 1) Schemes.T3_BUMP_REPS else s.reps },
                    List(n) { if (it == n - 1) Schemes.T3_BUMP_REPS - 1 else s.reps }, List(n) { 0 },
                )
                for (p in patterns) {
                    progress(tier, LiftState(100, stage, 80), p, 5, 15)
                    progress(tier, LiftState(100, stage, 100), p, 10, 0)
                }
            }
        }
        val states = listOf(LiftState(100), LiftState(100, 0, 80), LiftState(100, 1, 100), LiftState(0), LiftState(-5, 2, -5))
        for (w in listOf(0, 1, 2, 3, -1, -2, -3, 97, 98, 102, 103, 1000, Int.MAX_VALUE, Int.MIN_VALUE)) for (s in states) edit(s, w)
        for (f in listOf(0, 1, 3, 5, 6, 7, 100, 135, 225, 315, -100, 1000, Int.MAX_VALUE, Int.MIN_VALUE)) fiveRm(f)
        while (out.size < 1500) {
            when (r.nextInt(10)) {
                0 -> edit(LiftState(r.int(), r.nextInt(3), r.int()), r.int())
                1 -> fiveRm(r.int())
                else -> {
                    val tier = r.pick(Tier.entries)
                    val stages = Schemes.of(tier)
                    val stage = if (r.nextInt(20) == 0) r.nextInt(5) - 1 else r.nextInt(stages.size)
                    val s = stages.getOrNull(stage) ?: stages.first()
                    val reps = List((s.sets + r.nextInt(3) - 1).coerceAtLeast(0)) {
                        if (r.nextInt(8) == 0) null else s.reps + r.nextInt(5) - 2 + if (tier == Tier.T3 && r.nextBoolean()) 10 else 0
                    }
                    progress(tier, LiftState(r.int(), stage, r.int()), reps, r.pick(listOf(5, 10, 2, 0, -5, r.int())), r.pick(listOf(0, 5, 15, -5, r.int())))
                }
            }
        }
        return out
    }

    private val cycleIds: List<String> = listOf<(String) -> Boolean>(
        { id -> id in Catalog.hold }, { id -> id.startsWith("assisted_") },
        { id -> Catalog.all.first { it.id == id }.lower && id !in Catalog.hold }, { id -> id !in Catalog.hold && !id.startsWith("assisted_") },
    ).flatMap { keep -> Catalog.all.map { it.id }.filter(keep).take(3) } + listOf("my_move", "assisted_my_move")

    private val waveKeys = listOf(null, "3x12,10,8", "5x8,6,5", "3x30,40,50", "3x15,12,10", "1x50,1,1", "10x1,2,3", "0x8,6,5", "3x8,6", "abc")

    private fun cycle(): List<JsonElement> {
        val r = Random(302)
        val out = mutableListOf<JsonElement>()
        fun add(id: String, inc: Increments, meta: ExerciseMeta?, base: Int, week: Int, reps: List<Int?>, key: String?, edit: Int) {
            val state = AppState(increments = inc, exerciseMeta = meta?.let { mapOf(id to it) }.orEmpty())
            val step = state.step(id)
            val bump = state.bump(id)
            val weeks = key?.let { Wave.of(it) }?.weeks ?: Cycle.weeks
            val s = CycleState(base, week)
            out += case(
                mapOf(
                    "id" to id, "increments" to listOf(inc.upperStep, inc.lowerStep, inc.cycleBump),
                    "meta" to meta?.let { mapOf("factor" to it.bodyweightFactor, "parent" to it.parent) },
                    "base" to base, "week" to week, "reps" to reps, "wave" to key, "edit" to edit,
                ),
                mapOf(
                    "step" to step, "bump" to bump,
                    "weights" to (-1..3).map { Cycle.weight(CycleState(base, it), step) },
                    "advance" to Cycle.advance(s, reps, bump, weeks)?.let { (k, c) -> mapOf("kind" to k.id, "base" to c.base, "week" to c.week) },
                    "edit" to Cycle.manualEdit(s, edit, step).let { mapOf("base" to it.base, "week" to it.week) },
                ),
            )
        }
        val metas = listOf<(String) -> ExerciseMeta?>(
            { null }, { ExerciseMeta(it, parent = "assisted_pull_up") }, { ExerciseMeta(it, bodyweightFactor = 0.6) }, { ExerciseMeta(it, parent = "bench") },
        )
        for (id in cycleIds) for (m in metas) for (key in listOf(null, "5x8,6,5", "3x30,40,50")) {
            val heavy = (key?.let { Wave.of(it) }?.weeks ?: Cycle.weeks).last()
            for (week in 0..2) add(id, Increments(), m(id), 100, week, List(heavy.sets) { heavy.reps }, key, 97)
            add(id, Increments(), m(id), 100, 2, List(heavy.sets) { if (it == 0) heavy.reps - 1 else heavy.reps }, key, 103)
            add(id, Increments(), m(id), 3, 2, List(heavy.sets) { heavy.reps }, key, 0)
        }
        val incs = listOf(Increments(2, 7, 3), Increments(0, 0, 0), Increments(-5, -10, -5), Increments(Int.MAX_VALUE, Int.MIN_VALUE, Int.MAX_VALUE))
        for (inc in incs) for (id in cycleIds) add(id, inc, null, 50, 1, listOf(12, 12, 12), null, 55)
        while (out.size < 1500) {
            val id = if (r.nextInt(5) == 0) r.pick(Catalog.all).id else r.pick(cycleIds)
            val inc = if (r.nextInt(3) == 0) Increments(r.int(), r.int(), r.int()) else Increments()
            val key = r.pick(waveKeys)
            val heavy = (key?.let { Wave.of(it) }?.weeks ?: Cycle.weeks).last()
            val reps = List((heavy.sets + r.nextInt(3) - 1).coerceAtLeast(0)) { if (r.nextInt(8) == 0) null else heavy.reps + r.nextInt(5) - 2 }
            add(id, inc, r.pick(metas)(id), r.int(), r.nextInt(5) - 1, reps, key, r.int())
        }
        return out
    }

    private fun schemes(): List<JsonElement> {
        val r = Random(303)
        val out = mutableListOf<JsonElement>()
        for (t in Tier.entries) {
            out += case(
                mapOf("fn" to "of", "tier" to t.id),
                mapOf(
                    "schemes" to Schemes.of(t).map { listOf(it.sets, it.reps, it.amrap, it.label, it.display) },
                    "targetRir" to targetRir(t), "rest" to t.defaultRestSec, "label" to t.label,
                ),
            )
        }
        val labels = Tier.entries.flatMap { Schemes.of(it) }.map { it.label }.distinct() + listOf("", "zz", "5x3", "3x10+", "3X10", " 3x10")
        for (t in Tier.entries) for (l in labels) out += case(mapOf("fn" to "stageIndex", "tier" to t.id, "label" to l), Schemes.stageIndex(t, l))
        fun wave(key: String) {
            out += case(
                mapOf("fn" to "wave", "key" to key),
                Wave.of(key)?.let {
                    mapOf("sets" to it.sets, "reps" to it.reps, "key" to it.key, "display" to it.display, "valid" to it.valid, "weeks" to it.weeks.map { s -> s.label })
                },
            )
        }
        val keys = listOf(
            "5x8,6,5", "3x12,10,8", "3x30,40,50", "11x8,6,5", "10x8,6,5", "0x8,6,5", "3x51,1,1", "3x50,1,1", "3x0,1,1", "3x8,6", "3x8,6,5,4",
            "x8,6,5", "3x", "3", "", "+3x8,6,5", "3x+8,6,5", "٣x8,6,5", "3x8,,5", "3x8,6,5x", "3x 8,6,5", " 3x8,6,5", "10x1,50,25",
            "2147483648x1,1,1", "3x8,6,5,", "-3x8,6,5", "3x-8,6,5", "03x08,06,05", "3x8x6,5", "3X8,6,5", "3x٨,6,5",
        )
        for (k in keys) wave(k)
        for (n in listOf(Int.MIN_VALUE, -1, 0, 1, 5, 6, 10, 11, 50, Int.MAX_VALUE)) out += case(mapOf("fn" to "restSec", "reps" to n), Wave.restSec(n))
        while (out.size < 1000) {
            val sets = if (r.nextInt(8) == 0) r.int() else r.nextInt(13) - 1
            val reps = List(r.pick(listOf(3, 3, 3, 2, 4, 0))) { if (r.nextInt(10) == 0) r.int() else r.nextInt(56) - 2 }
            wave("${sets}x${reps.joinToString(",")}")
        }
        return out
    }

    private fun round5Cases(): List<JsonElement> {
        val r = Random(304)
        val xs = mutableListOf(
            0.0, -0.0, 2.5, -2.5, 7.5, -7.5, 12.5, -12.5, 2.4999999999999996, -2.4999999999999996, 2.5000000000000004, -2.5000000000000004,
            Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY, Double.MAX_VALUE, -Double.MAX_VALUE, Double.MIN_VALUE,
            1.07374182375E10, -1.07374182425E10, 1.07374182425E10, 1e10, -1e10,
        )
        for (k in -40..40) {
            xs += k * 2.5
            xs += Math.nextUp(k * 2.5)
            xs += Math.nextDown(k * 2.5)
        }
        while (xs.size < 1000) {
            xs += when (r.nextInt(3)) {
                0 -> (r.nextInt(8000) - 4000) * 2.5
                1 -> r.nextDouble() * 2000 - 1000
                else -> (r.nextInt(20000) - 10000) / 4.0
            }
        }
        return xs.map { x -> case(mapOf("lb" to x), throwing { round5(x) }) }
    }

    private fun strength(): List<JsonElement> {
        val r = Random(305)
        val out = mutableListOf<JsonElement>()
        fun add(input: Map<String, Any?>, f: () -> Any?) {
            out += case(input, throwing(f))
        }
        val loads = listOf(0.0, -0.0, -5.0, 1e-9, 2.5, 45.0, 100.0, 225.0, 1e300, Double.MAX_VALUE, Double.POSITIVE_INFINITY, Double.NaN)
        val reps = listOf(Int.MIN_VALUE, -1, 0, 1, 2, 11, 12, 13, 30, Int.MAX_VALUE)
        val rirs = listOf(-2.0, -1.0, 0.0, 0.5, 1.0, 2.0, 3.0, 10.0, Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY)
        for (l in loads) for (n in reps) {
            add(mapOf("fn" to "e1rm", "load" to l, "reps" to n, "rir" to null)) { e1rm(l, n) }
            add(mapOf("fn" to "epley", "load" to l, "reps" to n)) { epley(l, n) }
        }
        for (n in reps) for (q in rirs) {
            add(mapOf("fn" to "e1rm", "load" to 100.0, "reps" to n, "rir" to q)) { e1rm(100.0, n, q) }
            add(mapOf("fn" to "suggestLoad", "e1rm" to 200.0, "reps" to n, "rir" to q)) { suggestLoad(200.0, n, q) }
        }
        for (l in loads) add(mapOf("fn" to "suggestLoad", "e1rm" to l, "reps" to 5, "rir" to 2.0)) { suggestLoad(l, 5, 2.0) }
        for (e in listOf(0, 1, 100, -100, Int.MAX_VALUE, Int.MIN_VALUE)) for (n in reps) {
            add(mapOf("fn" to "epleyInt", "weight" to e, "reps" to n)) { epley(e, n) }
            add(mapOf("fn" to "epleyLoad", "e1rm" to e, "reps" to n)) { epleyLoad(e, n) }
        }
        val emaValues = listOf(null, 0.0, -1.0, 100.0, 200.0, Double.NaN, Double.POSITIVE_INFINITY)
        for (c in emaValues) for (o in listOf(0.0, -1.0, 50.0, 100.0, 150.0, Double.NaN, Double.POSITIVE_INFINITY)) {
            add(mapOf("fn" to "updateEma", "current" to c, "observation" to o, "up" to null, "down" to null)) { updateEma(c, o) }
        }
        for (rpe in listOf(null, 0.0, 6.5, 10.0, 11.0, -1.0, Double.NaN)) for (amrap in listOf(false, true)) for (missed in listOf(false, true)) {
            add(mapOf("fn" to "rirForSet", "rpe" to rpe, "amrap" to amrap, "missed" to missed)) { rirForSet(rpe, amrap, missed) }
        }
        val stages = listOf("3x10", "5x3+", "10x1+", "12x13", "a3x5b", "x5", "3x", "99999999999x7", "3x99999999999", "1x0", "٣x5", "5x٣", "", "3X10", "3x10+5")
        for (st in stages) for (t in listOf(null, "t1", "t3", "cycle", "custom", "zz")) {
            add(mapOf("fn" to "prescribedReps", "stage" to st, "tier" to t)) { StrengthState.parsePrescribedReps(st, t) }
        }
        fun rd(): Double = if (r.nextInt(6) == 0) r.pick(loads) else (r.nextInt(80000) - 10000) / 100.0
        while (out.size < 1500) {
            val n = if (r.nextInt(5) == 0) r.pick(reps) else r.nextInt(16) - 1
            when (r.nextInt(6)) {
                0 -> rd().let { l -> r.nextInt(6).toDouble().let { q -> add(mapOf("fn" to "e1rm", "load" to l, "reps" to n, "rir" to q)) { e1rm(l, n, q) } } }
                1 -> rd().let { e -> (r.nextInt(9) / 2.0).let { q -> add(mapOf("fn" to "suggestLoad", "e1rm" to e, "reps" to n, "rir" to q)) { suggestLoad(e, n, q) } } }
                2 -> {
                    val c = if (r.nextInt(5) == 0) null else rd()
                    val o = rd()
                    val up = r.nextDouble()
                    val down = r.nextDouble()
                    add(mapOf("fn" to "updateEma", "current" to c, "observation" to o, "up" to up, "down" to down)) { updateEma(c, o, up, down) }
                }
                3 -> rd().let { l -> add(mapOf("fn" to "epley", "load" to l, "reps" to n)) { epley(l, n) } }
                4 -> r.int().let { e -> add(mapOf("fn" to "epleyLoad", "e1rm" to e, "reps" to n)) { epleyLoad(e, n) } }
                else -> (if (r.nextBoolean()) null else r.nextInt(21) / 2.0).let { rpe ->
                    val amrap = r.nextBoolean()
                    val missed = r.nextBoolean()
                    add(mapOf("fn" to "rirForSet", "rpe" to rpe, "amrap" to amrap, "missed" to missed)) { rirForSet(rpe, amrap, missed) }
                }
            }
        }
        return out
    }

    private val loadIds = Catalog.all.map { it.id } + listOf(
        "Assisted_Pull-Up", " push_up ", "weighted_assisted_dip", "assisted_weighted_dip", "cable_kickback", "towel_row", "my-leg curl",
        "EZ bar curl", "İnverted_row", "", "x", "bw_dip", "rdl", "PULL_UP", "assisted_x", "assisted_push_up", "assisted_chin_up",
        "assisted_inverted_row", "assisted_muscle_up", "pistol_squat", "muscle_up", "push-up", "Push_Up",
    )

    private fun metaJson(m: ExerciseMeta?) = m?.let { mapOf("factor" to it.bodyweightFactor, "parent" to it.parent) }

    private fun load(): List<JsonElement> {
        val r = Random(306)
        val out = mutableListOf<JsonElement>()
        for (id in loadIds) {
            out += case(
                mapOf("fn" to "id", "id" to id),
                mapOf(
                    "step" to Ladders.step(id), "ladder" to Ladders.of(id), "next" to Ladders.next(id), "factor" to defaultBodyweightFactor(id),
                    "calisthenics" to isCalisthenics(id), "equipment" to equipmentOf(id).label, "harder" to harderVariation(id), "assisted" to isAssisted(id),
                    "muscles" to Muscles.of(id)?.let { t -> mapOf("primary" to t.primary.map { it.name }, "secondary" to t.secondary.map { it.name }) },
                ),
            )
        }
        val weights = listOf(0.0, -0.0, 2.5, -2.5, 25.0, -25.0, 45.0, 180.0, 1e9, Double.NaN)
        fun meta(id: String): ExerciseMeta? = when (r.nextInt(5)) {
            0 -> ExerciseMeta(id, bodyweightFactor = r.pick(listOf(0.0, 0.5, 0.65, 1.0, -1.0, 1.5)))
            1 -> ExerciseMeta(id, parent = r.pick(loadIds))
            2 -> ExerciseMeta(id, bodyweightFactor = r.nextInt(11) / 10.0, parent = r.pick(loadIds))
            else -> null
        }
        while (out.size < 1500) {
            val id = r.pick(loadIds)
            val m = meta(id)
            if (r.nextInt(4) == 0) {
                val reps = List(r.nextInt(6)) { r.pick(listOf(0, 5, 8, 11, 12, 13, 15, -1)) }
                val sets = reps.mapIndexed { i, n -> SetLogged("s", id, "custom", "", i, n, n, 0, 0, false) }
                val p = calisthenicsProgression(id, sets, m)
                out += case(mapOf("fn" to "calisthenics", "id" to id, "meta" to metaJson(m), "reps" to reps), p.suggestion)
                continue
            }
            val w = if (r.nextInt(4) == 0) r.pick(weights) else (r.nextInt(2000) - 400) / 4.0
            val added = if (r.nextInt(3) == 0) null else if (r.nextInt(4) == 0) r.pick(weights) else (r.nextInt(400) - 200) / 4.0
            val bw = if (r.nextInt(4) == 0) null else if (r.nextInt(5) == 0) r.pick(weights) else (r.nextInt(1600) + 800) / 8.0
            out += case(
                mapOf("fn" to "load", "id" to id, "meta" to metaJson(m), "weight" to w, "added" to added, "bodyweight" to bw),
                mapOf(
                    "effective" to effectiveLoad(id, w, added, bw, m), "field" to throwing { weightFieldFor(id, w, bw, m) },
                    "factor" to bodyweightFactor(id, m), "signed" to signedAdded(id, w, m), "assisted" to isAssisted(id, m),
                ),
            )
        }
        return out
    }

    private fun hms(t: LocalTime) = "%02d:%02d:%02d".format(t.hour, t.minute, t.second)
    private fun hhmm(t: LocalTime) = "%02d:%02d".format(t.hour, t.minute)

    private fun water(): List<JsonElement> {
        val r = Random(307)
        val out = mutableListOf<JsonElement>()
        fun recommended(w: Double?, lift: Long, cardio: Long) {
            out += case(mapOf("fn" to "recommendedMl", "weightLb" to w, "liftSec" to lift, "cardioSec" to cardio), WaterLog.recommendedMl(w, lift, cardio))
        }
        val bodies = listOf(null, 0.0, -180.0, 180.0, 1e-9, Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY, 1e300, 220.46226218487757, 2000.0, 167.0, 168.0)
        val active = listOf(0L to 0L, 3600L to 0L, 0L to 3600L, 5400L to 7200L, -3600L to 0L, Long.MAX_VALUE to 0L, 0L to Long.MIN_VALUE, 36_000_000_000_000_000L to 1L, 360L to 0L, 0L to 179L)
        for (w in bodies) for ((l, c) in active) recommended(w, l, c)
        fun pace(now: LocalTime, goal: Int, wake: LocalTime, hours: Int, intake: Int, last: LocalTime?, threshold: Int, interval: Long) {
            out += case(
                mapOf(
                    "fn" to "pace", "now" to hms(now), "goalMl" to goal, "wake" to hms(wake), "activeHours" to hours, "intakeMl" to intake,
                    "last" to last?.let(::hms), "thresholdMl" to threshold, "intervalMin" to interval,
                ),
                mapOf(
                    "expected" to WaterLog.expectedIntakeMl(now, goal, wake, hours),
                    "deficit" to WaterLog.intakeDeficitMl(intake, now, goal, wake, hours),
                    "remind" to WaterLog.shouldRemind(intake, now, goal, wake, last, hours, threshold, interval),
                    "remindDefaults" to WaterLog.shouldRemind(intake, now, goal, wake, last),
                ),
            )
        }
        val wakes = listOf(LocalTime.of(7, 0), LocalTime.of(23, 0), LocalTime.MIDNIGHT, LocalTime.of(10, 30, 15))
        for (wake in wakes) for (s in listOf(-60L, -1L, 0L, 59L, 60L, 3600L, 14 * 3600L - 1, 14 * 3600L, 14 * 3600L + 59, 14 * 3600L + 60, 86399L)) {
            val now = wake.plusSeconds(s)
            for (hours in listOf(14, 0, -1, 24, 30)) pace(now, 2500, wake, hours, 0, null, 500, 90)
            for (last in listOf(null, now.minusSeconds(89 * 60 + 59), now.minusMinutes(90), now, now.plusMinutes(1))) pace(now, 2500, wake, 14, 100, last, 500, 90)
            for (goal in listOf(0, -100, Int.MAX_VALUE, Int.MIN_VALUE)) pace(now, goal, wake, 14, Int.MIN_VALUE, null, 500, 90)
        }
        while (out.size < 1500) {
            if (r.nextInt(5) == 0) {
                recommended(if (r.nextInt(6) == 0) r.pick(bodies) else 90.0 + r.nextInt(3000) / 10.0, r.nextInt(3 * 3600).toLong(), r.nextInt(3 * 3600).toLong())
                continue
            }
            val wake = LocalTime.ofSecondOfDay(r.nextInt(86400).toLong())
            val now = LocalTime.ofSecondOfDay(r.nextInt(86400).toLong())
            val last = if (r.nextInt(3) == 0) null else now.minusSeconds(r.nextInt(200 * 60).toLong() - 1800)
            pace(
                now, if (r.nextInt(5) == 0) r.int() else 1500 + 100 * r.nextInt(40), wake, if (r.nextInt(5) == 0) r.nextInt(30) - 3 else 14,
                if (r.nextInt(5) == 0) r.int() else r.nextInt(4000), last, if (r.nextInt(4) == 0) r.int() else 500, if (r.nextInt(4) == 0) r.nextInt(200).toLong() - 20 else 90,
            )
        }
        return out
    }

    private val zones: List<ZoneId> = listOf(
        ZoneOffset.UTC, ZoneId.of("America/Los_Angeles"), ZoneId.of("Europe/London"), ZoneId.of("America/Los_Angeles"), ZoneOffset.ofHoursMinutes(5, 30),
        ZoneId.of("Pacific/Kiritimati"), ZoneOffset.ofHours(-12), ZoneId.of("Australia/Lord_Howe"),
    )

    private val badTimes = listOf("not a time", "", "2030-13-01T08:00:00Z", "2030-03-04 08:00:00Z", "2030-03-04T08:00:00", "2030-03-04T08:00Z")

    private val cardioActivities = Activities.all.map { it.id }.take(8) + listOf("other", "unknown_sport")

    /** A folded synthetic log of weigh-ins, stretches, water, cardio and sessions in [zone], and meal photos, around [start]. */
    private class Scenario(
        val zone: ZoneId, val start: LocalDate, val span: Int, val lines: List<String>, val state: AppState, val meals: List<Meal>,
        val days: List<LocalDate>, val logAts: List<OffsetDateTime>,
    ) {
        fun input(extra: Map<String, Any?>): Map<String, Any?> {
            val instants = state.bodyWeights.values.map { it.at.toInstant() } + meals.map { it.at.toInstant() } +
                state.stretches.values.mapNotNull { runCatching { OffsetDateTime.parse(it.at, LogCodec.TS).toInstant() }.getOrNull() }
            return mapOf(
                "zone" to zone.id, "lines" to lines, "meals" to meals.map { LogCodec.TS.format(it.at) },
                "offsets" to instants.distinct().sortedBy { it.epochSecond }.associate { it.epochSecond.toString() to zone.rules.getOffset(it).totalSeconds },
                "days" to days.map { it.toString() },
            ) + extra
        }
    }

    private fun Random.scenario(): Scenario {
        val zone = pick(zones)
        val t0 = Instant.parse("2019-01-01T00:00:00Z").plusSeconds(nextInt(3 * 365 * 86_400).toLong())
        val near = if (nextInt(3) != 0) zone.rules.nextTransition(t0)?.instant else null
        val start = (near ?: t0).atZone(zone).toLocalDate().minusDays(nextInt(20).toLong())
        val span = 1 + nextInt(if (nextInt(4) == 0) 60 else 21)
        fun zoned(day: Int, minute: Int): ZonedDateTime {
            val local = start.plusDays(day.toLong()).atStartOfDay().plusMinutes(minute.toLong()).withSecond(if (nextInt(4) == 0) nextInt(60) else 0)
            val z = ZonedDateTime.of(local, zone)
            return if (nextBoolean()) z.withLaterOffsetAtOverlap() else z
        }
        fun reoffset(t: ZonedDateTime): OffsetDateTime =
            if (nextInt(3) == 0) t.toOffsetDateTime() else t.toOffsetDateTime().withOffsetSameInstant(ZoneOffset.ofTotalSeconds((nextInt(53) - 24) * 1800))
        fun stamp(t: OffsetDateTime) = LogCodec.TS.format(t)
        fun some(prefix: String, n: Int) = "$prefix${nextInt(maxOf(1, n))}"
        val logAts = List(2) { reoffset(zoned(nextInt(span), nextInt(1440))) }
        val blocks = mutableListOf<Pair<ZonedDateTime, List<Event>>>()
        for (at in logAts) if (nextBoolean()) blocks += at.atZoneSameInstant(zone) to listOf(WaterLogged("wt${at.toEpochSecond()}", stamp(at), 250))
        if (nextInt(4) == 0) blocks += logAts[0].atZoneSameInstant(zone) to listOf(WaterLogged("wt${logAts[0].toEpochSecond()}_1", stamp(logAts[0]), 100))
        repeat(nextInt(if (nextInt(5) == 0) 6 else 30)) { n ->
            val t = zoned(nextInt(span), nextInt(1440))
            val at = reoffset(t)
            blocks += t to when (nextInt(15)) {
                0, 1 -> listOf(BodyWeightLogged(some("w", n), stamp(at), 100.0 + nextInt(2000) / 10.0))
                2 -> listOf(BodyWeightCleared(some("w", n)))
                3, 4 -> listOf(StretchLogged(some("s", n), if (nextInt(8) == 0) pick(badTimes) else stamp(at), pick(listOf("full", "hips")), nextInt(1800).toLong()))
                5 -> listOf(StretchCleared(some("s", n)))
                6, 7, 8 -> listOf(WaterLogged(some("wt", n), if (nextInt(10) == 0) pick(badTimes) else stamp(at), pick(listOf(250, 500, 0, -100, 330, nextInt(2000), Int.MAX_VALUE))))
                9 -> listOf(WaterCleared(some("wt", n)))
                10, 11 -> listOf(
                    CardioLogged(
                        some("c", n), pick(cardioActivities), "Cardio", stamp(at), pick(listOf(1800L, 600L, 0L, nextInt(7200).toLong(), 10_000_000_000L)),
                        if (nextInt(4) == 0) null else nextInt(30_000),
                    ),
                )
                12 -> listOf(CardioCleared(some("c", n)))
                else -> {
                    val id = "x$n"
                    listOf(
                        SessionStart(id, "gzclp", "A1"),
                        SetLogged(id, "squat", "t1", "5x3+", 0, 3, 5, 100, 100, true),
                        SessionEnd(id, "gzclp", "A1", stamp(at), pick(listOf(3600L, 2700L, 0L, nextInt(9000).toLong(), 10_000_000_000L))),
                    )
                }
            }
        }
        var seq = 0L
        val lines = blocks.sortedBy { it.first.toInstant() }.flatMap { (t, events) ->
            events.mapIndexed { k, e -> LogCodec.encode(Entry(++seq, t.plusSeconds(k.toLong()).toOffsetDateTime(), e)) }
        }
        val state = AppState.fold(lines.mapNotNull { LogCodec.decode(it) })
        val meals = List(nextInt(if (nextInt(4) == 0) 3 else 15)) { Meal(File("m$it.jpg"), reoffset(zoned(nextInt(span), nextInt(1440)))) }
        val days = (listOf(-1, 0, span - 1, span) + List(4) { nextInt(span) }).distinct().map { start.plusDays(it.toLong()) }
        return Scenario(zone, start, span, lines, state, meals, days, logAts)
    }

    private fun emaJson(e: WeekdayEma) = mapOf("mean" to e.mean.toList(), "n" to e.n.toList(), "allMean" to e.allMean, "allN" to e.allN)

    private fun trackerJson(t: MealTracker) = mapOf(
        "slots" to t.slots.entries.sortedBy { it.key }.associate { (d, s) -> d.value.toString() to s.map { listOf(it.mean, it.n, it.lastDate.toString()) } },
        "totalCount" to t.totalCount,
    )

    private fun <T> cached(s: Scenario, f: () -> T): T = try {
        updateHabitCache(s.state, s.meals, s.zone)
        f()
    } finally {
        cachedHabits = HabitModel()
    }

    private fun state(): List<JsonElement> {
        val r = Random(308)
        return List(300) {
            val s = r.scenario()
            val water = water(r, s)
            val body = body(r, s)
            case(s.input(water.first + body.first), mapOf("habits" to habits(s), "water" to water.second, "body" to body.second))
        }
    }

    private fun habits(s: Scenario): Map<String, Any?> {
        val model = cached(s) { cachedHabits }
        return mapOf(
            "weighIn" to emaJson(model.weighIn), "stretch" to emaJson(model.stretch), "meals" to trackerJson(model.meals),
            "count" to HabitKind.entries.map { model.count(it) },
            "predict" to s.days.map { d -> HabitKind.entries.map { k -> model.predict(k, d).map(::hhmm) } },
            "hasStretch" to s.days.map { s.state.hasStretch(it, s.zone) },
            "wake" to cached(s) { s.days.map { hhmm(WaterLog.predictedWakeTime(it)) } },
        )
    }

    private fun water(r: Random, s: Scenario): Pair<Map<String, Any?>, Map<String, Any?>> {
        val overrides = s.days.map { if (r.nextInt(3) == 0) r.pick(listOf(500, 3000, 0, -1)) else null }
        val logs = s.logAts.map { at -> listOf(r.pick(listOf(250, 0, -5, 1000)), LogCodec.TS.format(at), if (r.nextInt(4) == 0) "given" else null) }
        val reminds = List(6) {
            val now = s.start.plusDays(r.nextInt(s.span + 2).toLong() - 1).atTime(LocalTime.ofSecondOfDay(r.nextInt(86400).toLong()))
                .atOffset(ZoneOffset.ofTotalSeconds((r.nextInt(53) - 24) * 1800))
            val last = when (r.nextInt(4)) {
                0 -> null
                1 -> now.minusDays(1)
                else -> now.minusSeconds(r.nextInt(200 * 60).toLong() - 1800).withOffsetSameInstant(ZoneOffset.ofTotalSeconds((r.nextInt(53) - 24) * 1800))
            }
            now to last
        }
        return mapOf(
            "overrides" to overrides, "logs" to logs,
            "reminds" to reminds.map { (now, last) -> listOf(LogCodec.TS.format(now), last?.let { LogCodec.TS.format(it) }) },
        ) to mapOf(
            "recommended" to s.days.map { WaterLog.recommendedMl(s.state, it) },
            "goal" to s.days.zip(overrides).map { (d, o) -> WaterLog.goalMl(s.state, d, o) },
            "entries" to s.days.map { d -> WaterLog.entriesForDay(s.state, d).map { it.id } },
            "all" to WaterLog.entriesForDay(s.state).map { it.id },
            "total" to s.days.map { WaterLog.totalMlForDay(s.state, it) },
            "log" to logs.map { (ml, at, id) ->
                WaterLog.logWater(s.state, ml as Int, OffsetDateTime.parse(at as String, LogCodec.TS), id as String?).map {
                    (it as WaterLogged).let { w -> listOf(w.id, w.at, w.ml) }
                }
            },
            "remind" to cached(s) { reminds.map { (now, last) -> WaterLog.shouldRemind(s.state, now, lastRemindedAt = last) } },
            "formatVolume" to WaterLog.formatVolume(s.lines.size),
        )
    }

    private fun body(r: Random, s: Scenario): Pair<Map<String, Any?>, Map<String, Any?>> {
        val daily = s.state.dailyBodyWeight()
        val peers = List(3) { listOf(r.nextBoolean(), if (r.nextInt(3) == 0) null else r.pick(listOf(1990, 2010, 1900, Int.MIN_VALUE)), s.days[r.nextInt(s.days.size)].toString()) }
        val week = s.days.first()..s.days.first().plusDays(6)
        return mapOf("peers" to peers, "week" to listOf(week.start.toString(), week.endInclusive.toString())) to mapOf(
            "peer" to peers.map { (female, year, today) ->
                s.state.peer(female as Boolean, year as Int?, LocalDate.parse(today as String))?.let { mapOf("female" to it.female, "bodyKg" to it.bodyKg, "age" to it.age) }
            },
            "kcal" to s.state.cardio.entries.map { (id, c) -> listOf(id, c.kcal(daily)) },
            "kcalText" to kcalText(s.state.cardio.values.toList(), daily),
            "kcalTextWeek" to kcalText(s.state.cardio.values.filter { it.startedAt.toLocalDate() in week }, daily),
        )
    }
}
