import RepsilonProofs.Constants

namespace Repsilon

def roundHalfUp (x : ℚ) : ℤ := ⌊x + 1 / 2⌋

def round5 (x : ℚ) : ℤ := roundHalfUp (x / 5) * 5

def cappedReps (reps : ℕ) : ℕ := min reps e1rmMaxReps

def epleyExact (load : ℚ) (reps : ℕ) : ℚ :=
  if reps ≤ 1 then load else load * (1 + (cappedReps reps : ℚ) / epleyDivisor)

def epley (load : ℚ) (reps : ℕ) : ℤ :=
  if reps = 0 ∨ load ≤ 0 then 0 else roundHalfUp (epleyExact load reps)

def epleyLoad (e1rm : ℚ) (reps : ℕ) : ℚ :=
  if reps ≤ 1 then e1rm else e1rm / (1 + (cappedReps reps : ℚ) / epleyDivisor)

theorem roundHalfUp_mono {x y : ℚ} (h : x ≤ y) : roundHalfUp x ≤ roundHalfUp y :=
  Int.floor_mono (by linarith)

theorem roundHalfUp_near (x : ℚ) : |(roundHalfUp x : ℚ) - x| ≤ 1 / 2 := by
  unfold roundHalfUp
  have h1 := Int.floor_le (x + 1 / 2)
  have h2 := Int.lt_floor_add_one (x + 1 / 2)
  rw [abs_le]
  constructor <;> linarith

theorem roundHalfUp_eq {x : ℚ} {m : ℤ} (h : |x - m| < 1 / 2) : roundHalfUp x = m := by
  unfold roundHalfUp
  rw [Int.floor_eq_iff]
  rw [abs_lt] at h
  constructor <;> linarith [h.1, h.2]

theorem cappedReps_le (reps : ℕ) : (cappedReps reps : ℚ) ≤ 12 := by
  unfold cappedReps e1rmMaxReps
  exact_mod_cast min_le_right _ _

theorem epley_scale_pos (reps : ℕ) : 0 < 1 + (cappedReps reps : ℚ) / epleyDivisor := by
  unfold epleyDivisor
  positivity

theorem epley_scale_ge_one (reps : ℕ) : 1 ≤ 1 + (cappedReps reps : ℚ) / epleyDivisor := by
  unfold epleyDivisor
  have : (0 : ℚ) ≤ cappedReps reps := by positivity
  linarith [div_nonneg this (by norm_num : (0 : ℚ) ≤ 30)]

theorem epleyExact_mono_reps {load : ℚ} (h : 0 ≤ load) {a b : ℕ} (hab : a ≤ b) :
    epleyExact load a ≤ epleyExact load b := by
  unfold epleyExact
  split_ifs with h1 h2 h2
  · exact le_refl _
  · nlinarith [epley_scale_ge_one b]
  · omega
  · apply mul_le_mul_of_nonneg_left _ h
    have hc : (cappedReps a : ℚ) ≤ cappedReps b := by
      unfold cappedReps
      exact_mod_cast min_le_min_right _ hab
    unfold epleyDivisor
    linarith [div_le_div_of_nonneg_right hc (by norm_num : (0 : ℚ) ≤ 30)]

theorem epley_mono_reps {load : ℚ} {a b : ℕ} (ha : 1 ≤ a) (hab : a ≤ b) :
    epley load a ≤ epley load b := by
  unfold epley
  by_cases hl : load ≤ 0
  · simp [hl]
  · have ha0 : a ≠ 0 := by omega
    have hb0 : b ≠ 0 := by omega
    simp only [ha0, hb0, hl, or_self, ite_false]
    exact roundHalfUp_mono (epleyExact_mono_reps (by linarith [not_le.mp hl]) hab)

theorem epleyExact_capped (load : ℚ) {reps : ℕ} (h : e1rmMaxReps ≤ reps) :
    epleyExact load reps = epleyExact load e1rmMaxReps := by
  unfold epleyExact cappedReps
  unfold e1rmMaxReps at *
  have : ¬ reps ≤ 1 := by omega
  simp [this, Nat.min_eq_right h]

theorem epleyLoad_epleyExact (load : ℚ) (reps : ℕ) :
    epleyLoad (epleyExact load reps) reps = load := by
  unfold epleyLoad epleyExact
  split_ifs
  · rfl
  · exact mul_div_cancel_right₀ load (epley_scale_pos reps).ne'

theorem epleyLoad_rounded_near (load : ℚ) (reps : ℕ) :
    |epleyLoad (roundHalfUp (epleyExact load reps)) reps - load| ≤ 1 / 2 := by
  have hn := roundHalfUp_near (epleyExact load reps)
  have hk := epley_scale_pos reps
  have hk1 := epley_scale_ge_one reps
  unfold epleyLoad
  unfold epleyExact at hn ⊢
  split_ifs with h
  · simpa [h] using hn
  · simp only [h, ite_false] at hn
    set k := 1 + (cappedReps reps : ℚ) / epleyDivisor
    set r : ℚ := (roundHalfUp (load * k) : ℚ)
    have : r / k - load = (r - load * k) / k := by field_simp
    rw [this, abs_div, abs_of_pos hk, div_le_iff₀ hk]
    nlinarith

theorem starting_weight_gives_back_plates (m : ℤ) (reps : ℕ) :
    round5 (epleyLoad (roundHalfUp (epleyExact (5 * m) reps)) reps) = 5 * m := by
  unfold round5
  have h := epleyLoad_rounded_near (5 * m) reps
  set y := epleyLoad (roundHalfUp (epleyExact (5 * m) reps)) reps
  have : roundHalfUp (y / 5) = m := by
    apply roundHalfUp_eq
    rw [abs_le] at h
    rw [abs_lt]
    constructor <;> linarith
  rw [this]
  ring

theorem epley_reps_at_percent_90 : epleyDivisor * (1 / (9 / 10) - 1) = 10 / 3 := by
  norm_num [epleyDivisor]

theorem epley_reps_at_percent_80 : epleyDivisor * (1 / (8 / 10) - 1) = 15 / 2 := by
  norm_num [epleyDivisor]

theorem epley_reps_at_percent_70 : epleyDivisor * (1 / (7 / 10) - 1) = 90 / 7 := by
  norm_num [epleyDivisor]

theorem epley_over_nuzzo_5_at_90 : epleyExact (9 / 10) 5 = 1.05 := by
  norm_num [epleyExact, cappedReps, e1rmMaxReps, epleyDivisor]

theorem epley_over_nuzzo_9_at_80 : epleyExact (8 / 10) 9 = 1.04 := by
  norm_num [epleyExact, cappedReps, e1rmMaxReps, epleyDivisor]

theorem epley_over_nuzzo_4_at_90 : epleyExact (9 / 10) 4 = 1.02 := by
  norm_num [epleyExact, cappedReps, e1rmMaxReps, epleyDivisor]

end Repsilon
