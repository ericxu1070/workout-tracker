package dev.gzclp.tracker.log

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate

class GoldenLogTest {
    private val today: LocalDate = LocalDate.parse("2030-03-15")
    private val lines = javaClass.getResource("/fixtures/golden-log.jsonl")!!.readText().lines().filter { it.isNotBlank() }
    private val entries = lines.mapNotNull { LogCodec.decode(it) }

    @Test
    fun foldsToTheGoldenDigest() {
        val digest = digest()
        if (System.getProperty("gzclp.updateGolden") != null) {
            File("src/test/resources/fixtures/golden-log.digest.txt").writeText(digest)
            return
        }
        assertEquals(javaClass.getResource("/fixtures/golden-log.digest.txt")!!.readText(), digest)
    }

    @Test
    fun coversEveryEventType() {
        val all = Event.serializer().descriptor.getElementDescriptor(1).let { d -> (0 until d.elementsCount).map(d::getElementName) }.toSet()
        val seen = lines.mapNotNull { Regex("\"type\":\"([a-z_]+)\"").find(it)?.groupValues?.get(1) }.toSet()
        assertTrue("event types missing from the golden log: ${all - seen}", seen.containsAll(all))
    }

    private fun digest(): String {
        val s = AppState.fold(entries)
        val b = StringBuilder()
        fun p(x: Any?) = b.append(x).append('\n')
        p("lines=${lines.size} decoded=${entries.size} undecodable=${lines.size - entries.size}")
        p("events=" + entries.groupingBy { it.event::class.simpleName ?: "?" }.eachCount().toSortedMap())
        p("started=${s.started} program=${s.programId} nextDay=${s.nextDay.id}:${s.nextDay.title}")
        p("fiveRm=" + s.fiveRm.toSortedMap())
        p("gz=" + s.gz.entries.map { "${it.key.first}/${it.key.second}=${it.value}" }.sorted())
        p("cycle=" + s.cycle.toSortedMap())
        p("custom=" + s.custom.entries.map { "${it.key}=${it.value}" }.sorted())
        p("customPrograms=" + s.customPrograms.keys.sorted())
        p("dayLists=" + s.dayLists.entries.map { "${it.key}=${it.value}" }.sorted())
        p("next=" + s.next.toSortedMap())
        p("active=${s.active?.id} cardioActive=${s.cardioActive != null}")
        p("sessions=${s.sessions.size} empty=${s.sessions.count { it.sets.isEmpty() }} top=${s.sessions.count { it.top }} quick=${s.sessions.count { it.quick }}")
        s.sessions.forEach { r ->
            p("  ${r.id} ${r.startedAt} ${r.program.id}/${r.day.id} ${r.title} dur=${r.durationSec} top=${r.top} quick=${r.quick}")
            r.sets.forEach { x -> p("    ${x.exercise}/${x.tier}#${x.setIndex} ${x.actualReps}x${x.weight}") }
        }
        p("bodyWeights=" + s.bodyWeights.values.map { "${it.id}=${it.lb}" }.sorted())
        p("cardio=" + s.cardio.values.map { "${it.id}:${it.activity}:${it.durationSec}" }.sorted())
        p("stretches=" + s.stretches.keys.sorted() + " customStretches=" + s.customStretches.keys.sorted())
        p("water=" + s.water.keys.sorted())
        p("foodEstimates=" + s.foodEstimates.keys.sorted())
        p("exerciseMeta=" + s.exerciseMeta.keys.sorted() + " remappedFrom=" + s.remappedFrom.sorted())
        p("streak=" + streak(s, emptyList(), today).let { "${it.days} ended=${it.ended}" })
        var m = mondayOf(s.firstDay() ?: today)
        while (!m.isAfter(today)) {
            val w = s.week(m)
            p("week $m workouts=${w.workouts} gym=${w.gymSec} cardio=${w.cardioSessions}/${w.cardioSec} stretches=${w.stretches}/${w.stretchSec} days=${w.days.keys.sorted()} lifts=${w.lifts.size}")
            m = m.plusDays(7)
        }
        p("oneOffs=${s.oneOffs.size}")
        s.oneOffs.values.sortedBy { it.id }.forEach { r ->
            p("  ${r.id} ${r.startedAt} ${r.program.id}/${r.day.id} ${r.title} dur=${r.durationSec} top=${r.top} quick=${r.quick}")
            r.sets.forEach { x -> p("    ${x.exercise}/${x.tier}#${x.setIndex} ${x.stage} ${x.actualReps}x${x.weight} added=${x.addedLb} bw=${x.bodyweightLb} sec=${x.seconds} left=${x.left} right=${x.right}") }
        }
        p("records=" + s.records.map { it.id })
        p("muscles " + today + "=" + s.muscleWork(today, today).entries.map { "${it.key}=${it.value.sets}" }.sorted())
        p("days=" + dayMix(s.bouts()).keys.sorted())
        return b.toString()
    }
}
