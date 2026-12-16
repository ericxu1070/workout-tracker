import RepsilonProofs.Constants

namespace Repsilon

open Real

noncomputable def recovered (fatigue : ℝ) : ℝ := 1 - min (max fatigue 0 / (fullFatigue : ℝ)) 1

noncomputable def fatigueAt (load tau hours : ℝ) : ℝ := load * exp (-hours / tau)

noncomputable def hoursUntilBack (fatigue tau : ℝ) : ℝ :=
  tau * log (fatigue / ((1 - (recoveredAt : ℝ)) * (fullFatigue : ℝ)))

def setsWeighed (sets : ℕ) (toFailure : Bool) : ℚ :=
  ((sets : ℚ) - 1) + if toFailure then failureFactor else 1

theorem recovered_bounds (f : ℝ) : 0 ≤ recovered f ∧ recovered f ≤ 1 := by
  unfold recovered
  have h8 : ((fullFatigue : ℚ) : ℝ) = 8 := by norm_num [fullFatigue]
  rw [h8]
  have h0 : 0 ≤ min (max f 0 / 8) 1 := le_min (div_nonneg (le_max_right _ _) (by norm_num)) zero_le_one
  constructor
  · linarith [min_le_right (max f 0 / 8) 1]
  · linarith

theorem recovered_antitone {a b : ℝ} (h : a ≤ b) : recovered b ≤ recovered a := by
  unfold recovered
  have : min (max a 0 / (fullFatigue : ℝ)) 1 ≤ min (max b 0 / (fullFatigue : ℝ)) 1 := by
    apply min_le_min_right
    apply div_le_div_of_nonneg_right (max_le_max h le_rfl)
    norm_num [fullFatigue]
  linarith

theorem fatigue_nonneg {load tau hours : ℝ} (h : 0 ≤ load) : 0 ≤ fatigueAt load tau hours :=
  mul_nonneg h (exp_pos _).le

theorem fatigue_fades {load tau a b : ℝ} (hl : 0 ≤ load) (ht : 0 < tau) (hab : a ≤ b) :
    fatigueAt load tau b ≤ fatigueAt load tau a := by
  unfold fatigueAt
  apply mul_le_mul_of_nonneg_left _ hl
  apply exp_le_exp.mpr
  exact div_le_div_of_nonneg_right (by linarith) ht.le

theorem back_in_reaches_the_line {f tau : ℝ} (hf : 0 < f) (ht : 0 < tau) :
    fatigueAt f tau (hoursUntilBack f tau) = (1 - (recoveredAt : ℝ)) * fullFatigue := by
  unfold fatigueAt hoursUntilBack
  have hc : (0 : ℝ) < (1 - (recoveredAt : ℝ)) * (fullFatigue : ℝ) := by
    norm_num [recoveredAt, fullFatigue]
  have hx : 0 < f / ((1 - (recoveredAt : ℝ)) * fullFatigue) := div_pos hf hc
  rw [show -(tau * log (f / ((1 - (recoveredAt : ℝ)) * fullFatigue))) / tau =
      -log (f / ((1 - (recoveredAt : ℝ)) * fullFatigue)) by field_simp]
  rw [exp_neg, exp_log hx]
  field_simp

theorem the_line_is_ninety_percent :
    recovered ((1 - (recoveredAt : ℝ)) * fullFatigue) = recoveredAt := by
  unfold recovered
  norm_num [recoveredAt, fullFatigue]

theorem back_in_grows_with_fatigue {a b tau : ℝ} (ha : 0 < a) (hab : a ≤ b) (ht : 0 < tau) :
    hoursUntilBack a tau ≤ hoursUntilBack b tau := by
  unfold hoursUntilBack
  have hc : (0 : ℝ) < (1 - (recoveredAt : ℝ)) * (fullFatigue : ℝ) := by
    norm_num [recoveredAt, fullFatigue]
  apply mul_le_mul_of_nonneg_left _ ht.le
  apply log_le_log (div_pos ha hc)
  exact div_le_div_of_nonneg_right hab hc.le

theorem back_in_positive_until_back {f tau : ℝ} (ht : 0 < tau) (h : recovered f < recoveredAt) :
    0 < hoursUntilBack f tau := by
  unfold recovered at h
  unfold hoursUntilBack
  have hf : (1 - (recoveredAt : ℝ)) * fullFatigue < f := by
    by_contra hc
    push Not at hc
    have : max f 0 / (fullFatigue : ℝ) ≤ 1 - (recoveredAt : ℝ) := by
      rw [div_le_iff₀ (by norm_num [fullFatigue])]
      exact max_le hc (by norm_num [recoveredAt, fullFatigue])
    have := min_le_left (max f 0 / (fullFatigue : ℝ)) 1
    linarith
  have hc : (0 : ℝ) < (1 - (recoveredAt : ℝ)) * (fullFatigue : ℝ) := by
    norm_num [recoveredAt, fullFatigue]
  apply mul_pos ht
  apply log_pos
  rw [one_lt_div hc]
  exact hf

theorem big_muscles_fade_slower : smallHours < bigHours := by norm_num [smallHours, bigHours]

theorem failure_set_weighs_factor : setsWeighed 1 true = failureFactor ∧ setsWeighed 1 false = 1 := by
  norm_num [setsWeighed]

theorem three_failure_sets_outweigh_six :
    6 * setsWeighed 1 false < 3 * setsWeighed 1 true := by
  norm_num [setsWeighed, failureFactor]

theorem failure_order_needs_factor_above_two (k : ℚ) : 6 * 1 < 3 * k ↔ 2 < k := by
  constructor <;> intro h <;> linarith

theorem line_of_sets_counts_one_failure (n : ℕ) :
    setsWeighed n true = n + (failureFactor - 1) := by
  unfold setsWeighed
  simp
  ring

noncomputable def untrainedShade (days : ℕ) : ℝ := max 0 (min ((days : ℝ) / untrainedFull) 1)

theorem untrained_bounds (d : ℕ) : 0 ≤ untrainedShade d ∧ untrainedShade d ≤ 1 := by
  unfold untrainedShade
  exact ⟨le_max_left _ _, max_le zero_le_one (min_le_right _ _)⟩

theorem untrained_full_at_14 {d : ℕ} (h : untrainedFull ≤ d) : untrainedShade d = 1 := by
  unfold untrainedShade
  have : (1 : ℝ) ≤ (d : ℝ) / (untrainedFull : ℝ) := by
    rw [le_div_iff₀ (by norm_num [untrainedFull])]
    simpa using (Nat.cast_le.mpr h : ((untrainedFull : ℕ) : ℝ) ≤ d)
  rw [min_eq_right this, max_eq_right zero_le_one]

theorem untrained_mono {a b : ℕ} (h : a ≤ b) : untrainedShade a ≤ untrainedShade b := by
  unfold untrainedShade
  apply max_le_max le_rfl
  apply min_le_min_right
  apply div_le_div_of_nonneg_right (by exact_mod_cast h)
  norm_num [untrainedFull]

theorem untrained_level_needs_the_map_clamp : (28 : ℝ) / untrainedFull = 2 := by
  norm_num [untrainedFull]

theorem untrained_after_inside_twice_a_week : (untrainedAfter : ℚ) ≤ 7 / 2 := by
  norm_num [untrainedAfter]

theorem untrained_full_is_four_gaps : (untrainedFull : ℚ) = 4 * (7 / 2) := by
  norm_num [untrainedFull]

end Repsilon
