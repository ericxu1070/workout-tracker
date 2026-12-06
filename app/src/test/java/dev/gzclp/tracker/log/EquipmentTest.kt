package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Equipment
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.ui.LibraryFilter
import dev.gzclp.tracker.ui.MuscleGroup
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** What each exercise is done with, and the library filters that read it. */
class EquipmentTest {
    @Test fun barbellMovesAreTheOnesThatShowPlates() {
        assertEquals(setOf("squat", "bench", "deadlift", "ohp", "barbell_row", "barbell_curl", "romanian_deadlift", "incline_bench_press", "close_grip_bench_press", "preacher_curl", "skullcrusher", "front_squat", "hip_thrust"), Catalog.barbell)
    }

    @Test fun everyCatalogMoveHasEquipmentAndBodyweightMeansABodyweightFactor() {
        for (m in Catalog.all) {
            val e = equipmentOf(m.id)
            assertTrue(m.id, e != Equipment.Other)
            assertEquals(m.id, isCalisthenics(m.id), e == Equipment.Bodyweight)
        }
    }

    @Test fun aCustomExerciseIsReadFromTheWordsOfItsName() {
        assertEquals(Equipment.Cable, equipmentOf("cable_kickback"))
        assertEquals(Equipment.Dumbbell, equipmentOf("db_shrug"))
        assertEquals(Equipment.Barbell, equipmentOf("ez_bar_curl"))
        assertEquals(Equipment.Machine, equipmentOf("smith_machine_squat"))
        assertEquals(Equipment.Bodyweight, equipmentOf("bw_lunge"))
        assertEquals(Equipment.Other, equipmentOf("decline_sit_up"))
    }

    /** Setup writes a define line per catalog move, which rebuilds each Move without its equipment. */
    @Test fun filtersHoldInALogThatDefinedEveryMoveAgain() {
        val state = Commands.setup(Lift.entries.associateWith { 100 }, Programs.GZCLP).fold(AppState()) { s, e -> s.apply(Entry(s.lastSeq + 1, java.time.OffsetDateTime.now(), e)) }
        val cable = state.moves.keys.filter { LibraryFilter(equipment = Equipment.Cable).keeps(it) }.toSet()
        assertEquals(setOf("lat_pulldown", "seated_cable_row", "chest_fly", "face_pull", "tricep_pushdown", "cable_rear_delt_fly", "cable_lateral_raise", "straight_arm_pulldown", "cable_curl", "cable_crunch", "single_arm_cable_rear_delt_fly", "single_arm_cable_lateral_raise", "single_arm_cable_curl"), cable)
        val chestCable = state.moves.keys.filter { LibraryFilter(Muscle.CHEST, Equipment.Cable).keeps(it) }
        assertEquals(listOf("chest_fly"), chestCable)
        assertTrue(state.moves.keys.filter { LibraryFilter(Muscle.REAR_DELTS).keeps(it) }.containsAll(listOf("rear_delt_fly", "face_pull")))
    }

    @Test fun weeklyVolumeGroupsKeepTheirMovesNowThatTheyReadTheMuscleTable() {
        val was = mapOf(
            MuscleGroup.Legs to "squat leg_press leg_curl leg_extension calf_raise romanian_deadlift pistol_squat",
            MuscleGroup.Chest to "bench incline_db_press chest_fly push_up dip",
            MuscleGroup.Arms to "barbell_curl hammer_curl tricep_pushdown overhead_tricep_extension",
            MuscleGroup.Shoulders to "ohp lateral_raise handstand_press",
            MuscleGroup.Pull to "deadlift barbell_row lat_pulldown dumbbell_row seated_cable_row face_pull rear_delt_fly pull_up chin_up muscle_up inverted_row",
        )
        for ((g, ids) in was) for (id in ids.split(" ")) assertEquals(id, g, MuscleGroup.of(id))
        assertEquals(MuscleGroup.Chest, MuscleGroup.of("ring_dips"))
        assertEquals(MuscleGroup.Pull, MuscleGroup.of("farmers_walk"))
    }
}
