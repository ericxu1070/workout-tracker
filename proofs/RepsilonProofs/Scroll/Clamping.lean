import Mathlib.Analysis.SpecialFunctions.Pow.Real
import Mathlib.Analysis.SpecialFunctions.Log.Basic

namespace Repsilon.Scroll

open Real

/-- `ClampingScrollSimulation._kDecelerationRate`. -/
noncomputable def decel : ℝ := log 0.78 / log 0.9

/-- The share of its run a fling has used at `t`, clamped as `ClampingScrollSimulation` clamps it. -/
noncomputable def flingShare (dur t : ℝ) : ℝ := max 0 (min 1 (t / dur))

/-- `ClampingScrollSimulation.x`: a fling from `p` that travels `dist` over `dur`. -/
noncomputable def flingX (p dist dur t : ℝ) : ℝ := p + dist * (1 - (1 - flingShare dur t) ^ decel)

/-- `ClampingScrollSimulation.dx`. -/
noncomputable def flingDx (v dur t : ℝ) : ℝ := v * (1 - flingShare dur t) ^ (decel - 1)

theorem decel_is_past_one : 1 < decel := by
  unfold decel
  have h9 : log 0.9 < 0 := log_neg (by norm_num) (by norm_num)
  rw [one_lt_div_of_neg h9]
  exact log_lt_log (by norm_num) (by norm_num)

theorem a_fling_share_stays_in_the_unit_interval (dur t : ℝ) :
    0 ≤ flingShare dur t ∧ flingShare dur t ≤ 1 :=
  ⟨le_max_left _ _, max_le zero_le_one (min_le_left _ _)⟩

theorem a_fling_share_never_falls (dur : ℝ) (hd : 0 < dur) : Monotone (flingShare dur) := fun _ _ hab =>
  max_le_max le_rfl (min_le_min le_rfl (div_le_div_of_nonneg_right hab hd.le))

theorem a_fling_stays_between_its_start_and_its_end (p dist dur t : ℝ) (hd : 0 ≤ dist) :
    p ≤ flingX p dist dur t ∧ flingX p dist dur t ≤ p + dist := by
  obtain ⟨h0, h1⟩ := a_fling_share_stays_in_the_unit_interval dur t
  have b0 : 0 ≤ (1 - flingShare dur t) ^ decel := rpow_nonneg (by linarith) _
  have b1 : (1 - flingShare dur t) ^ decel ≤ 1 :=
    rpow_le_one (by linarith) (by linarith) (by linarith [decel_is_past_one])
  unfold flingX
  constructor <;> nlinarith

theorem a_fling_never_turns_back (p dist dur : ℝ) (hd : 0 ≤ dist) (hdur : 0 < dur) :
    Monotone (flingX p dist dur) := fun a b hab => by
  have s := a_fling_share_never_falls dur hdur hab
  obtain ⟨_, ha1⟩ := a_fling_share_stays_in_the_unit_interval dur a
  obtain ⟨hb0, _⟩ := a_fling_share_stays_in_the_unit_interval dur b
  have : (1 - flingShare dur b) ^ decel ≤ (1 - flingShare dur a) ^ decel :=
    rpow_le_rpow (by linarith) (by linarith) (by linarith [decel_is_past_one])
  unfold flingX
  nlinarith

theorem a_fling_slows_down (v dur : ℝ) (hdur : 0 < dur) (a b : ℝ) (hab : a ≤ b) :
    |flingDx v dur b| ≤ |flingDx v dur a| := by
  have s := a_fling_share_never_falls dur hdur hab
  obtain ⟨_, ha1⟩ := a_fling_share_stays_in_the_unit_interval dur a
  obtain ⟨hb0, hb1⟩ := a_fling_share_stays_in_the_unit_interval dur b
  have : (1 - flingShare dur b) ^ (decel - 1) ≤ (1 - flingShare dur a) ^ (decel - 1) :=
    rpow_le_rpow (by linarith) (by linarith) (by linarith [decel_is_past_one])
  unfold flingDx
  rw [abs_mul, abs_mul, abs_of_nonneg (rpow_nonneg (by linarith) _),
    abs_of_nonneg (rpow_nonneg (by linarith) _)]
  exact mul_le_mul_of_nonneg_left this (abs_nonneg _)

theorem a_fling_ends_where_it_said (p dist dur t : ℝ) (hdur : 0 < dur) (ht : dur ≤ t) :
    flingX p dist dur t = p + dist ∧ flingDx dist dur t = 0 := by
  have : flingShare dur t = 1 := by
    unfold flingShare
    rw [min_eq_left ((one_le_div hdur).2 ht), max_eq_right zero_le_one]
  unfold flingX flingDx
  rw [this, sub_self, zero_rpow (by linarith [decel_is_past_one]),
    zero_rpow (by linarith [decel_is_past_one])]
  simp

/-- `ScrollPosition` clamps what the fling asks for to the scroll range. -/
theorem a_clamped_position_stays_in_range (x maxE : ℝ) (h : 0 ≤ maxE) :
    0 ≤ max 0 (min maxE x) ∧ max 0 (min maxE x) ≤ maxE :=
  ⟨le_max_left _ _, max_le h (min_le_left _ _)⟩

end Repsilon.Scroll
