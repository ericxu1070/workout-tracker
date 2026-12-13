package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Kind
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.Segment
import dev.gzclp.tracker.log.SessionBest
import dev.gzclp.tracker.log.bouts
import dev.gzclp.tracker.log.dailyBodyWeight
import dev.gzclp.tracker.log.dayMix
import dev.gzclp.tracker.log.exerciseLogs
import dev.gzclp.tracker.log.firstDay
import dev.gzclp.tracker.log.holds
import dev.gzclp.tracker.log.mondayOf
import dev.gzclp.tracker.log.monthStats
import dev.gzclp.tracker.log.ratios
import dev.gzclp.tracker.log.recentBestSet
import dev.gzclp.tracker.log.recentBests
import dev.gzclp.tracker.oracle.EngineCasesB.j
import dev.gzclp.tracker.ui.Fmt
import dev.gzclp.tracker.ui.MuscleGroup
import dev.gzclp.tracker.ui.Pt
import dev.gzclp.tracker.ui.barSummary
import dev.gzclp.tracker.ui.dayLabel
import dev.gzclp.tracker.ui.decimals
import dev.gzclp.tracker.ui.dotSize
import dev.gzclp.tracker.ui.filterChoices
import dev.gzclp.tracker.ui.lineSummary
import dev.gzclp.tracker.ui.matches
import dev.gzclp.tracker.ui.nearestPoint
import dev.gzclp.tracker.ui.nextTime
import dev.gzclp.tracker.ui.oneOffLines
import dev.gzclp.tracker.ui.ordinal
import dev.gzclp.tracker.ui.primaryMuscles
import dev.gzclp.tracker.ui.rated
import dev.gzclp.tracker.ui.ratedLifts
import dev.gzclp.tracker.ui.setsLine
import dev.gzclp.tracker.ui.signedMinutes
import dev.gzclp.tracker.ui.singles
import dev.gzclp.tracker.ui.stepPick
import dev.gzclp.tracker.ui.testedMax
import dev.gzclp.tracker.ui.testedMaxes
import dev.gzclp.tracker.ui.volumeBars
import dev.gzclp.tracker.ui.weeklyMuscleGroupSets
import kotlinx.serialization.json.JsonElement
import java.time.OffsetDateTime
import java.time.YearMonth
import java.time.ZoneOffset
import kotlin.random.Random

/**
 * History, a lift's page and the Exercises tab from the Kotlin app, for the Dart port to replay: `history.json` folds seeded
 * [Corpus] logs and prints each lift's chart numbers (best of each workout, its two-week best, holds, singles, tested and rated
 * maxes, next time), each week's sets by muscle group, each month's numbers and each workout's line; `history_fns.json` runs the
 * pure helpers behind the charts, the week and the search on seeded inputs.
 */
object HistoryCases {
    val files: Map<String, () -> List<JsonElement>> = linkedMapOf("history" to ::history, "history_fns" to ::fns)

    private fun ts(t: OffsetDateTime) = LogCodec.TS.format(t)

    private fun best(b: SessionBest) = listOf(ts(b.at), b.topWeight, b.topReps, b.e1rm, b.topOnly, b.hold)

    private fun state(lines: List<String>): AppState? = try {
        AppState.fold(lines.filter { it.isNotBlank() }.mapNotNull { LogCodec.decode(it) })
    } catch (_: Exception) {
        null
    }

    private fun history(): List<JsonElement> {
        val out = mutableListOf<JsonElement>()
        var index = Corpus.FILE_HAZARDS.size + Corpus.DECODE_HAZARDS.size
        while (out.size < 30) {
            val lines = readLog(Corpus.log(11, index++).bytes)
            val state = state(lines) ?: continue
            if (state.records.isEmpty() || lines.size > 300) continue
            out += j(mapOf("in" to mapOf("lines" to lines), "out" to read(state)))
        }
        return out
    }

    private fun read(state: AppState): Map<String, Any?> {
        val daily = state.dailyBodyWeight()
        val logs = state.exerciseLogs().map { log ->
            val bests = recentBests(log.bests)
            mapOf(
                "id" to log.id,
                "bests" to log.bests.map(::best),
                "recent" to bests.map(::best),
                "holds" to log.holds().map(::best),
                "bestSet" to log.recentBestSet()?.let { listOf(ts(it.at), it.lb, it.text) },
                "singles" to singles(log).map { listOf(ts(it.at), it.lb) },
                "tested" to testedMax(log)?.let { listOf(ts(it.at), it.lb) },
                "testedMaxes" to testedMaxes(log, bests.map { it.at }).map { listOf(ts(it.at), it.lb) },
                "rated" to rated(log)?.let { listOf(it.lb, it.tested, it.what) },
                "ratios" to ratios(bests, daily).map { listOf(ts(it.at), it.e1rm, it.bodyWeight, it.ratio) },
                "nextTime" to nextTime(state, log.id).map { listOf(it.first, it.second) },
            )
        }
        val today = Corpus.TODAY
        val weeks = mutableListOf<Any?>()
        var m = mondayOf(state.firstDay() ?: today)
        while (!m.isAfter(today)) {
            val counts = state.weeklyMuscleGroupSets(m)
            val shown = MuscleGroup.entries.filter { (counts[it] ?: 0) > 0 }
            val bars = volumeBars(shown.associateWith { counts[it] ?: 0 }, emptyMap())
            weeks.add(listOf(m.toString(), MuscleGroup.entries.map { counts[it] ?: 0 }, shown.map { listOf(it.name, bars.getValue(it).first.toDouble(), bars.getValue(it).second.toDouble()) }))
            m = m.plusDays(7)
        }
        val bouts = state.bouts()
        val months = bouts.map { YearMonth.from(it.day) }.distinct().sorted().map { ym ->
            val s = monthStats(bouts, ym, today)
            listOf(ym.toString(), s.sessions, s.perWeek.toDouble(), s.liftSec, s.cardioSec, s.stretchSec)
        }
        val oneOffs = state.oneOffLines()
        return mapOf(
            "logs" to logs,
            "ratedLifts" to state.ratedLifts().entries.sortedBy { it.key.id }.map { (l, r) -> listOf(l.id, r.lb, r.tested) },
            "weeks" to weeks,
            "months" to months,
            "setsLines" to (state.sessions + state.oneOffs.values).map { listOf(it.id, setsLine(state, it)) },
            "oneOffLines" to oneOffs.entries.sortedBy { it.key }.map { listOf(it.key.toString(), it.value) },
            "dayLabels" to dayMix(bouts).entries.sortedBy { it.key }.map { (d, segs) -> listOf(d.toString(), dayLabel(segs), dayLabel(segs, oneOffs[d])) },
        )
    }

    private val names = listOf(
        "Squat", "Bench press", "Pull-up", "Développé couché", "Romanian deadlift", "Push-ups", "OHP", "T-bar row", "Leg curl", "",
    )
    private val queries = listOf(
        "squat", "SQUAT", "pull up", "pullup", "Pull-up", "pull-ups", "developpe", "Dévelop", "press", "presses", "-", "!!", " ", "",
        "rdl", "row", "rows", "curls", "leg", "ups", "bar", "t bar", "ohp",
    )
    private val ids = listOf(
        "squat", "bench", "deadlift", "ohp", "pull_up", "chin_up", "push_up", "barbell_row", "leg_press", "leg_curl", "plank",
        "weighted_pull_up", "dip", "lunge", "calf_raise", "face_pull", "lat_pulldown", "my_custom_move", "hip_thrust", "",
    )

    private fun fns(): List<JsonElement> {
        val r = Random(41)
        val out = mutableListOf<JsonElement>()
        fun case(input: Map<String, Any?>, value: Any?) {
            out += j(mapOf("in" to input, "out" to value))
        }
        for (step in listOf(0.001f, 0.01f, 0.02f, 0.025f, 0.05f, 0.1f, 0.2f, 0.25f, 0.5f, 1f, 2f, 2.5f, 5f, 10f, 20f, 25f, 50f, 0.3f, 0.125f, 0.0625f)) {
            case(mapOf("fn" to "decimals", "step" to step.toDouble()), decimals(step))
        }
        repeat(60) {
            val s = r.nextInt(1, 2000) / 100f
            case(mapOf("fn" to "decimals", "step" to s.toDouble()), decimals(s))
        }
        for (sec in listOf(0L, 1L, 29L, 30L, 59L, 89L, 90L, 3599L, 3600L, 3630L, 3660L, -1L, -29L, -30L, -31L, -90L, -3660L, -4000L, 86400L)) {
            case(mapOf("fn" to "signedMinutes", "sec" to sec), signedMinutes(sec))
        }
        repeat(40) { val sec = r.nextLong(-20000, 20000); case(mapOf("fn" to "signedMinutes", "sec" to sec), signedMinutes(sec)) }
        for (sec in listOf(0L, 1L, 1799L, 1800L, 3599L, 3600L, 7200L, -5L)) case(mapOf("fn" to "dotSize", "sec" to sec), dotSize(sec).value.toDouble())
        for (n in listOf(1, 2, 3, 4, 10, 11, 12, 13, 14, 21, 22, 23, 50, 99, 100, 101, 111, 112, 113, 121)) case(mapOf("fn" to "ordinal", "n" to n), ordinal(n))
        val segKinds = Kind.entries
        repeat(40) {
            val segs = segKinds.filter { r.nextBoolean() }.map { Segment(it, if (r.nextInt(4) == 0) 0L else r.nextLong(0, 9000), 0f, 0f) }
            val oneOffs = if (r.nextBoolean()) "Push-up · 2 × 20" else null
            case(
                mapOf("fn" to "dayLabel", "segments" to segs.map { listOf(it.kind.name, it.sec) }, "oneOffs" to oneOffs),
                dayLabel(segs, oneOffs),
            )
        }
        for (q in queries) for (n in names) {
            val id = ids[r.nextInt(ids.size)]
            case(mapOf("fn" to "matches", "query" to q, "name" to n, "id" to id), matches(q, n, id))
        }
        for (id in ids) case(mapOf("fn" to "primaryMuscles", "id" to id), primaryMuscles(id))
        repeat(20) {
            val some = ids.filter { r.nextBoolean() }
            val (muscles, gear) = filterChoices(some)
            case(mapOf("fn" to "filterChoices", "ids" to some), listOf(muscles.map(Muscle::name), gear.map { it.name }))
        }
        repeat(60) {
            val count = r.nextInt(0, 8)
            val xs = List(count) { r.nextInt(0, 400).toFloat() }
            val x = r.nextInt(-20, 420).toFloat()
            val reach = if (r.nextBoolean()) Float.POSITIVE_INFINITY else r.nextInt(1, 60).toFloat()
            case(
                mapOf("fn" to "nearestPoint", "x" to x.toDouble(), "xs" to xs.map { it.toDouble() }, "reach" to if (reach.isInfinite()) null else reach.toDouble()),
                nearestPoint(x, count, reach) { xs[it] },
            )
        }
        repeat(60) {
            val count = r.nextInt(1, 6)
            val i = if (r.nextInt(3) == 0) null else r.nextInt(0, count + 2)
            val by = if (r.nextBoolean()) 1 else -1
            case(mapOf("fn" to "stepPick", "i" to i, "count" to count, "by" to by), stepPick(i, count, by))
        }
        val base = OffsetDateTime.of(2030, 1, 6, 7, 30, 0, 0, ZoneOffset.ofHours(-7))
        repeat(60) {
            val n = r.nextInt(1, 5)
            val series = List(n) { si ->
                val name = listOf("Est.", "Top", "Tested", "", "Day", "Avg")[r.nextInt(6)] + if (si > 3) "$si" else ""
                val pts = List(r.nextInt(0, 6)) { Pt(base.plusDays(r.nextLong(0, 200)).plusMinutes(r.nextLong(0, 600)), r.nextInt(500, 40000) / 100f) }
                    .sortedBy { it.t }
                name to pts
            }
            if (series.all { it.second.isEmpty() }) return@repeat
            val tenths = r.nextBoolean()
            val value: (Float) -> String = if (tenths) { v -> Fmt.tenths(v.toDouble()) } else { v -> kotlin.math.round(v).toInt().toString() }
            val unit = listOf(" lb", "", "×")[r.nextInt(3)]
            case(
                mapOf(
                    "fn" to "lineSummary", "title" to "Body weight", "tenths" to tenths, "unit" to unit,
                    "series" to series.map { (name, pts) -> listOf(name, pts.map { listOf(ts(it.t), it.v.toDouble()) }) },
                ),
                lineSummary("Body weight", series) { v -> value(v).let { if (unit.isNotBlank() && it.endsWith(unit.trim())) it else it + unit } },
            )
        }
        repeat(30) {
            val secs = List(r.nextInt(1, 17)) { r.nextLong(0, 9000) }
            val first = base.plusDays(r.nextLong(0, 30))
            val last = first.plusDays(r.nextLong(0, 300))
            case(mapOf("fn" to "barSummary", "n" to secs.size, "first" to ts(first), "last" to ts(last), "secs" to secs), barSummary("${secs.size} workouts", first, last, secs))
        }
        for (v in listOf(0.0, 0.05, 0.15, 0.25, 0.35, 0.45, 1.05, 1.15, 172.25, 172.35, 181.05, 99.95, -0.05, 2.675, 1.005, 180.0)) {
            case(mapOf("fn" to "tenths", "v" to v), Fmt.tenths(v))
            case(mapOf("fn" to "ratio", "v" to v), Fmt.ratio(v))
        }
        repeat(40) {
            val v = r.nextInt(0, 400000) / 1000.0
            case(mapOf("fn" to "tenths", "v" to v), Fmt.tenths(v))
            case(mapOf("fn" to "ratio", "v" to v / 100), Fmt.ratio(v / 100))
        }
        return out
    }
}
