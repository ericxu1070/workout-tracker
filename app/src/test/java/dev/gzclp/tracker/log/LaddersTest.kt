package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Equipment
import dev.gzclp.tracker.engine.Ladders
import dev.gzclp.tracker.form.Motions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.OffsetDateTime
import kotlin.math.roundToInt

/** The calisthenics ladders, and what a bodyweight move he logged before it was in the catalog reads as once it is. */
class LaddersTest {
    @get:Rule val tmp = TemporaryFolder()

    private val learn = listOf(
        "incline_push_up", "knee_push_up", "diamond_push_up", "archer_push_up", "pike_push_up", "scapular_pull_up", "negative_pull_up",
        "l_sit_pull_up", "archer_pull_up", "bench_dip", "ring_dip", "bodyweight_squat", "bulgarian_split_squat", "shrimp_squat",
        "glute_bridge", "nordic_curl", "hanging_knee_raise", "hanging_leg_raise", "toes_to_bar",
    )

    @Test fun everyNewMoveIsABodyweightCatalogMoveWithEverythingAnOldOneHas() {
        for (id in learn + "ab_wheel_rollout") {
            assertTrue(id, Catalog.all.any { it.id == id })
            assertNotNull(id, defaultBodyweightFactor(id))
            assertEquals(id, Equipment.Bodyweight, equipmentOf(id))
            assertNotNull(id, Muscles.of(id))
            assertNotNull(id, dev.gzclp.tracker.engine.Descriptions.of(id))
            assertTrue(id, Motions.known(id))
        }
    }

    @Test fun eachMoveIsOnOneLadderOfBodyweightMoves() {
        val all = Ladders.all.flatten()
        assertEquals(all.size, all.toSet().size)
        assertTrue(all.all(::isCalisthenics))
        assertTrue(learn.all { Ladders.of(it) != null })
    }

    @Test fun aLadderSaysWhatToMasterFirstAndWhatComesNext() {
        assertEquals(listOf("incline_push_up", "knee_push_up", "push_up", "diamond_push_up", "archer_push_up"), Ladders.of("knee_push_up"))
        assertEquals("push_up", Ladders.next("knee_push_up"))
        assertEquals("handstand_press", Ladders.next("pike_push_up"))
        assertEquals(null, Ladders.next("toes_to_bar"))
        assertEquals(null, Ladders.of("ab_wheel_rollout"))
    }

    @Test fun progressionNamesTheNextStepWhereNoOlderSuggestionDoes() {
        assertEquals("push-up", harderVariation("knee_push_up"))
        assertEquals("hanging leg raise", harderVariation("hanging_knee_raise"))
        assertEquals("weighted push-up or dip", harderVariation("push_up"))
        assertEquals(null, harderVariation("archer_push_up"))
    }

    private val t1 = OffsetDateTime.parse("2026-11-24T09:00:00-08:00")

    /** A log where he weighed 180 lb, made [id] named [name] and quick-logged two sets of 10 at [weight] lb. */
    private fun log(id: String, name: String, weight: Int): File = File(tmp.root, "gzclp-log.jsonl").apply {
        writeText(listOf(
            """{"v":2,"seq":1,"ts":"2026-11-01T09:00:00-08:00","type":"program_start","five_rm":{"squat":200,"bench":150,"deadlift":250,"ohp":100},"program":"gzclp"}""",
            """{"v":2,"seq":2,"ts":"2026-11-01T09:00:00-08:00","type":"body_weight","entry_id":"w1","at":"2026-11-01T07:00:00-08:00","weight":180.0}""",
            """{"v":2,"seq":3,"ts":"2026-11-02T18:00:00-08:00","type":"exercise_define","exercise":"$id","name":"$name","lower":true}""",
            """{"v":2,"seq":4,"ts":"2026-11-02T18:00:00-08:00","type":"session_start","session_id":"s1","program":"gzclp","day":"A1","mode":"quick","counts":false}""",
            """{"v":2,"seq":5,"ts":"2026-11-02T18:00:00-08:00","type":"set","session_id":"s1","exercise":"$id","tier":"custom","stage":"2x10","set_index":1,"target_reps":10,"actual_reps":10,"target_weight":0,"weight":$weight,"amrap":false}""",
            """{"v":2,"seq":6,"ts":"2026-11-02T18:00:00-08:00","type":"set","session_id":"s1","exercise":"$id","tier":"custom","stage":"2x10","set_index":2,"target_reps":10,"actual_reps":10,"target_weight":0,"weight":$weight,"amrap":false}""",
            """{"v":2,"seq":7,"ts":"2026-11-02T18:00:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-11-02T17:55:00-08:00","duration_sec":300,"counts":false}""",
        ).joinToString("") { it + "\n" })
    }

    /** The heaviest load his [id] sets carried, by the calisthenics reading. */
    private fun load(id: String, name: String, weight: Int): Pair<AppState, Int> {
        val store = Store(log(id, name, weight))
        store.dispatch(t1, Commands::merge)
        val s = store.state.value
        return s to s.exerciseLogs().single().bests.single().topWeight
    }

    /** The weight he typed for his own move was what he held: his body's share is added to it, never read in its place. */
    @Test fun hisOwnSplitSquatWithDumbbellsKeepsThemAsAddedWeight() {
        val (s, lb) = load("bulgarian_split_squat", "Bulgarian split squat", 40)
        assertEquals(listOf("bulgarian_split_squat"), s.exerciseLogs().map { it.id })
        assertEquals((0.84 * 180 + 40).roundToInt(), lb)
    }

    @Test fun hisOwnLegRaiseAtNoWeightIsHisLegs() {
        assertEquals((0.32 * 180).roundToInt(), load("hanging_leg_raise", "Hanging leg raise", 0).second)
    }

    @Test fun aSplitSquatSpelledAnotherWayMergesWithItsSets() {
        val (s, lb) = load("bss", "BSS", 40)
        assertFalse("bss" in s.moves)
        assertEquals(listOf("bulgarian_split_squat"), s.exerciseLogs().map { it.id })
        assertEquals(20, s.exerciseLogs().single().sessions.flatMap { it.second }.sumOf { it.actualReps })
        assertEquals((0.84 * 180 + 40).roundToInt(), lb)
    }
}
