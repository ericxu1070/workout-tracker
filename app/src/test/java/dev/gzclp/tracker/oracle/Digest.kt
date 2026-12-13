package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.SessionBest
import dev.gzclp.tracker.log.SessionRecord
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.bouts
import dev.gzclp.tracker.log.dayMix
import dev.gzclp.tracker.log.firstDay
import dev.gzclp.tracker.log.mondayOf
import dev.gzclp.tracker.log.muscleWork
import dev.gzclp.tracker.log.Segment
import dev.gzclp.tracker.log.streak
import dev.gzclp.tracker.log.week
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.math.BigDecimal
import java.math.RoundingMode
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.format.DateTimeFormatter

/**
 * The oracle's text for a log: [lines] read as the app reads them, folded, and printed by the rules in oracle/README.md
 * ("Log digest"), which the Dart port's printer follows byte for byte. [today] is the day the streak and the weeks count to.
 * When folding or printing throws, the text is the decode line and then `threw`.
 */
fun digest(lines: List<String>, today: LocalDate): String {
    val kept = lines.filter { it.isNotBlank() }
    val entries = kept.mapNotNull { LogCodec.decode(it) }
    val head = "lines=${kept.size} decoded=${entries.size} undecodable=${kept.size - entries.size}\n"
    val body = try {
        Printer().apply {
            entries.groupingBy { typeOf(it.event) }.eachCount().toSortedMap().forEach { (type, n) -> line("event ${q(type)}=$n") }
            state(AppState.fold(entries), today)
        }.text()
    } catch (e: Exception) {
        "threw\n"
    }
    return head + body
}

/** Every double in a digest, or null: its exact value rounded half-even to 6 decimals, trailing zeros dropped, "NaN", "Infinity" or "-Infinity". */
fun num(d: Double?): String = when {
    d == null -> "null"
    d.isNaN() -> "NaN"
    d.isInfinite() -> if (d > 0) "Infinity" else "-Infinity"
    else -> BigDecimal(d).setScale(6, RoundingMode.HALF_EVEN).stripTrailingZeros().toPlainString()
}

/** A string in a digest, or null: in double quotes, with `"` and `\` escaped and every UTF-16 unit outside ASCII 0x20 to 0x7E as `\uXXXX`. */
fun q(s: String?): String = if (s == null) "null" else buildString {
    append('"')
    for (c in s) when {
        c == '"' || c == '\\' -> append('\\').append(c)
        c.code in 0x20..0x7e -> append(c)
        else -> append("\\u").append(c.code.toString(16).padStart(4, '0'))
    }
    append('"')
}

private val typeJson = Json { classDiscriminator = "type" }

private fun typeOf(e: Event): String = typeJson.encodeToJsonElement(Event.serializer(), e).jsonObject.getValue("type").jsonPrimitive.content

private fun ts(t: OffsetDateTime): String = LogCodec.TS.format(t)
private fun date(d: LocalDate): String = DateTimeFormatter.ISO_LOCAL_DATE.format(d)
private fun list(xs: List<String>): String = xs.joinToString(",", "[", "]") { q(it) }

private class Printer {
    private val b = StringBuilder()
    fun line(s: String) { b.append(s).append('\n') }
    fun text() = b.toString()

    fun state(s: AppState, today: LocalDate) {
        line("started=${s.started} program=${q(s.programId)} lastSeq=${s.lastSeq}")
        s.nextDay.let { line("nextDay ${q(it.id)} title=${q(it.title)}") }
        s.fiveRm.toSortedMap().forEach { (k, v) -> line("fiveRm ${q(k)}=$v") }
        s.increments.let { line("increments upper=${it.upperStep} lower=${it.lowerStep} bump=${it.cycleBump}") }
        val catalog = AppState().moves
        s.moves.values.filter { it != catalog[it.id] }.sortedBy { it.id }.forEach {
            line("move ${q(it.id)} name=${q(it.name)} lower=${it.lower} equipment=${q(it.equipment?.name)} oneSided=${it.oneSided} hold=${it.hold}")
        }
        s.gz.entries.sortedWith(compareBy({ it.key.first }, { it.key.second.id })).forEach { (k, v) ->
            line("gz ${q(k.first)} ${q(k.second.id)} weight=${v.weight} stage=${v.stage} cycleStart=${v.cycleStart}")
        }
        s.cycle.toSortedMap().forEach { (k, v) -> line("cycle ${q(k)} base=${v.base} week=${v.week}") }
        s.custom.entries.sortedWith(compareBy({ it.key.first }, { it.key.second })).forEach { (k, v) ->
            line("custom ${q(k.first)} ${q(k.second)} base=${v.base} week=${v.week}")
        }
        s.customPrograms.values.forEach { p ->
            line("program ${q(p.id)} name=${q(p.name)} from=${q(p.from)}")
            p.days.forEach { d ->
                line(" day ${q(d.id)} title=${q(d.title)}")
                d.slots.forEach { line("  slot ${q(it.ex)} ${q(it.tier.id)} wave=" + (it.wave?.let { w -> "${w.sets}x[${w.reps.joinToString(",")}]" } ?: "null")) }
            }
        }
        s.dayLists.entries.sortedWith(compareBy({ it.key.first }, { it.key.second })).forEach { (k, v) -> line("dayList ${q(k.first)} ${q(k.second)} ${list(v)}") }
        s.next.toSortedMap().forEach { (k, v) -> line("next ${q(k)}=${q(v)}") }
        val a = s.active
        if (a == null) line("active=null") else {
            line("active ${q(a.id)} program=${q(a.program.id)} day=${q(a.day.id)} title=${q(a.day.title)} started=${ts(a.startedAt)} clock=${a.clock}")
            a.swaps.entries.sortedWith(compareBy({ it.key.first }, { it.key.second.id })).forEach { (k, v) -> line(" swap ${q(k.first)} ${q(k.second.id)}=${q(v)}") }
            a.sets.values.forEach { line(" " + set(it.event) + " at=${ts(it.ts)}") }
        }
        s.sessions.forEach { record("session", it) }
        s.oneOffs.values.forEach { record("oneOff", it) }
        s.records.forEach { line("record ${q(it.id)}") }
        s.bodyWeights.values.sortedBy { it.id }.forEach { line("bodyWeight ${q(it.id)} at=${ts(it.at)} lb=${num(it.lb)}") }
        s.cardio.values.sortedBy { it.id }.forEach {
            line("cardio ${q(it.id)} activity=${q(it.activity)} name=${q(it.name)} started=${ts(it.startedAt)} durationSec=${it.durationSec} distanceM=${it.distanceM} rpe=${num(it.rpe)} notes=${q(it.notes)}")
        }
        s.cardioActive.let { c -> line(if (c == null) "cardioActive=null" else "cardioActive ${q(c.id)} activity=${q(c.activity)} name=${q(c.name)} started=${ts(c.startedAt)}") }
        s.exerciseMeta.values.sortedBy { it.exercise }.forEach {
            line("meta ${q(it.exercise)} bodyweightFactor=${num(it.bodyweightFactor)} parent=${q(it.parent)} parentRatio=${num(it.parentRatio)}")
        }
        s.stretches.values.sortedBy { it.id }.forEach { line("stretch ${q(it.id)} at=${q(it.at)} routine=${q(it.routine)} durationSec=${it.durationSec} moves=${list(it.moves)}") }
        s.customStretches.values.forEach { r ->
            line("stretchRoutine ${q(r.id)} name=${q(r.name)} custom=${r.custom}")
            r.moves.forEach { line(" move ${q(it.id)} holdSec=${it.holdSec}") }
        }
        s.water.values.sortedBy { it.id }.forEach { line("water ${q(it.id)} at=${q(it.at)} ml=${it.ml}") }
        s.foodEstimates.values.sortedBy { it.meal }.forEach {
            line("food ${q(it.meal)} label=${q(it.label)} kcalLow=${it.kcalLow} kcalHigh=${it.kcalHigh} confirmed=${it.confirmed} barcode=${q(it.barcode)} brand=${q(it.brand)} servings=${num(it.servings)}")
        }
        s.strength.estimates.toSortedMap().forEach { (k, v) -> line("estimate ${q(k)}=${num(v)}") }
        s.strength.margins.toSortedMap().forEach { (ex, m) -> m.toSortedMap().forEach { (tier, v) -> line("margin ${q(ex)} ${q(tier)}=${num(v)}") } }
        line("remappedFrom ${list(s.remappedFrom.sorted())}")
        for ((name, from) in listOf("muscles1" to today, "muscles7" to today.minusDays(6), "musclesAll" to LocalDate.MIN)) {
            s.muscleWork(from, today).entries.sortedBy { it.key.name }.forEach { (m, w) -> line("$name ${m.name} sets=${w.sets} load=${num(w.load)}") }
        }
        dayMix(s.bouts()).toSortedMap().forEach { (d, segs) -> segs.forEach { line("dayMix ${date(d)} ${segment(it)}") } }
        streak(s, emptyList(), today).let {
            val n = it.today
            line("streak days=${it.days} ended=${it.ended} meal=${n.meal} water=${n.water} weighIn=${n.weighIn} workout=${n.workout}")
        }
        var m = mondayOf(s.firstDay() ?: today)
        while (!m.isAfter(today)) {
            week(s, m)
            m = m.plusDays(7)
        }
    }

    private fun record(kind: String, r: SessionRecord) {
        line(
            "$kind ${q(r.id)} program=${q(r.program.id)} programName=${q(r.program.name)} day=${q(r.day.id)} title=${q(r.title)} started=${ts(r.startedAt)} " +
                "durationSec=${r.durationSec} clock=${r.clock} top=${r.top} quick=${r.quick} afterLastSet=${r.afterLastSet}",
        )
        val gaps = r.setGaps
        r.sets.forEachIndexed { i, x -> line(" " + set(x) + " at=${r.setTimes.getOrNull(i)?.let(::ts)} gap=${gaps[Triple(x.exercise, x.tier, x.setIndex)]}") }
    }

    private fun set(x: SetLogged): String = buildString {
        append("set ${q(x.exercise)} ${q(x.tier)} ${q(x.stage)} #${x.setIndex} reps=${x.actualReps}/${x.targetReps} weight=${x.weight}/${x.targetWeight} amrap=${x.amrap}")
        if (x.restSec != null || x.restTargetSec != null) append(" rest=${x.restSec}/${x.restTargetSec}")
        if (x.rpe != null) append(" rpe=${num(x.rpe)}")
        if (x.addedLb != null) append(" added=${num(x.addedLb)}")
        if (x.bodyweightLb != null) append(" bw=${num(x.bodyweightLb)}")
        if (x.sets != null) append(" sets=${x.sets}")
        if (x.left != null || x.right != null) append(" sides=${x.left}/${x.right}")
        if (x.seconds != null || x.targetSeconds != null) append(" seconds=${x.seconds}/${x.targetSeconds}")
    }

    private fun segment(g: Segment) = "${g.kind.name} sec=${g.sec} share=${num(g.share.toDouble())} intensity=${num(g.intensity.toDouble())}"

    private fun best(b: SessionBest) =
        "at=${ts(b.at)} weight=${b.topWeight} reps=${b.topReps} e1rm=${b.e1rm} topOnly=${b.topOnly} sides=${b.left}/${b.right} hold=${b.hold}"

    private fun week(s: AppState, monday: LocalDate) {
        val w = s.week(monday)
        line(
            "week ${date(w.monday)} gymSec=${w.gymSec}/${w.prevGymSec} workouts=${w.workouts} cardioSec=${w.cardioSec}/${w.prevCardioSec} " +
                "cardioSessions=${w.cardioSessions} stretchSec=${w.stretchSec}/${w.prevStretchSec} stretches=${w.stretches} " +
                "bodyWeight=${num(w.bodyWeight)}/${num(w.prevBodyWeight)} days=${w.days.size} lifts=${w.lifts.size}",
        )
        w.byActivity.forEach { line(" activity ${q(it.activity)} name=${q(it.name)} sessions=${it.sessions} sec=${it.sec} distanceM=${it.distanceM}") }
        w.days.toSortedMap().forEach { (d, segs) -> segs.forEach { line(" day ${date(d)} ${segment(it)}") } }
        w.lifts.forEach {
            line(" lift ${q(it.exercise)} ${q(it.tier.id)} stage=${q(it.stage)} first=${it.first}")
            line("  now ${best(it.now)}")
            line("  prev " + (it.prev?.let(::best) ?: "null"))
        }
    }
}
