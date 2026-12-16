import '../engine/program.dart';
import '../engine/strength.dart';
import 'app_state.dart';
import 'builtins.dart';
import 'body_weight.dart';
import 'events.dart';
import 'exact.dart';
import 'kotlin.dart';
import 'load.dart';

final class StrengthState {
  const StrengthState({this.estimates = const {}, this.margins = const {}});

  final Map<String, double> estimates;
  final Map<String, Map<String, double>> margins;

  static const anyTier = '*';
  static final _stageReps = RegExp(r'\d+x(\d+)');

  double? estimate(String exercise) => estimates[exercise];

  int? suggest(String exercise, int reps, double targetRir) {
    final e = estimate(exercise);
    return e == null ? null : suggestLoad(e, reps, targetRir);
  }

  int? suggestFromMargin(
    String exercise,
    String tier,
    int reps,
    double targetRir,
    int currentWeight,
  ) {
    final m = margin(exercise, tier);
    if (m == null) return null;
    final supported = m.isFinite
        ? round5Of(Exact.int(currentWeight) * Exact.of(m))
        : round5(currentWeight * m);
    final s = suggest(exercise, reps, targetRir);
    return s == null ? null : (s < supported ? s : supported);
  }

  double? margin(String exercise, String tier) {
    final m = margins[exercise];
    return m == null ? null : m[tier] ?? m[anyTier];
  }

  StrengthState observeMargin(
    String exercise,
    double factor, [
    double alphaUp = 0.4,
    double alphaDown = 0.15,
  ]) {
    if (factor <= 0.0) return this;
    final m = margins[exercise] ?? const {};
    return StrengthState(
      estimates: estimates,
      margins: {
        ...margins,
        exercise: {
          for (final k in {...m.keys, anyTier})
            k: updateEma(m[k], factor, alphaUp, alphaDown),
        },
      },
    );
  }

  StrengthState observeRaise(String exercise, String tier, double raise) {
    final m = margin(exercise, tier);
    if (m == null) return this;
    return StrengthState(
      estimates: estimates,
      margins: {
        ...margins,
        exercise: {...margins[exercise]!, tier: m / raise},
      },
    );
  }

  StrengthState observeSession(String exercise, double bestE1rm) {
    if (bestE1rm <= 0.0) return this;
    return _withEstimate(exercise, updateEma(estimates[exercise], bestE1rm));
  }

  StrengthState observeManualEdit(String exercise, double loadLb, int reps) {
    if (reps > e1rmMaxReps || reps <= 0 || loadLb <= 0.0) return this;
    final obs = e1rm(loadLb, reps, 2.0);
    if (obs <= 0.0) return this;
    return _withEstimate(
      exercise,
      updateEma(estimates[exercise], obs, manualAlpha, manualAlpha),
    );
  }

  StrengthState _withEstimate(String exercise, double value) => StrengthState(
    estimates: {...estimates, exercise: value},
    margins: margins,
  );

  static int? parsePrescribedReps(String stage, [String? tier]) {
    final m = _stageReps.firstMatch(stage);
    final reps = m == null ? null : toIntOrNull(m[1]!);
    if (reps != null) return reps;
    final t = tier == null ? null : Tier.of(tier);
    if (t == null) return null;
    final schemes = Schemes.of(t);
    return schemes.isEmpty ? null : schemes.first.reps;
  }

  StrengthState observeSets(
    List<SetLogged> sets,
    Builtins builtins,
    Map<String, ExerciseMeta> meta, [
    double? Function()? dayBodyWeight,
  ]) {
    var computed = false;
    double? cached;
    double? day() {
      if (!computed) {
        cached = dayBodyWeight?.call();
        computed = true;
      }
      return cached;
    }

    final groups = <String, List<SetLogged>>{};
    for (final s in sets) {
      (groups[s.exercise] ??= []).add(s);
    }
    var st = this;
    for (final MapEntry(key: ex, value: list) in groups.entries) {
      final bodyweight = builtins.factor(ex, meta[ex]) != null;
      double done(SetLogged set) => e1rm(
        foldLoad(
              builtins,
              ex,
              set.weight.toDouble(),
              set.addedLb,
              set.bodyweightLb ?? (bodyweight ? day() : null),
              meta[ex],
            ) ??
            0.0,
        set.actualReps,
        rirForSet(set.rpe, set.amrap, set.actualReps < set.targetReps),
      );
      final best = maxOfDoubleOrNull(list.map(done)) ?? 0.0;
      final margin =
          maxOfDoubleOrNull(
            list.map((set) {
              final plan =
                  foldLoad(
                    builtins,
                    ex,
                    set.targetWeight.toDouble(),
                    null,
                    set.bodyweightLb ?? (bodyweight ? day() : null),
                    meta[ex],
                  ) ??
                  0.0;
              final written = e1rm(
                plan,
                set.targetReps,
                rirForSet(null, set.amrap),
              );
              return written > 0.0 ? done(set) / written : 0.0;
            }),
          ) ??
          0.0;
      st = st.observeSession(ex, best).observeMargin(ex, margin);
    }
    return st;
  }

  StrengthState observeProgression(
    ProgressionEvent e,
    Builtins builtins, [
    ExerciseMeta? meta,
  ]) {
    if (builtins.factor(e.exercise, meta) != null ||
        builtins.hold(e.exercise)) {
      return this;
    }
    final from = e.fromWeight;
    final raise = from != null && from > 0
        ? e.toWeight.toDouble() / from
        : null;
    final edited = e.kindId == ChangeKind.manualEdit.id && raise != null
        ? observeMargin(e.exercise, raise, manualAlpha, manualAlpha)
        : this;
    return (raise != null && raise > 1.0
            ? edited.observeRaise(e.exercise, e.tier, raise)
            : edited)
        ._observeEstimate(e);
  }

  StrengthState _observeEstimate(ProgressionEvent e) {
    final reps = parsePrescribedReps(e.toStage, e.tier);
    if (reps == null || reps < 1 || reps > e1rmMaxReps) return this;
    if (e.kindId == ChangeKind.manualEdit.id) {
      return observeManualEdit(e.exercise, e.toWeight.toDouble(), reps);
    }
    if (e.kindId == ChangeKind.initial.id) {
      final obs = e1rm(e.toWeight.toDouble(), reps, 2.0);
      final current = estimates[e.exercise];
      if (obs <= 0.0) return this;
      if (current == null) return _withEstimate(e.exercise, obs);
      if (obs > current) {
        return observeManualEdit(e.exercise, e.toWeight.toDouble(), reps);
      }
    }
    return this;
  }
}

extension StrengthModel on AppState {
  StrengthState strengthModel() {
    final a = active;
    if (a == null) return strength;
    return strength.observeSets(
      [for (final l in a.sets.values) l.event],
      builtins,
      exerciseMeta,
      () => dailyBodyWeight().inEffect(a.startedAt.toLocalDate()),
    );
  }

  int? strengthSuggestion(Exercise ex, [StrengthState? model]) {
    final plan = ex.weight;
    if (plan == null || builtins.factor(ex.id, exerciseMeta[ex.id]) != null) {
      return null;
    }
    return (model ?? strengthModel()).suggestFromMargin(
      ex.id,
      ex.tier.id,
      ex.scheme.reps,
      targetRir(ex.tier),
      plan,
    );
  }

  bool shouldSuggest(Exercise ex, int suggestedWeight) {
    final plan = ex.weight;
    if (plan == null) return false;
    return suggestedWeight >= i32(plan + step(ex.id));
  }
}
