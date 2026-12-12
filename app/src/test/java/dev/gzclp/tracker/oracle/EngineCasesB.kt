package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.Activity
import dev.gzclp.tracker.engine.Met
import dev.gzclp.tracker.engine.Mets
import dev.gzclp.tracker.engine.NormLift
import dev.gzclp.tracker.engine.Norms
import dev.gzclp.tracker.engine.Peer
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Warmup
import dev.gzclp.tracker.log.Cardio
import dev.gzclp.tracker.log.STANDING_DAYS
import dev.gzclp.tracker.log.Standing
import dev.gzclp.tracker.log.inEffect
import dev.gzclp.tracker.log.kcal
import dev.gzclp.tracker.log.kcalText
import dev.gzclp.tracker.log.overall
import dev.gzclp.tracker.log.standing
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.Random
import java.util.TreeMap
import kotlin.math.exp
import kotlin.math.ln

/**
 * Seeded inputs and the Kotlin outputs for the plates, warm-up, norms, METs and activities functions, one list per
 * `oracle/cases/<name>.json`. A double that is not finite is written as its string, since JSON has no NaN.
 */
object EngineCasesB {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf(
        "plates" to ::plates, "warmup" to ::warmup,
        "norms" to ::norms, "norms_meta" to ::normsMeta, "standing" to ::standingCases, "overall" to ::overallCases,
        "mets" to ::mets, "mets_kcal" to ::metsKcal, "cardio_kcal" to ::cardioKcal, "kcal_text" to ::kcalTextCases,
        "activities_all" to ::activitiesAll, "activities_of" to ::activitiesOf, "activities_search" to ::search, "activities_typed" to ::typed,
    )

    /** One case per line, ASCII only: every other char is a `\u` escape, so a lone surrogate survives the file. */
    fun text(cases: List<JsonElement>): String = buildString {
        cases.joinToString(",\n", "[\n", "\n]\n").forEach { if (it.code < 0x7f) append(it) else append("\\u%04x".format(it.code)) }
    }

    fun j(x: Any?): JsonElement = when (x) {
        null -> JsonNull
        is JsonElement -> x
        is Double -> if (x.isFinite()) JsonPrimitive(x) else JsonPrimitive(x.toString())
        is Number -> JsonPrimitive(x)
        is String -> JsonPrimitive(x)
        is Boolean -> JsonPrimitive(x)
        is Map<*, *> -> JsonObject(x.entries.associate { (k, v) -> k.toString() to j(v) })
        is List<*> -> JsonArray(x.map(::j))
        is Pair<*, *> -> JsonArray(listOf(j(x.first), j(x.second)))
        else -> error("no JSON for ${x::class}")
    }

    private fun case(input: Map<String, Any?>, out: Any?): JsonElement = j(mapOf("in" to input, "out" to out))

    private fun <T> Random.pick(xs: List<T>): T = xs[nextInt(xs.size)]
    private fun Random.between(lo: Double, hi: Double): Double = lo + nextDouble() * (hi - lo)

    private fun throwing(f: () -> Double): Any = try {
        f()
    } catch (_: IndexOutOfBoundsException) {
        "throws"
    }

    private fun plates(): List<JsonElement> {
        val r = Random(101)
        val out = mutableListOf<JsonElement>()
        fun add(bar: Int?, pairs: Map<Double, Int>?, target: Int) {
            val p = when {
                bar == null -> Plates()
                pairs == null -> Plates(bar = bar)
                else -> Plates(bar, pairs)
            }
            val round = p.round(target)
            val side = p.perSide(round)
            out += case(
                mapOf("bar" to bar, "pairs" to pairs, "target" to target),
                mapOf("round" to round, "perSide" to side, "labels" to side?.map(Plates::label), "exact" to p.perSide(target)),
            )
        }
        for (t in listOf(0, -1, -45, 44, 45, 46, 47, 50, 52, 53, 135, 137, 225, 315, 405, 999, 100_000, 1_000_000_000, -1_000_000_000)) {
            add(null, null, t)
            add(33, null, t)
            add(45, emptyMap(), t)
            add(0, Plates.SIZES.associateWith { 0 }, t)
            add(20, mapOf(45.0 to 1, 2.5 to 3, 1.25 to 4), t)
        }
        val bars = listOf(0, 15, 20, 25, 33, 35, 45, 55)
        while (out.size < 3000) {
            val bar = if (r.nextInt(4) == 0) r.nextInt(120) - 10 else r.pick(bars)
            val pairs = if (r.nextInt(10) == 0) null else Plates.SIZES.filter { r.nextInt(5) != 0 }.associateWith { if (r.nextInt(3) == 0) 0 else r.nextInt(5) }
            val target = when (r.nextInt(6)) {
                0 -> bar - r.nextInt(60)
                1 -> r.nextInt(2_000_000) - 1_000_000
                2 -> bar + 1 + 2 * r.nextInt(300)
                else -> r.nextInt(900)
            }
            add(bar, pairs, target)
        }
        return out
    }

    private fun warmup(): List<JsonElement> {
        val r = Random(102)
        val out = mutableListOf<JsonElement>()
        fun add(work: Int, bar: Int) {
            out += case(mapOf("work" to work, "bar" to bar), Warmup.sets(work, bar))
        }
        for (w in listOf(-100, -1, 0, 1, 45, 46, 55, 56, 60, 75, 95, 100, 112, 113, 135, 1_000_000)) for (b in listOf(-5, 0, 45, 135)) add(w, b)
        while (out.size < 1000) add(r.nextInt(700) - 50, if (r.nextInt(3) == 0) r.nextInt(120) - 10 else 45)
        return out
    }

    private val sexes = listOf(false, true)
    private val normLifts = NormLift.entries.toList()

    private fun norms(): List<JsonElement> {
        val r = Random(103)
        val out = mutableListOf<JsonElement>()
        fun add(female: Boolean, lift: NormLift, bodyKg: Double, age: Double?, liftKg: Double, p: Double) {
            val norm = Norms.of(female, lift)
            val peer = Peer(female, bodyKg, age)
            out += case(
                mapOf("female" to female, "lift" to lift.id, "bodyKg" to bodyKg, "age" to age, "liftKg" to liftKg, "p" to p),
                mapOf(
                    "percentile" to throwing { norm.percentile(liftKg, peer) },
                    "liftAt" to throwing { norm.liftAt(p, peer) },
                    "density" to throwing { norm.density(liftKg, peer) },
                ),
            )
        }
        val bodies = listOf(0.0, -10.0, Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY, 41.9, 42.0, 45.0, 51.99, 52.0, 56.0, 135.0, 135.1, 154.9, 155.0, 300.0)
        val ages = listOf(null, 0.0, -1.0, Double.NaN, 13.9, 14.0, 23.0, 29.0, 75.0, 75.1, 120.0)
        val lifts = listOf(0.0, -5.0, Double.NaN, Double.POSITIVE_INFINITY, 1e-9, 20.0, 100.0, 250.0, 1e6)
        val ps = listOf(0.0, 1.0, -0.5, 1.5, 0.001, 0.999, 0.5, Double.NaN)
        for (f in sexes) for (lift in normLifts) {
            for (b in bodies) add(f, lift, b, 30.0, 100.0, 0.5)
            for (a in ages) add(f, lift, 80.0, a, 100.0, 0.5)
            for (l in lifts) add(f, lift, 80.0, null, l, 0.25)
            for (p in ps) add(f, lift, 80.0, null, 100.0, p)
        }
        while (out.size < 1200) {
            val age = if (r.nextInt(3) == 0) null else r.between(5.0, 95.0)
            add(r.pick(sexes), r.pick(normLifts), r.between(30.0, 200.0), age, exp(r.between(ln(5.0), ln(1200.0))), r.between(-0.05, 1.05))
        }
        return out
    }

    private fun normsMeta(): List<JsonElement> = listOf(
        case(
            emptyMap(),
            mapOf(
                "fromYear" to Norms.fromYear, "toYear" to Norms.toYear, "lifters" to Norms.lifters, "standingDays" to STANDING_DAYS,
                "lifts" to NormLift.entries.map { mapOf("id" to it.id, "label" to it.label) }, "competition" to NormLift.lifts.map { it.id },
                "of" to listOf("squat", "bench", "deadlift", "total", "", "Squat").associateWith { NormLift.of(it)?.id },
            ),
        ),
    )

    private fun peerOf(r: Random): Peer = Peer(r.nextBoolean(), r.between(40.0, 180.0), if (r.nextInt(3) == 0) null else r.nextInt(80).toDouble() + 12)
    private fun peerJson(p: Peer) = mapOf("female" to p.female, "bodyKg" to p.bodyKg, "age" to p.age)
    private fun standingJson(s: Standing?) = s?.let { mapOf("lift" to it.lift.id, "lb" to it.lb, "percentile" to it.percentile, "rank" to it.rank) }

    private fun standingCases(): List<JsonElement> {
        val r = Random(104)
        val out = mutableListOf<JsonElement>()
        fun add(lift: NormLift, lb: Int, peer: Peer) {
            out += case(mapOf("lift" to lift.id, "lb" to lb) + peerJson(peer), standingJson(standing(lift, lb, peer)))
        }
        for (lift in normLifts) for (lb in listOf(-10, 0, 1, 45, 3000)) add(lift, lb, Peer(false, 80.0))
        while (out.size < 1000) {
            val lift = r.pick(normLifts)
            add(lift, r.nextInt(if (lift == NormLift.TOTAL) 2500 else 900), peerOf(r))
        }
        return out
    }

    private fun overallCases(): List<JsonElement> {
        val r = Random(105)
        return List(1000) { i ->
            val lifts = NormLift.lifts.filter { i < 3 || r.nextInt(5) != 0 }.associateWith { r.nextInt(700) - if (i < 3) 800 else 0 }
            val peer = peerOf(r)
            case(mapOf("lifts" to lifts.mapKeys { it.key.id }) + peerJson(peer), standingJson(overall(lifts, peer)))
        }
    }

    private val activityIds = Activities.all.map { it.id } + listOf("", "Running", "unknown", "custom_thing")
    private val ladderSpeeds = listOf(
        0.0, 2.0, 2.5, 2.8, 3.5, 4.0, 4.3, 4.5, 5.0, 5.5, 6.0, 6.7, 7.0, 7.5, 8.0, 8.6, 9.0, 9.3, 10.0, 11.0, 12.0, 13.0, 14.0, 16.0, 20.0,
    )

    private fun metJson(m: Met?) = m?.let { mapOf("code" to it.code, "value" to it.value, "fromMph" to it.fromMph) }

    private fun mets(): List<JsonElement> {
        val r = Random(106)
        val out = mutableListOf<JsonElement>()
        fun add(activity: String, distanceM: Int?, durationSec: Long) {
            out += case(mapOf("activity" to activity, "distanceM" to distanceM, "durationSec" to durationSec), metJson(Mets.of(activity, distanceM, durationSec)))
        }
        for (a in activityIds) {
            add(a, null, 1800)
            add(a, 0, 1800)
            add(a, -100, 1800)
            add(a, 5000, 0)
            add(a, 5000, -60)
        }
        for (a in listOf("running", "treadmill", "walking", "cycling")) for (mph in ladderSpeeds) for (d in listOf(-0.01, -0.005, -0.004, 0.0, 0.004, 0.005, 0.01)) {
            add(a, Math.round((mph + d) * 1609.344).toInt(), 3600)
        }
        add("running", Int.MAX_VALUE, 1)
        add("cycling", 1, Long.MAX_VALUE)
        while (out.size < 1500) {
            val distance = if (r.nextInt(8) == 0) null else r.nextInt(60_000)
            add(r.pick(activityIds), distance, r.nextInt(4 * 3600).toLong() + 1)
        }
        return out
    }

    private fun metsKcal(): List<JsonElement> {
        val r = Random(107)
        val out = mutableListOf<JsonElement>()
        fun add(met: Double, bodyLb: Double, durationSec: Long) {
            out += case(mapOf("met" to met, "bodyLb" to bodyLb, "durationSec" to durationSec), Mets.kcal(met, bodyLb, durationSec))
        }
        for (b in listOf(0.0, -150.0, Double.NaN, Double.POSITIVE_INFINITY, 180.0)) for (d in listOf(0L, -60L, 1L, 3600L, 9_007_199_254_740_993L)) add(8.0, b, d)
        while (out.size < 1000) add(r.between(1.0, 25.0), r.between(80.0, 400.0), r.nextInt(5 * 3600).toLong())
        return out
    }

    private val day0: LocalDate = LocalDate.of(2030, 1, 1)

    private fun cardio(i: Int, activity: String, distanceM: Int?, durationSec: Long, day: LocalDate) =
        Cardio("c$i", activity, activity, day.atTime(9, 0).atOffset(ZoneOffset.UTC), durationSec, distanceM)

    private fun cardioKcal(): List<JsonElement> {
        val r = Random(108)
        val out = mutableListOf<JsonElement>()
        fun add(activity: String, distanceM: Int?, durationSec: Long, bodyLb: Double?) {
            val daily = TreeMap<LocalDate, Double>().apply { if (bodyLb != null) put(day0, bodyLb) }
            val c = cardio(out.size, activity, distanceM, durationSec, day0.plusDays(1))
            out += case(mapOf("activity" to activity, "distanceM" to distanceM, "durationSec" to durationSec, "bodyLb" to bodyLb), c.kcal(daily))
        }
        for (a in activityIds) {
            add(a, 5000, 1800, 180.0)
            add(a, null, 1800, null)
        }
        for (b in listOf(0.0, -150.0, Double.NaN, Double.POSITIVE_INFINITY)) add("running", 5000, 1800, b)
        while (out.size < 1000) {
            add(r.pick(activityIds), if (r.nextInt(4) == 0) null else r.nextInt(40_000), r.nextInt(3 * 3600).toLong() + 1, if (r.nextInt(6) == 0) null else r.between(90.0, 350.0))
        }
        return out
    }

    private fun kcalTextCases(): List<JsonElement> {
        val r = Random(109)
        val out = mutableListOf<JsonElement>()
        fun add(sessions: List<Cardio>, daily: TreeMap<LocalDate, Double>) {
            val rows = sessions.map {
                mapOf("activity" to it.activity, "distanceM" to it.distanceM, "durationSec" to it.durationSec, "bodyLb" to daily.inEffect(it.startedAt.toLocalDate()))
            }
            out += case(mapOf("sessions" to rows), kcalText(sessions, daily))
        }
        val weighed = TreeMap(mapOf(day0 to 180.0))
        add(emptyList(), weighed)
        add(listOf(cardio(0, "other", null, 600, day0)), weighed)
        add(listOf(cardio(0, "running", 5000, 1800, day0.minusDays(1))), weighed)
        add(listOf(cardio(0, "running", 5000, 1800, day0)), TreeMap(mapOf(day0 to Double.NaN)))
        add(listOf(cardio(0, "running", 5000, 1800, day0)), TreeMap(mapOf(day0 to -180.0)))
        add(List(40) { cardio(it, "running", 20_000, 7200, day0) }, TreeMap(mapOf(day0 to 300.0)))
        add(List(3) { cardio(it, "cycling", 160_000, 30_000, day0) }, TreeMap(mapOf(day0 to 400.0)))
        while (out.size < 1000) {
            val daily = TreeMap<LocalDate, Double>()
            repeat(r.nextInt(4)) { daily[day0.plusDays(r.nextInt(30).toLong())] = r.between(90.0, 350.0) }
            val sessions = List(r.nextInt(6)) {
                cardio(it, r.pick(activityIds), if (r.nextInt(4) == 0) null else r.nextInt(40_000), r.nextInt(3 * 3600).toLong() + 1, day0.plusDays(r.nextInt(30).toLong()))
            }
            add(sessions, daily)
        }
        return out
    }

    private fun activityJson(a: Activity?) = a?.let {
        mapOf("id" to it.id, "name" to it.name, "unit" to it.unit?.let { u -> mapOf("label" to u.label, "meters" to u.meters) }, "aliases" to it.aliases)
    }

    private fun activitiesAll(): List<JsonElement> = listOf(case(emptyMap(), Activities.all.map(::activityJson)))

    private fun activitiesOf(): List<JsonElement> = activityIds.map { case(mapOf("id" to it), activityJson(Activities.of(it))) }

    private val oddText = listOf(
        "", " ", "\t", " run", "run ", "\u0085run", "run\u0085", "﻿run", "\u001Crun", "run\u001F", " run　",
        "İ", "PİLATES", "pİlates", "ı", "PILATES", "pılates", "ſki", "ſkiing", "Kickboxing", "K", "ICE K",
        "é", "ÉLLIPTICAL", "日本", "🏃", "🏃 run", "ß", "Σ", "run\nning", "a\tb", "the", "z", "-", "(", ")", "pool)",
    ) + ((0..0xFFFF).map(Int::toChar).filter { it.isWhitespace() } + listOf('\u0085', '\uFEFF', '\u180E', '\u200B')).map { "${it}run$it" }

    private fun randomText(r: Random): String {
        val source = Activities.all.flatMap { it.aliases + it.name }
        return when (r.nextInt(5)) {
            0, 1 -> r.pick(source).let { s ->
                val a = r.nextInt(s.length)
                val b = a + 1 + r.nextInt(s.length - a)
                s.substring(a, b).map { if (r.nextBoolean()) it.uppercaseChar() else it }.joinToString("")
            }
            2 -> (1..r.nextInt(3) + 1).map { "abcdefghijklmnopqrstuvwxyz"[r.nextInt(26)] }.joinToString("")
            3 -> " ".repeat(r.nextInt(3)) + r.pick(source) + "\t".repeat(r.nextInt(2))
            else -> r.pick(oddText) + r.pick(source).take(r.nextInt(4))
        }
    }

    private fun search(): List<JsonElement> {
        val r = Random(110)
        val qs = oddText + Activities.all.map { it.name } + List(1000) { randomText(r) }
        return qs.map { q -> case(mapOf("q" to q), Activities.search(q).map { it.id }) }
    }

    private fun typed(): List<JsonElement> {
        val r = Random(111)
        val hand = oddText + Activities.all.flatMap { listOf(it.name, it.name.uppercase(), " ${it.name.lowercase()} ", it.id) } + listOf(
            "Running!", "treadmill", "!!!", "Other", "other ", "My   new\t\tthing", "  spaced out  ", "x".repeat(39) + "🏃 tail",
            "y".repeat(45), "a".repeat(41) + " b", "Ice\nskating", "Ice\u000Bskating", "Treadmill  run", "TREADMILL RUN",
        )
        val names = hand + List(1000) { randomText(r) + if (r.nextInt(3) == 0) " " + randomText(r) else "" }
        return names.map { n -> case(mapOf("name" to n), activityJson(Activities.typed(n))) }
    }
}
