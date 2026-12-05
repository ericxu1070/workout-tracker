package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.ChangeKind
import dev.gzclp.tracker.engine.E1RM_MAX_REPS
import dev.gzclp.tracker.engine.ProgramDay
import dev.gzclp.tracker.engine.Schemes
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.e1rm
import dev.gzclp.tracker.engine.rirForSet
import dev.gzclp.tracker.engine.round5
import dev.gzclp.tracker.engine.suggestLoad
import dev.gzclp.tracker.engine.targetRir
import dev.gzclp.tracker.engine.updateEma

/**
 * In-memory state of estimated 1RMs per exercise, rebuilt dynamically from the log.
 * [margins] is, per exercise and tier, how far the lifter's own sets and weight edits beat that tier's current plan, as a factor:
 * 1 for sets done as written, and [ANY_TIER] for a tier with no plan raise yet. Evidence on one tier reaches every tier of the exercise;
 * raising a tier's plan (progression, an edit, a taken offer) divides its factor by the raise, so a margin is offered once.
 * Starting weights never touch it.
 */
data class StrengthState(
    val estimates: Map<String, Double> = emptyMap(),
    val margins: Map<String, Map<String, Double>> = emptyMap(),
) {

    fun estimate(exercise: String): Double? = estimates[exercise]

    fun suggest(exercise: String, reps: Int, targetRir: Double): Int? {
        val e1rm = estimate(exercise) ?: return null
        return suggestLoad(e1rm, reps, targetRir)
    }

    /** Never suggests more than a 10% drop from [currentWeight] at once. */
    fun suggest(exercise: String, reps: Int, targetRir: Double, currentWeight: Int?): Int? {
        val raw = suggest(exercise, reps, targetRir) ?: return null
        if (currentWeight != null && currentWeight > 0) {
            val minAllowed = round5(currentWeight * 0.90)
            return maxOf(raw, minAllowed)
        }
        return raw
    }

    /**
     * [suggest], but never above [currentWeight] scaled by the lifter's margin, so only beating a prescription offers more,
     * and by as much as it was beaten. Null until the lifter has sets or weight edits for [exercise].
     */
    fun suggestFromMargin(exercise: String, tier: String, reps: Int, targetRir: Double, currentWeight: Int): Int? {
        val supported = round5(currentWeight * (margin(exercise, tier) ?: return null))
        return suggest(exercise, reps, targetRir, currentWeight)?.let { minOf(it, supported) }
    }

    fun margin(exercise: String, tier: String): Double? = margins[exercise]?.let { it[tier] ?: it[ANY_TIER] }

    /** Folds [factor], measured against a plan of [exercise], into every tier of it. */
    fun observeMargin(exercise: String, factor: Double, alphaUp: Double = 0.4, alphaDown: Double = 0.15): StrengthState {
        if (factor <= 0.0) return this
        val m = margins[exercise].orEmpty()
        return copy(margins = margins + (exercise to (m.keys + ANY_TIER).associateWith { updateEma(m[it], factor, alphaUp, alphaDown) }))
    }

    /** [tier]'s plan of [exercise] went up by [raise] (a factor over 1): that much of its margin is used up. */
    fun observeRaise(exercise: String, tier: String, raise: Double): StrengthState {
        val m = margin(exercise, tier) ?: return this
        return copy(margins = margins + (exercise to margins[exercise]!! + (tier to m / raise)))
    }

    fun observeSession(exercise: String, bestE1rm: Double): StrengthState {
        if (bestE1rm <= 0.0) return this
        val prev = estimates[exercise]
        val updated = updateEma(prev, bestE1rm)
        return copy(estimates = estimates + (exercise to updated))
    }

    fun observeManualEdit(exercise: String, loadLb: Double, reps: Int): StrengthState {
        if (reps > E1RM_MAX_REPS || reps <= 0 || loadLb <= 0.0) return this
        val obs = e1rm(loadLb, reps, rir = 2.0)
        if (obs <= 0.0) return this
        val prev = estimates[exercise]
        val updated = updateEma(prev, obs, alphaUp = 0.6, alphaDown = 0.6)
        return copy(estimates = estimates + (exercise to updated))
    }

    companion object {
        const val ANY_TIER = "*"
        private val STAGE_REPS_REGEX = Regex("""\d+x(\d+)""")

        fun parsePrescribedReps(stage: String, tier: String? = null): Int? {
            STAGE_REPS_REGEX.find(stage)?.groupValues?.get(1)?.toIntOrNull()?.let { return it }
            val t = tier?.let(Tier::of) ?: return null
            return Schemes.of(t).firstOrNull()?.reps
        }
    }
}

/**
 * Folds [sets] in as one session: each exercise's best e1RM on its [load] updates its EMA,
 * and its best margin (the set's e1RM over the same set logged as written) updates the margin's.
 * [dayBodyWeight] is the weigh-in in effect that day, asked for only by a bodyweight set with no snapshot of its own.
 */
fun StrengthState.observeSets(sets: List<SetLogged>, meta: Map<String, ExerciseMeta>, dayBodyWeight: () -> Double? = { null }): StrengthState {
    val day by lazy(dayBodyWeight)
    return sets.groupBy { it.exercise }.entries.fold(this) { st, (ex, list) ->
        val bodyweight = bodyweightFactor(ex, meta[ex]) != null
        fun done(set: SetLogged) =
            e1rm(set.load(meta, if (bodyweight) day else null) ?: 0.0, set.actualReps, rirForSet(set.rpe, set.amrap, set.actualReps < set.targetReps))
        val best = list.maxOfOrNull(::done) ?: 0.0
        val margin = list.maxOfOrNull { set ->
            val plan = effectiveLoad(ex, set.targetWeight.toDouble(), null, set.bodyweightLb ?: if (bodyweight) day else null, meta[ex]) ?: 0.0
            val written = e1rm(plan, set.targetReps, rirForSet(null, set.amrap))
            if (written > 0.0) done(set) / written else 0.0
        } ?: 0.0
        st.observeSession(ex, best).observeMargin(ex, margin)
    }
}

/**
 * A manual edit is a strong observation at its prescribed reps and RIR 2, up or down.
 * An initial weight seeds the estimate as a prior, and only raises one that already exists.
 * A bodyweight move's plan is added weight or help, not a load, so it tells the model nothing.
 */
fun StrengthState.observeProgression(e: ProgressionEvent, meta: ExerciseMeta? = null): StrengthState {
    if (bodyweightFactor(e.exercise, meta) != null) return this
    val raise = e.fromWeight?.takeIf { it > 0 }?.let { e.toWeight.toDouble() / it }
    val edited = if (e.kind == ChangeKind.MANUAL_EDIT.id && raise != null) observeMargin(e.exercise, raise, alphaUp = 0.6, alphaDown = 0.6) else this
    return (if (raise != null && raise > 1.0) edited.observeRaise(e.exercise, e.tier, raise) else edited).observeEstimate(e)
}

private fun StrengthState.observeEstimate(e: ProgressionEvent): StrengthState {
    val reps = StrengthState.parsePrescribedReps(e.toStage, e.tier)?.takeIf { it in 1..E1RM_MAX_REPS } ?: return this
    return when (e.kind) {
        ChangeKind.MANUAL_EDIT.id -> observeManualEdit(e.exercise, e.toWeight.toDouble(), reps)
        ChangeKind.INITIAL.id -> {
            val obs = e1rm(e.toWeight.toDouble(), reps, 2.0)
            val current = estimates[e.exercise]
            when {
                obs <= 0.0 -> this
                current == null -> copy(estimates = estimates + (e.exercise to obs))
                obs > current -> observeManualEdit(e.exercise, e.toWeight.toDouble(), reps)
                else -> this
            }
        }
        else -> this
    }
}

/** The model as of the log, plus the sets of the session in progress. */
fun AppState.strengthModel(): StrengthState =
    active?.let { a -> strength.observeSets(a.sets.values.map { it.event }, exerciseMeta) { dailyBodyWeight().inEffect(a.startedAt.toLocalDate()) } } ?: strength

/**
 * The weight to offer for [ex], from [StrengthState.suggestFromMargin]: null on a new log, and no more than the plan after sets done as written.
 * Null for a bodyweight move, whose plan is added weight or help rather than a load.
 */
fun AppState.strengthSuggestion(ex: Exercise, model: StrengthState = strengthModel()): Int? {
    val plan = ex.weight?.takeIf { bodyweightFactor(ex.id, exerciseMeta[ex.id]) == null } ?: return null
    return model.suggestFromMargin(ex.id, ex.tier.id, ex.scheme.reps, targetRir(ex.tier), currentWeight = plan)
}

fun AppState.shouldSuggest(ex: Exercise, suggestedWeight: Int): Boolean {
    val plan = ex.weight ?: return false
    val step = step(ex.id)
    return suggestedWeight >= plan + step
}

fun AppState.adaptSessionStartEvents(day: ProgramDay = nextDay): List<Event> {
    val model = strengthModel()
    val exercises = exercises(day)
    val events = mutableListOf<Event>()
    for (ex in exercises) {
        val suggested = strengthSuggestion(ex, model) ?: continue
        if (shouldSuggest(ex, suggested)) events.addAll(Commands.editWeight(this, ex, suggested))
    }
    return events
}
