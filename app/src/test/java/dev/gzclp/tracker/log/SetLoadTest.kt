package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Cycle
import dev.gzclp.tracker.engine.CycleState
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Scheme
import dev.gzclp.tracker.engine.Slot
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.ui.quickDefaults
import dev.gzclp.tracker.ui.rated
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.OffsetDateTime

/** Issue #148: every reader scores a set on the load it moved, by one estimate. Body weight is 180 lb throughout. */
class SetLoadTest {
    private val ppl = Programs.of("ppl")
    private val day = ppl.days[0]
    private val t0 = OffsetDateTime.parse("2026-11-02T18:00:00-08:00")
    private val weighIn = mapOf("bw" to BodyWeight("bw", t0.minusDays(30), 180.0))

    /** A set as the app logs it: a bodyweight move keeps what was added (help negative) and the body weight that day. */
    private fun set(ex: String, w: Int, reps: Int, i: Int = 1, target: Int = reps, targetW: Int = w, bw: Double? = 180.0) =
        SetLogged("s", ex, "cycle", "3x$target", i, target, reps, targetW, w, false,
            addedLb = if (isCalisthenics(ex)) (if (ex.startsWith("assisted_")) -w else w).toDouble() else null,
            bodyweightLb = if (isCalisthenics(ex)) bw else null)

    private fun session(daysIn: Long, vararg sets: SetLogged) =
        SessionRecord("s$daysIn", ppl, day, t0.plusDays(daysIn), 3000, sets.map { it.copy(sessionId = "s$daysIn") })

    private fun state(vararg sessions: SessionRecord, weighIns: Map<String, BodyWeight> = weighIn) =
        AppState(sessions = sessions.toList(), bodyWeights = weighIns)

    private fun AppState.log(id: String) = exerciseLogs().single { it.id == id }

    @Test fun moreHelpIsNeverARecordAndNeverScoresHigher() {
        val st = state(session(0, set("assisted_pull_up", 40, 8)), session(2, set("assisted_pull_up", 60, 8)))
        assertEquals("140 lb moved x8 is 177; 120 lb x8 is 152.", listOf(177, 152), st.log("assisted_pull_up").bests.map { it.e1rm })
        assertEquals(listOf(140, 120), st.log("assisted_pull_up").bests.map { it.topWeight })
        assertEquals(177, st.pastBest("assisted_pull_up"))
    }

    @Test fun addingRepsToABodyweightPullUpRaisesTheEstimate() {
        val st = state(session(0, set("pull_up", 0, 10)), session(2, set("pull_up", 0, 12)))
        assertEquals(listOf(240, 252), st.log("pull_up").bests.map { it.e1rm })
        assertEquals(252, st.pastBest("pull_up"))
    }

    @Test fun theWeekViewShowsAddedRepsAsAGain() {
        val st = state(session(0, set("pull_up", 0, 10)), session(7, set("pull_up", 0, 12, target = 10)))
        val lift = st.week(LocalDate.parse("2026-11-09")).lifts.single()
        assertEquals("A cycle slot compares like with like: the same week (stage) of the last cycle.", 12, lift.now.e1rm - lift.prev!!.e1rm)
    }

    @Test fun pushUpsThreeByTwentyChartARealNumber() {
        val st = state(session(0, set("push_up", 0, 20, 1), set("push_up", 0, 20, 2), set("push_up", 0, 20, 3)))
        assertEquals("0.65 x 180 = 117 lb, reps capped at 12: 117 x 1.4 = 164.", listOf(164), st.log("push_up").bests.map { it.e1rm })
    }

    @Test fun repsPastTwelveCountAsTwelve() {
        val st = state(session(0, set("squat", 205, 5)), session(2, set("squat", 95, 100)))
        assertEquals("205 x 5 is 239; 95 x 100 counts as 95 x 12, 133.", listOf(239, 133), st.log("squat").bests.map { it.e1rm })
        assertEquals(239, st.pastBest("squat"))
        assertEquals(239, rated(st.log("squat"))!!.lb)
        val threeByTwelve = Exercise("squat", "Squat", Tier.CUSTOM, Scheme(3, 12, false), null, 0, wave = Wave(3, listOf(12, 12, 12)))
        val onlyHighReps = state(session(2, set("squat", 95, 100)))
        assertEquals(95, Commands.estimate(onlyHighReps, threeByTwelve, Plates()))
    }

    @Test fun aBodyweightSetWithNoBodyWeightHasNoLoad() {
        val st = state(session(0, set("pull_up", 45, 5, bw = null)), weighIns = emptyMap())
        assertTrue(st.log("pull_up").bests.isEmpty())
        assertNull(st.pastBest("pull_up"))
    }

    @Test fun aSetLoggedBeforeSnapshotsUsesTheBodyWeightThatDay() {
        val old = SetLogged("s", "pull_up", "cycle", "3x10", 1, 10, 10, 0, 0, false)
        val st = state(session(0, old), weighIns = weighIn + ("later" to BodyWeight("later", t0.plusDays(5), 200.0)))
        assertEquals(listOf(240), st.log("pull_up").bests.map { it.e1rm })
    }

    @Test fun aWeightSheetPrefillWorksInLoad() {
        val twelve = Exercise("pull_up", "Pull-up", Tier.CUSTOM, Scheme(3, 12, false), null, 0, wave = Wave(3, listOf(12, 12, 12)))
        assertEquals("205 lb x5 is 239; at 12 reps that is 171 lb, under the body weight: nothing added.", 0, Commands.estimate(state(session(0, set("pull_up", 25, 5))), twelve, Plates()))
    }

    @Test fun anAssistedCycleMovesTowardLessHelp() {
        val st = AppState(cycle = mapOf("assisted_pull_up" to CycleState(40)))
        val weeks = (0..2).map { w -> st.copy(cycle = mapOf("assisted_pull_up" to CycleState(40, w))).exercise(Slot("assisted_pull_up", Tier.CYCLE)).weight }
        assertEquals(listOf(40, 35, 30), weeks)
        assertEquals(listOf(5, 0, 0), (0..2).map { w -> st.copy(cycle = mapOf("assisted_pull_up" to CycleState(5, w))).exercise(Slot("assisted_pull_up", Tier.CYCLE)).weight })
        assertEquals(CycleState(35), Cycle.advance(CycleState(40, 2), listOf(8, 8, 8), st.bump("assisted_pull_up"))!!.second)
        assertEquals(CycleState(45), Cycle.advance(CycleState(40, 2), listOf(8, 8, 8), st.bump("pull_up"))!!.second)
        assertEquals("Suggest 5 lb less help or pull-up", calisthenicsProgression("assisted_pull_up", List(3) { set("assisted_pull_up", 40, 12, it + 1) }).suggestion)
    }

    @Test fun anAssistedPlanNeverOffersMoreHelp() {
        val sets = (1..3).map { set("assisted_pull_up", 40, 12, it, target = 8) }
        val st = AppState(bodyWeights = weighIn, strength = StrengthState().observeSets(sets, emptyMap()))
        val ex = Exercise("assisted_pull_up", "Assisted pull-up", Tier.CYCLE, Scheme(3, 8, false), 40, 2)
        val offer = st.strengthSuggestion(ex, st.strength)
        assertFalse("offered $offer lb of help", offer != null && st.shouldSuggest(ex, offer))
    }

    @Test fun aMissedFixedSetIsScoredAsTakenToFailure() {
        val st = StrengthState().observeSets(listOf(set("squat", 200, 7, target = 10)), emptyMap())
        assertEquals("200 x 7 against 10: at failure that is 200 x (1 + 7/30), not 200 x (1 + 9/30).", 246.67, st.estimate("squat")!!, 0.01)
    }

    @Test fun aWeightedSetIsMeasuredAgainstItsOwnPlan() {
        val st = StrengthState().observeSets(listOf(set("pull_up", 25, 8, targetW = 10)), emptyMap())
        assertEquals("Planned +10 x8 is 190 lb, done +25 x8 is 205 lb: a margin of 205 / 190.", 205.0 / 190.0, st.margin("pull_up", "cycle")!!, 0.001)
    }

    @Test fun aBodyweightPlanEditIsNotALoad() {
        val start = StrengthState(estimates = mapOf("pull_up" to 240.0))
        val edit = ProgressionEvent("pull_up", "cycle", "manual_edit", 0, 10, "3x8", "3x8")
        assertEquals(240.0, start.observeProgression(edit).estimate("pull_up")!!, 0.001)
    }

    @Test fun aCustomMoveOnABodyweightParentFeedsTheModelItsLoad() {
        val meta = mapOf("band_pull" to ExerciseMeta("band_pull", parent = "pull_up"))
        val set = SetLogged("s", "band_pull", "cycle", "3x10", 1, 10, 10, 0, 0, false)
        val st = StrengthState().observeSets(listOf(set), meta) { 180.0 }
        assertEquals("180 lb x10 with 2 in reserve: 180 x (1 + 12/30).", 252.0, st.estimate("band_pull")!!, 0.001)
    }

    @Test fun aCustomMoveOnAnAssistedParentCountsItsWeightAsHelp() {
        val meta = mapOf("band_pull" to ExerciseMeta("band_pull", parent = "assisted_pull_up"))
        val old = SetLogged("s", "band_pull", "cycle", "3x8", 1, 8, 8, 40, 40, false)
        assertEquals("180 lb less 40 lb of help", 140.0, old.load(meta, 180.0)!!, 0.0)
        val st = AppState(exerciseMeta = meta)
        assertEquals(-st.step("pull_up"), st.step("band_pull"))
        assertEquals(-st.bump("pull_up"), st.bump("band_pull"))
        assertEquals("Suggest 5 lb less help", calisthenicsProgression("band_pull", List(3) { old.copy(actualReps = 12, setIndex = it + 1) }, meta["band_pull"]).suggestion)
    }

    @Test fun helpStoredAsAddedWeightBeforeTheAssistedRuleStillCountsAsHelp() {
        val meta = mapOf("band_pull" to ExerciseMeta("band_pull", parent = "assisted_pull_up"))
        val before = SetLogged("s", "band_pull", "cycle", "3x8", 1, 8, 8, 40, 40, false, addedLb = 40.0, bodyweightLb = 180.0)
        val after = before.copy(addedLb = -40.0)
        assertEquals("A set logged before the rule and one after both move 180 less 40.", listOf(140.0, 140.0), listOf(before, after).map { it.load(meta, null) })
        val st = AppState(exerciseMeta = meta, sessions = listOf(session(0, before), session(2, after)))
        assertEquals("The chart does not drop on the day of the update.", listOf(177, 177), st.log("band_pull").bests.map { it.e1rm })
    }

    @Test fun aQuickLogOfAnAssistedMoveStartsFromTheHelpAsTyped() {
        val st = state(session(0, set("assisted_pull_up", 40, 8)))
        assertEquals("40 lb of help, stored as -40, prefills 40.", 40, quickDefaults(st, "assisted_pull_up").third)
    }
}
