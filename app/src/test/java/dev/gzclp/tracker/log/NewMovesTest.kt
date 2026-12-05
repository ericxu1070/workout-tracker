package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Equipment
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.ui.libraryMoves
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.OffsetDateTime

/** Catalog moves a user may already have made himself: his sets stay his, under the catalog move. */
class NewMovesTest {
    @get:Rule val tmp = TemporaryFolder()

    private val t1 = OffsetDateTime.parse("2026-11-24T09:00:00-08:00")

    /** A log where he made [id] named [name] and quick-logged two sets of 12 at 90 lb. */
    private fun log(id: String, name: String): File = File(tmp.root, "gzclp-log.jsonl").apply {
        writeText(listOf(
            """{"v":2,"seq":1,"ts":"2026-11-01T09:00:00-08:00","type":"program_start","five_rm":{"squat":200,"bench":150,"deadlift":250,"ohp":100},"program":"gzclp"}""",
            """{"v":2,"seq":2,"ts":"2026-11-02T18:00:00-08:00","type":"exercise_define","exercise":"$id","name":"$name","lower":false}""",
            """{"v":2,"seq":3,"ts":"2026-11-02T18:00:00-08:00","type":"session_start","session_id":"s1","program":"gzclp","day":"A1","mode":"quick","counts":false}""",
            """{"v":2,"seq":4,"ts":"2026-11-02T18:00:00-08:00","type":"set","session_id":"s1","exercise":"$id","tier":"custom","stage":"2x12","set_index":1,"target_reps":12,"actual_reps":12,"target_weight":0,"weight":90,"amrap":false}""",
            """{"v":2,"seq":5,"ts":"2026-11-02T18:00:00-08:00","type":"set","session_id":"s1","exercise":"$id","tier":"custom","stage":"2x12","set_index":2,"target_reps":12,"actual_reps":12,"target_weight":0,"weight":90,"amrap":false}""",
            """{"v":2,"seq":6,"ts":"2026-11-02T18:00:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-11-02T17:55:00-08:00","duration_sec":300,"counts":false}""",
        ).joinToString("") { it + "\n" })
    }

    @Test fun hisOwnPecDeckIsTheCatalogOneWithItsHistory() {
        val store = Store(log("pec_deck", "Pec deck"))
        store.dispatch(t1, Commands::merge)
        val s = store.state.value
        val logs = s.exerciseLogs()
        assertEquals(listOf("pec_deck"), logs.map { it.id })
        assertEquals(listOf(90, 90), logs.single().sessions.flatMap { it.second }.map { it.weight })
        assertEquals("Pec deck", s.name("pec_deck"))
        assertEquals(Equipment.Machine, equipmentOf("pec_deck"))
        assertTrue(Motions.known("pec_deck"))
        assertFalse(libraryMoves(s, logs.mapTo(HashSet()) { it.id }).any { it.id == "pec_deck" })
    }

    @Test fun aPecDeckSpelledAnotherWayMergesIntoIt() {
        val store = Store(log("pec_dec", "Pec dec"))
        store.dispatch(t1, Commands::merge)
        val s = store.state.value
        assertFalse("pec_dec" in s.moves)
        assertEquals(listOf("pec_deck"), s.exerciseLogs().map { it.id })
        assertEquals(24, s.exerciseLogs().single().sessions.flatMap { it.second }.sumOf { it.actualReps })
    }

    /** So a move he typed by its usual name already has the catalog's id; four older moves predate this and keep theirs. */
    @Test fun everyCatalogIdIsTheOneHisTypedNameWouldGet() {
        val older = setOf("bench", "ohp", "chest_fly", "incline_db_press")
        for (m in Catalog.all) if (m.id !in older) assertEquals(m.name, m.id, m.name.lowercase().replace(Regex("[^a-z0-9]+"), "_").trim('_'))
    }
}
