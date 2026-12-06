package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Descriptions
import dev.gzclp.tracker.engine.Equipment
import dev.gzclp.tracker.engine.Ladders
import dev.gzclp.tracker.form.Motions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.OffsetDateTime
import kotlin.math.roundToInt

/** The isometric holds and one-sided moves (#187, items 13 and 14), and what his own spelling of one reads as once it is in the catalog. */
class HoldsAndOneSidedTest {
    @get:Rule val tmp = TemporaryFolder()

    /** Each new move and what it is done with. */
    private val gear = mapOf(
        "side_plank" to Equipment.Bodyweight,
        "wall_sit" to Equipment.Bodyweight,
        "dead_hang" to Equipment.Bodyweight,
        "flexed_arm_hang" to Equipment.Bodyweight,
        "l_sit" to Equipment.Bodyweight,
        "hollow_hold" to Equipment.Bodyweight,
        "superman_hold" to Equipment.Bodyweight,
        "wall_handstand_hold" to Equipment.Bodyweight,
        "glute_bridge_hold" to Equipment.Bodyweight,
        "single_leg_deadlift" to Equipment.Dumbbell,
        "one_arm_push_up" to Equipment.Bodyweight,
        "one_arm_pull_up" to Equipment.Bodyweight,
        "single_leg_calf_raise" to Equipment.Dumbbell,
        "single_arm_rear_delt_fly" to Equipment.Dumbbell,
        "single_arm_cable_rear_delt_fly" to Equipment.Cable,
        "single_arm_lateral_raise" to Equipment.Dumbbell,
        "single_arm_cable_lateral_raise" to Equipment.Cable,
        "single_arm_cable_curl" to Equipment.Cable,
        "single_arm_dumbbell_curl" to Equipment.Dumbbell,
    )

    @Test fun everyNewMoveIsACatalogMoveWithEverythingAnOldOneHas() {
        for ((id, e) in gear) {
            assertTrue(id, Catalog.all.any { it.id == id })
            assertEquals(id, e, equipmentOf(id))
            assertEquals(id, e == Equipment.Bodyweight, defaultBodyweightFactor(id) != null)
            assertNotNull(id, Muscles.of(id))
            assertNotNull(id, Descriptions.of(id))
            assertTrue(id, Motions.known(id))
        }
    }

    @Test fun theOneArmMovesTopThePushUpAndPullUpLadders() {
        assertEquals(listOf("incline_push_up", "knee_push_up", "push_up", "diamond_push_up", "archer_push_up", "one_arm_push_up"), Ladders.of("one_arm_push_up"))
        assertEquals("one_arm_push_up", Ladders.next("archer_push_up"))
        assertEquals("one_arm_pull_up", Ladders.next("muscle_up"))
        assertEquals("one_arm_pull_up", Ladders.of("pull_up")!!.last())
        assertEquals("one-arm push-up", harderVariation("archer_push_up"))
        assertEquals("one-arm pull-up", harderVariation("muscle_up"))
        assertNull(harderVariation("one_arm_push_up"))
    }

    @Test fun aHoldStandsOnNoLadder() {
        for (id in gear.keys.filterNot { it.startsWith("one_arm_") }) assertNull(id, Ladders.of(id))
    }

    @Test fun aHarderStepNeverRecordsLessLoadThanTheOneBefore() {
        for (ladder in Ladders.all) for ((a, b) in ladder.zipWithNext()) {
            if (a.startsWith("one_arm_") || b.startsWith("one_arm_")) assertTrue("$a then $b", defaultBodyweightFactor(b)!! >= defaultBodyweightFactor(a)!!)
        }
    }

    private val t1 = OffsetDateTime.parse("2026-11-24T09:00:00-08:00")

    /** A log where he weighed 180 lb, made [id] named [name] and quick-logged two sets of 10 at [weight] lb. */
    private fun log(id: String, name: String, weight: Int): File = File(tmp.root, "gzclp-log.jsonl").apply {
        writeText(listOf(
            """{"v":2,"seq":1,"ts":"2026-11-01T09:00:00-08:00","type":"program_start","five_rm":{"squat":200,"bench":150,"deadlift":250,"ohp":100},"program":"gzclp"}""",
            """{"v":2,"seq":2,"ts":"2026-11-01T09:00:00-08:00","type":"body_weight","entry_id":"w1","at":"2026-11-01T07:00:00-08:00","weight":180.0}""",
            """{"v":2,"seq":3,"ts":"2026-11-02T18:00:00-08:00","type":"exercise_define","exercise":"$id","name":"$name","lower":false}""",
            """{"v":2,"seq":4,"ts":"2026-11-02T18:00:00-08:00","type":"session_start","session_id":"s1","program":"gzclp","day":"A1","mode":"quick","counts":false}""",
            """{"v":2,"seq":5,"ts":"2026-11-02T18:00:00-08:00","type":"set","session_id":"s1","exercise":"$id","tier":"custom","stage":"2x10","set_index":1,"target_reps":10,"actual_reps":10,"target_weight":0,"weight":$weight,"amrap":false}""",
            """{"v":2,"seq":6,"ts":"2026-11-02T18:00:00-08:00","type":"set","session_id":"s1","exercise":"$id","tier":"custom","stage":"2x10","set_index":2,"target_reps":10,"actual_reps":10,"target_weight":0,"weight":$weight,"amrap":false}""",
            """{"v":2,"seq":7,"ts":"2026-11-02T18:00:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-11-02T17:55:00-08:00","duration_sec":300,"counts":false}""",
        ).joinToString("") { it + "\n" })
    }

    /** His log after the merge, folded from [id] named [name]. */
    private fun merged(id: String, name: String, weight: Int): AppState {
        val store = Store(log(id, name, weight))
        store.dispatch(t1, Commands::merge)
        return store.state.value
    }

    @Test fun aWallSitSpelledAnotherWayMergesWithItsSetsAndCarriesHisBody() {
        val s = merged("wall_sits", "Wall sits", 0)
        assertFalse("wall_sits" in s.moves)
        assertEquals(listOf("wall_sit"), s.exerciseLogs().map { it.id })
        assertEquals(20, s.exerciseLogs().single().sessions.flatMap { it.second }.sumOf { it.actualReps })
        assertEquals((0.88 * 180).roundToInt(), s.exerciseLogs().single().bests.single().topWeight)
    }

    @Test fun aSingleLegRdlIsTheSingleLegDeadliftWithItsWeight() {
        val s = merged("single_leg_rdl", "Single-leg RDL", 30)
        assertFalse("single_leg_rdl" in s.moves)
        assertEquals(listOf("single_leg_deadlift"), s.exerciseLogs().map { it.id })
        assertEquals(30, s.exerciseLogs().single().bests.single().topWeight)
    }

    @Test fun hisOwnOneArmPushUpKeepsItsHistoryUnderTheCatalogMove() {
        val s = merged("one_arm_pushups", "One arm pushups", 0)
        assertEquals(listOf("one_arm_push_up"), s.exerciseLogs().map { it.id })
        assertEquals((0.65 * 180).roundToInt(), s.exerciseLogs().single().bests.single().topWeight)
    }

    /** A spelling that could be either the dumbbell or the cable move stays his own. */
    @Test fun aSpellingThatNamesTwoMovesIsNotMerged() {
        val s = merged("single_arm_curl", "Single arm curl", 25)
        assertEquals(listOf("single_arm_curl"), s.exerciseLogs().map { it.id })
    }
}
