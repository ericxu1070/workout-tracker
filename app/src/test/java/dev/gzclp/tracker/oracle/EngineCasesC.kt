package dev.gzclp.tracker.oracle

import android.content.Context
import dev.gzclp.tracker.food.Meal
import dev.gzclp.tracker.food.Nutrition
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.BodyWeight
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.oracle.EngineCasesB.j
import dev.gzclp.tracker.remind.HabitKind
import dev.gzclp.tracker.remind.MealTracker
import dev.gzclp.tracker.remind.WeekdayEma
import dev.gzclp.tracker.remind.logicalDateOf
import dev.gzclp.tracker.remind.minutesFrom4amToTime
import dev.gzclp.tracker.remind.rebuildHabits
import dev.gzclp.tracker.remind.timeToMinutesFrom4am
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.jsonObject
import java.io.File
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Random

/**
 * Seeded inputs and the Kotlin outputs for the nutrition table and the reminder habit math, one list per
 * `oracle/cases/<name>.json`, written as [EngineCasesB] writes its own. A time of day is `HH:mm`; an instant is the log's
 * timestamp in the offset its zone had then, so a Dart replay needs no zone rules.
 */
class EngineCasesC(private val context: Context) {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf(
        "nutrition_range" to ::nutritionRange, "kcal_range" to ::kcalRange,
        "minutes_from_4am" to ::minutesFrom4am, "minutes_to_time" to ::minutesToTime, "logical_date" to ::logicalDate,
        "weekday_ema" to ::weekdayEma, "meal_tracker" to ::mealTracker, "habit_model" to ::habitModel,
    )

    private fun case(input: Map<String, Any?>, out: Any?): JsonElement = j(mapOf("in" to input, "out" to out))

    private fun <T> Random.pick(xs: List<T>): T = xs[nextInt(xs.size)]

    private fun asset(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }

    private fun nutritionRange(): List<JsonElement> {
        check(Nutrition.range("Water", context) == Nutrition.KcalRange(0, 10)) { "food/calories.json did not load" }
        val r = Random(201)
        val keys = Json.parseToJsonElement(asset("food/calories.json")).jsonObject.keys.toList()
        val labels = asset("food/labels.txt").lines().filter { it.isNotEmpty() }
        val odd = listOf("", " ", "Water ", " Water", "water", "WATER", "Wat", "Water\n", "Pizza\u0000", "RandomUnrecognizedDish2026", "日本", "🍕")
        val variants = List(400) {
            val k = r.pick(keys)
            when (r.nextInt(4)) {
                0 -> k.lowercase()
                1 -> k.uppercase()
                2 -> " $k"
                else -> k.dropLast(1)
            }
        }
        return (keys + labels + odd + variants).map { label ->
            val k = Nutrition.range(label, context)
            case(mapOf("label" to label), mapOf("low" to k.low, "high" to k.high, "formatted" to k.formatted))
        }
    }

    private fun kcalRange(): List<JsonElement> {
        val r = Random(202)
        val hand = listOf(
            0 to 1, 0 to 0, -1 to 5, 5 to 5, 6 to 5, 0 to 10, 400 to 650, Int.MIN_VALUE to 0, 0 to Int.MAX_VALUE,
            Int.MAX_VALUE - 1 to Int.MAX_VALUE, Int.MAX_VALUE to Int.MAX_VALUE, -5 to -1, Int.MIN_VALUE to Int.MAX_VALUE,
        )
        val random = List(1000) { r.nextInt(2100) - 50 }.map { low -> low to low + r.nextInt(900) - 60 }
        return (hand + random).map { (low, high) ->
            val out: Any = try {
                Nutrition.KcalRange(low, high).formatted
            } catch (_: IllegalArgumentException) {
                "throws"
            }
            case(mapOf("low" to low, "high" to high), out)
        }
    }

    private fun minutesFrom4am(): List<JsonElement> {
        val r = Random(203)
        val whole = (0 until 24 * 60).map { LocalTime.of(it / 60, it % 60) }
        val odd = List(200) { LocalTime.of(r.nextInt(24), r.nextInt(60), r.nextInt(60), r.nextInt(1_000_000_000)) } +
            listOf(LocalTime.MIDNIGHT, LocalTime.MAX, LocalTime.of(3, 59, 59, 999_999_999), LocalTime.of(4, 0, 0, 1))
        return (whole + odd).map { t ->
            case(mapOf("hour" to t.hour, "minute" to t.minute, "second" to t.second, "nano" to t.nano), timeToMinutesFrom4am(t))
        }
    }

    private fun minutesToTime(): List<JsonElement> {
        val r = Random(204)
        val max = Int.MAX_VALUE.toDouble()
        val min = Int.MIN_VALUE.toDouble()
        val hand = listOf(
            0.0, -0.0, 1439.0, 1440.0, 1440.5, -1.0, 0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 1229.5, 1230.49999, 1170.0, 1188.0, -240.0, -240.5,
            -239.5, 1199.5, 1200.5, 0.49999999999999994, -0.49999999999999994, 1e-300, Double.MIN_VALUE, -Double.MIN_VALUE,
            max, max - 239.0, max - 239.5, max - 240.0, max + 1.0, max + 0.5, min, min - 1.0, min + 0.5, min - 0.5,
            1e10, -1e10, 1e300, -1e300, 4503599627370495.5, 4503599627370497.0, -4503599627370495.5,
            Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY, Double.NaN,
        )
        val random = List(1000) {
            when (r.nextInt(4)) {
                0 -> (r.nextInt(20_000) - 10_000) / 2.0
                1 -> r.nextDouble() * 1440
                2 -> (r.nextDouble() - 0.5) * 1e6
                else -> r.nextInt(1440) + r.pick(listOf(-0.5, 0.5, 0.4999999999999999, 0.5000000000000001))
            }
        }
        return (hand + random).map { m ->
            val out: Any = try {
                hhmm(minutesFrom4amToTime(m))
            } catch (_: IllegalArgumentException) {
                "throws"
            }
            case(mapOf("minutes" to m), out)
        }
    }

    private val localFormat = DateTimeFormatter.ofPattern("uuuu-MM-dd'T'HH:mm:ss")

    private fun logicalDate(): List<JsonElement> {
        val r = Random(205)
        val days = listOf(
            LocalDate.of(2030, 1, 1), LocalDate.of(2030, 3, 1), LocalDate.of(2028, 3, 1), LocalDate.of(2028, 2, 29),
            LocalDate.of(2029, 3, 1), LocalDate.of(2000, 3, 1), LocalDate.of(2100, 3, 1), LocalDate.of(1970, 1, 1),
            LocalDate.of(2030, 3, 10), LocalDate.of(2030, 11, 3), LocalDate.of(2030, 3, 31), LocalDate.of(2030, 10, 27),
        )
        val hand = days.flatMap { d -> (0 until 24).map { d.atTime(it, 30) } + listOf(d.atTime(3, 59, 59), d.atTime(4, 0), d.atStartOfDay()) } +
            listOf(LocalDateTime.of(1, 1, 2, 0, 0), LocalDateTime.of(1, 1, 1, 4, 0), LocalDateTime.of(9999, 12, 31, 23, 59, 59), LocalDateTime.of(9999, 12, 31, 3, 0))
        val random = List(700) {
            val day = LocalDate.of(1970, 1, 1).plusDays(r.nextInt(47_000).toLong())
            val hour = if (r.nextBoolean()) r.nextInt(6) else r.nextInt(24)
            day.atTime(hour, r.nextInt(60), r.nextInt(60))
        }
        return (hand + random).map { t -> case(mapOf("at" to localFormat.format(t)), logicalDateOf(t).toString()) }
    }

    private fun hhmm(t: LocalTime) = "%02d:%02d".format(t.hour, t.minute)

    private fun emaJson(e: WeekdayEma) = mapOf(
        "mean" to e.mean.toList(), "n" to e.n.toList(), "allMean" to e.allMean, "allN" to e.allN,
        "predict" to DayOfWeek.entries.map { e.predictMinutes(it) }, "times" to DayOfWeek.entries.map { e.predictTime(it)?.let(::hhmm) },
    )

    private val edgeMinutes = listOf(0, 1, 5, 59, 60, 1169, 1170, 1199, 1200, 1229, 1230, 1260, 1380, 1435, 1438, 1439)

    private fun Random.minute(centres: List<Int>): Int = when (nextInt(6)) {
        0 -> pick(edgeMinutes)
        1 -> nextInt(1440)
        else -> (pick(centres) + nextInt(121) - 60).coerceIn(0, 1439)
    }

    private fun weekdayEma(): List<JsonElement> {
        val r = Random(206)
        val hand = listOf(
            emptyList(),
            listOf(1 to 300.0),
            listOf(1 to 300.0, 1 to 360.0),
            listOf(7 to 0.0, 7 to 1439.0, 1 to 1230.0),
            DayOfWeek.entries.map { it.value to 180.0 },
            List(400) { (it % 7 + 1) to (it * 37 % 1440).toDouble() },
            List(50) { 3 to 1439.0 },
            listOf(2 to 0.5, 2 to -0.5, 2 to 1439.5),
        )
        val random = List(3000 - hand.size) {
            val kind = r.nextInt(20)
            val length = when (kind) {
                0 -> if (r.nextInt(3) == 0) 60 + r.nextInt(120) else 3 + r.nextInt(12)
                in 1..5 -> r.nextInt(3)
                else -> 3 + r.nextInt(12)
            }
            val weekdays = if (kind % 3 == 0) List(1 + r.nextInt(2)) { 1 + r.nextInt(7) } else (1..7).toList()
            val centres = List(1 + r.nextInt(3)) { r.nextInt(1440) }
            List(length) {
                val m = when (kind) {
                    6 -> r.nextDouble() * 1440
                    7 -> r.nextInt(1700) - 130.0
                    else -> r.minute(centres).toDouble()
                }
                r.pick(weekdays) to m
            }
        }
        return (hand + random).map { events ->
            val ema = events.fold(WeekdayEma()) { e, (d, m) -> e.update(DayOfWeek.of(d), m) }
            case(mapOf("events" to events.map { listOf(it.first, it.second) }), emaJson(ema))
        }
    }

    private fun trackerJson(t: MealTracker) = mapOf(
        "slots" to t.slots.entries.sortedBy { it.key }.associate { (d, s) -> d.value.toString() to s.map { listOf(it.mean, it.n, it.lastDate.toString()) } },
        "totalCount" to t.totalCount,
    )

    private val zones: List<ZoneId> = listOf(
        ZoneOffset.UTC, ZoneId.of("America/Los_Angeles"), ZoneId.of("Europe/London"), ZoneId.of("America/Los_Angeles"),
        ZoneId.of("Europe/London"), ZoneOffset.ofHoursMinutes(5, 30), ZoneId.of("Pacific/Kiritimati"), ZoneOffset.ofHours(-12),
    )

    private fun Random.startIn(zone: ZoneId): LocalDate {
        val instant = Instant.parse("2019-01-01T00:00:00Z").plusSeconds(nextInt(3 * 365 * 86_400).toLong())
        val near = if (nextInt(3) != 0) zone.rules.nextTransition(instant)?.instant else null
        return (near ?: instant).atZone(zone).toLocalDate().minusDays(nextInt(9).toLong())
    }

    private fun Random.at(zone: ZoneId, logical: LocalDate, minutes: Int): ZonedDateTime {
        val local = logical.atTime(4, 0).plusMinutes(minutes.toLong()).withSecond(if (nextInt(4) == 0) nextInt(60) else 0)
        val zoned = ZonedDateTime.of(local, zone)
        return if (nextBoolean()) zoned.withLaterOffsetAtOverlap() else zoned
    }

    private fun stamp(t: ZonedDateTime): String = LogCodec.TS.format(t)

    private fun Random.reoffset(t: ZonedDateTime): OffsetDateTime =
        t.toOffsetDateTime().withOffsetSameInstant(ZoneOffset.ofTotalSeconds((nextInt(53) - 24) * 1800))

    private fun Random.mealTimes(zone: ZoneId, start: LocalDate, days: Int, count: Int): List<ZonedDateTime> {
        val centres = List(1 + nextInt(6)) { if (nextInt(3) == 0) pick(edgeMinutes) else nextInt(1440) }
        val out = mutableListOf<ZonedDateTime>()
        var day = start
        while (out.size < count) {
            repeat(1 + nextInt(4)) { out += at(zone, day, minute(centres)) }
            day = day.plusDays(when (nextInt(12)) {
                0 -> 21L
                1 -> 22L
                2 -> 28L
                else -> 1L + nextInt(minOf(days, 3))
            })
        }
        return out.take(count)
    }

    private fun predictDays(r: Random) = listOf(-7, 0, 1, 2, 3, 4, 5, 6, 21, 22, 28, r.nextInt(60))

    private fun mealTracker(): List<JsonElement> {
        val r = Random(207)
        val monday = LocalDate.of(2030, 3, 4)
        val hand: List<List<Pair<LocalDate, Double>>> = listOf(
            emptyList(),
            listOf(monday to 600.0),
            listOf(monday to 600.0, monday.plusDays(7) to 690.0),
            listOf(monday to 600.0, monday.plusDays(7) to 690.5),
            listOf(monday to 600.0, monday.plusDays(7) to 510.0),
            listOf(monday to 100.0, monday to 300.0, monday to 200.0),
            listOf(monday to 10.0, monday.plusDays(7) to 1430.0),
            listOf(monday to 1170.0, monday.plusDays(7) to 1230.0),
            listOf(monday to 600.0, monday.plusDays(21) to 600.0, monday.plusDays(49) to 650.0),
            listOf(monday to 600.0, monday.plusDays(28) to 600.0),
            listOf(monday to 0.0, monday to 200.0, monday to 400.0, monday to 600.0, monday to 800.0),
            listOf(monday.plusDays(7) to 0.0, monday to 200.0, monday to 400.0, monday to 600.0, monday to 800.0),
            listOf(monday.plusDays(14) to 0.0, monday.plusDays(7) to 200.0, monday to 400.0, monday.plusDays(14) to 600.0, monday to 800.0),
            listOf(monday to 100.0, monday to 290.0, monday to 195.0),
            listOf(monday to 100.0, monday to 280.0, monday to 190.0),
        )
        val cases = hand.map { events ->
            val t = events.fold(MealTracker()) { acc, (d, m) -> acc.addMeal(d, m) }
            trackerCase(r, events.map { listOf(it.first.toString(), it.second) }, null, t, events.lastOrNull()?.first)
        }.toMutableList()
        while (cases.size < 3000) {
            val kind = r.nextInt(20)
            val count = when (kind) {
                0 -> if (r.nextInt(3) == 0) 40 + r.nextInt(80) else 3 + r.nextInt(10)
                in 1..5 -> r.nextInt(3)
                else -> 3 + r.nextInt(10)
            }
            val zone = r.pick(zones)
            val times = r.mealTimes(zone, r.startIn(zone), 1 + r.nextInt(3), count).let { ts ->
                if (kind == 6) ts.shuffled(r) else ts
            }
            if (kind == 7) {
                val events = times.map { logicalDateOf(it.toLocalDateTime()) to timeToMinutesFrom4am(it.toLocalTime()) + r.nextInt(5) / 4.0 }
                val t = events.fold(MealTracker()) { acc, (d, m) -> acc.addMeal(d, m) }
                cases += trackerCase(r, events.map { listOf(it.first.toString(), it.second) }, null, t, events.lastOrNull()?.first)
            } else {
                val t = times.fold(MealTracker()) { acc, z -> acc.addMeal(r.reoffset(z), zone) }
                cases += trackerCase(r, times.map(::stamp), zone, t, times.lastOrNull()?.let { logicalDateOf(it.toLocalDateTime()) })
            }
        }
        return cases
    }

    private fun trackerCase(r: Random, events: List<Any>, zone: ZoneId?, t: MealTracker, last: LocalDate?): JsonElement {
        val from = last ?: LocalDate.of(2030, 3, 10)
        val days = predictDays(r)
        val dates = days.map { from.plusDays(it.toLong()) }
        return case(
            mapOf("zone" to zone?.id, "events" to events, "from" to from.toString(), "predict" to days),
            trackerJson(t) + mapOf("predict" to dates.map { d -> t.predict(d).map(::hhmm) }),
        )
    }

    private fun habitModel(): List<JsonElement> {
        val r = Random(208)
        return List(1000) { i ->
            val zone = r.pick(zones)
            val start = r.startIn(zone)
            val few = i % 5 == 0
            fun times(centres: List<Int>): List<ZonedDateTime> = List(if (few) r.nextInt(4) else r.nextInt(12)) {
                r.at(zone, start.plusDays(r.nextInt(if (r.nextInt(4) == 0) 60 else 14).toLong()), r.minute(centres))
            }
            val weighIns = times(listOf(180, 240, 1260))
            val stretches = times(listOf(900, 1140, 1230))
            val meals = r.mealTimes(zone, start, 1 + r.nextInt(3), if (few) r.nextInt(4) else r.nextInt(12)).shuffled(r)
            val state = AppState(
                bodyWeights = weighIns.mapIndexed { n, t -> "w$n" to BodyWeight("w$n", r.reoffset(t), 180.0) }.toMap(),
                stretches = stretches.mapIndexed { n, t -> "s$n" to StretchLogged("s$n", LogCodec.TS.format(r.reoffset(t)), "full", 600) }.toMap(),
            )
            val model = rebuildHabits(state, meals.mapIndexed { n, t -> Meal(File("m$n.jpg"), r.reoffset(t)) }, zone)
            val days = predictDays(r)
            val dates = days.map { start.plusDays(it.toLong()) }
            case(
                mapOf(
                    "zone" to zone.id, "weighIns" to weighIns.map(::stamp), "stretches" to stretches.map(::stamp),
                    "meals" to meals.map(::stamp), "from" to start.toString(), "predict" to days,
                ),
                mapOf(
                    "weighIn" to model.weighIn.let { mapOf("mean" to it.mean.toList(), "n" to it.n.toList(), "allMean" to it.allMean) },
                    "stretch" to model.stretch.let { mapOf("mean" to it.mean.toList(), "n" to it.n.toList(), "allMean" to it.allMean) },
                    "meals" to trackerJson(model.meals),
                    "count" to HabitKind.entries.map { model.count(it) },
                    "predict" to dates.map { d -> HabitKind.entries.map { k -> model.predict(k, d).map(::hhmm) } },
                ),
            )
        }
    }
}
