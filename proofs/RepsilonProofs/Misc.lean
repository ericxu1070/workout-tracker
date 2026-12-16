import RepsilonProofs.Epley

namespace Repsilon

def kcalOfKj (kj : ℚ) : ℚ := kj / kjPerKcal

theorem kj_per_kcal_from_the_calorie : (4.184 : ℚ) * 1000 / 1000 = kjPerKcal := by
  norm_num [kjPerKcal]

theorem kcal_round_trip (kcal : ℚ) : kcalOfKj (kcal * kjPerKcal) = kcal := by
  unfold kcalOfKj kjPerKcal
  field_simp

def cardioKcal (met kg hours : ℚ) : ℚ := met * kg * hours

theorem cardio_kcal_mono {m m' kg kg' h h' : ℚ} (hm : 0 ≤ m) (hk : 0 ≤ kg) (hh : 0 ≤ h)
    (h1 : m ≤ m') (h2 : kg ≤ kg') (h3 : h ≤ h') : cardioKcal m kg h ≤ cardioKcal m' kg' h' := by
  unfold cardioKcal
  have : 0 ≤ m' := le_trans hm h1
  have : 0 ≤ kg' := le_trans hk h2
  have : m * kg ≤ m' * kg' := mul_le_mul h1 h2 hk (le_trans hm h1)
  exact mul_le_mul this h3 hh (by positivity)

def average {ι : Type} (s : Finset ι) (f : ι → ℚ) : ℚ := (∑ i ∈ s, f i) / s.card

theorem average_between {ι : Type} {s : Finset ι} (hs : s.Nonempty) {f : ι → ℚ} {lo hi : ℚ}
    (hlo : ∀ i ∈ s, lo ≤ f i) (hhi : ∀ i ∈ s, f i ≤ hi) :
    lo ≤ average s f ∧ average s f ≤ hi := by
  unfold average
  have hc : (0 : ℚ) < s.card := by exact_mod_cast hs.card_pos
  constructor
  · rw [le_div_iff₀ hc]
    have := Finset.sum_le_sum hlo
    simpa [mul_comm] using this
  · rw [div_le_iff₀ hc]
    have := Finset.sum_le_sum hhi
    simpa [mul_comm] using this

theorem average_of_constant {ι : Type} {s : Finset ι} (hs : s.Nonempty) (c : ℚ) :
    average s (fun _ => c) = c := by
  unfold average
  have hc : (s.card : ℚ) ≠ 0 := by exact_mod_cast hs.card_pos.ne'
  simp
  field_simp

theorem weekly_swing_cancels (f : ℕ → ℚ) (hf : ∀ n, f (n + averageDays) = f n) (a : ℕ) :
    ∑ i ∈ Finset.range averageDays, f (a + i) = ∑ i ∈ Finset.range averageDays, f i := by
  induction a with
  | zero => simp
  | succ a ih =>
    rw [← ih]
    have h1 := Finset.sum_range_succ (fun i => f (a + i)) averageDays
    have h2 := Finset.sum_range_succ' (fun i => f (a + i)) averageDays
    have h3 : f (a + averageDays) = f (a + 0) := by simpa using hf a
    have e : ∀ i, f (a + (i + 1)) = f (a + 1 + i) := fun i => by congr 1; ring
    simp only [e] at h2
    linarith

def clamp01 (x : ℚ) : ℚ := max 0 (min x 1)

def dayShade (load full : ℚ) : ℚ := clamp01 (load / full)

theorem day_shade_bounds (load full : ℚ) : 0 ≤ dayShade load full ∧ dayShade load full ≤ 1 :=
  ⟨le_max_left _ _, max_le zero_le_one (min_le_right _ _)⟩

theorem cardio_full_is_an_hour_at_rpe_7 : cardioFullMin * 60 * cardioFullRpe = 25200 := by
  norm_num [cardioFullMin, cardioFullRpe]

theorem default_rpe_between_hard_and_very_hard : 5 < defaultCardioRpe ∧ defaultCardioRpe < 7 := by
  norm_num [defaultCardioRpe]

theorem warmup_steps_rise_below_work :
    warmupScheme.map Prod.fst = [0.4, 0.6, 0.8] ∧ (0.4 : ℚ) < 0.6 ∧ (0.6 : ℚ) < 0.8 ∧ (0.8 : ℚ) < 1 := by
  norm_num [warmupScheme]

theorem warmup_inside_the_test_protocol :
    ∀ p ∈ warmupScheme, (0.4 ≤ p.1 ∧ p.1 ≤ 0.6 ∧ 5 ≤ p.2 ∧ p.2 ≤ 10) ∨
      (0.6 ≤ p.1 ∧ p.1 ≤ 0.8 ∧ 3 ≤ p.2 ∧ p.2 ≤ 5) := by
  intro p hp
  simp only [warmupScheme, List.mem_cons, List.not_mem_nil, or_false] at hp
  rcases hp with rfl | rfl | rfl <;> norm_num

theorem cycle_wave_inside_hypertrophy_zone :
    ∀ p ∈ cycleWave, p.1 = 3 ∧ 6 ≤ p.2 ∧ p.2 ≤ 12 := by
  intro p hp
  simp only [cycleWave, List.mem_cons, List.not_mem_nil, or_false] at hp
  rcases hp with rfl | rfl | rfl <;> norm_num

theorem cycle_wave_reps_fall : (cycleWave.map Prod.snd) = [12, 10, 8] := rfl

theorem hold_wave_rises : holdWave = [30, 40, 50] ∧ 30 < 40 ∧ 40 < 50 := by
  norm_num [holdWave]

theorem minutes_per_set_rounds_set_and_rest : roundHalfUp ((40 + restCustom) / 60) = minutesPerSet := by
  rw [roundHalfUp_eq]
  norm_num [restCustom, minutesPerSet, abs_lt]

theorem minutes_per_set_overstates_by_20s : (minutesPerSet * 60 : ℕ) - (40 + restCustom) = 20 := by
  norm_num [minutesPerSet, restCustom]

theorem cardio_goal_is_who_floor : cardioGoalMin = 150 ∧ 150 ≤ cardioGoalMin ∧ cardioGoalMin ≤ 300 := by
  norm_num [cardioGoalMin]

theorem one_sided_hold_splits : oneSidedHoldSec / 2 = 30 ∧ 10 ≤ 30 ∧ 30 ≤ 30 ∧ 2 * 30 = 60 := by
  norm_num [oneSidedHoldSec]

def dayCounts (meal water weighIn : Bool) : Bool := meal && water && weighIn

theorem streak_needs_all_three (m w b : Bool) : dayCounts m w b = true ↔ m ∧ w ∧ b := by
  simp [dayCounts, and_assoc]

theorem gzclp_starts_and_steps :
    t1FromFiveRm = 0.85 ∧ t2FromFiveRm = 0.65 ∧ upperT2ResetBump ≤ 20 ∧ lowerT2ResetBump ≤ 20 ∧
      5 ≤ upperIncrement ∧ lowerIncrement ≤ 10 := by
  norm_num [t1FromFiveRm, t2FromFiveRm, upperT2ResetBump, lowerT2ResetBump, upperIncrement,
    lowerIncrement]

theorem gzclp_base_volumes :
    t1Stages.map (fun p => p.1 * p.2) = [15, 12, 10] ∧
      t2Stages.map (fun p => p.1 * p.2) = [30, 24, 18] ∧ t3Stages.map (fun p => p.1 * p.2) = [45] := by
  decide

theorem gzclp_steps_against_acsm :
    (0.02 : ℚ) ≤ (upperIncrement : ℚ) / 135 ∧ (upperIncrement : ℚ) / 135 ≤ 0.1 ∧
      (0.02 : ℚ) ≤ (lowerIncrement : ℚ) / 225 ∧ (lowerIncrement : ℚ) / 225 ≤ 0.1 ∧
      0.1 < (upperIncrement : ℚ) / 45 ∧ (upperIncrement : ℚ) / 260 < 0.02 := by
  norm_num [upperIncrement, lowerIncrement]

theorem t3_bump_above_target : t3Stages = [(3, 15)] ∧ 15 < t3BumpReps := by
  norm_num [t3Stages, t3BumpReps]

theorem kcal_default_is_a_range : kcalDefault.1 ≤ kcalDefault.2 := by norm_num [kcalDefault]

def weeklyVolume (weight reps sets : ℚ) : ℚ := weight * reps * sets

theorem volume_nonneg {w r s : ℚ} (hw : 0 ≤ w) (hr : 0 ≤ r) (hs : 0 ≤ s) :
    0 ≤ weeklyVolume w r s := by
  unfold weeklyVolume
  positivity

def paceMinPerMile (mph : ℚ) : ℚ := 60 / mph

theorem pace_inverts_speed {mph : ℚ} (h : mph ≠ 0) : paceMinPerMile mph * mph = 60 := by
  unfold paceMinPerMile
  field_simp

def kcalPerServing (per100g grams : ℚ) : ℚ := per100g * grams / 100

theorem serving_of_100g (k : ℚ) : kcalPerServing k 100 = k := by
  unfold kcalPerServing
  ring

theorem standing_window_is_about_three_months : standingDays = 90 ∧ 12 * 7 ≤ standingDays := by
  norm_num [standingDays]

theorem home_suggestion_shape : homeSets = 3 ∧ homeHoldSec = 30 := by
  norm_num [homeSets, homeHoldSec]

end Repsilon
