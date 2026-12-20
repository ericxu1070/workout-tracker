import RepsilonProofs.Float.Binary64

namespace Repsilon.Float

theorem roundEven_int (n : ℤ) : roundEven n = n := by
  unfold roundEven; simp

theorem flp_of_int_mul (p : ℕ) (hp : 1 ≤ p) (n t : ℤ) (hn : |n| ≤ 2 ^ p) :
    flp p ((n : ℚ) * 2 ^ t) = n * 2 ^ t := by
  unfold flp
  split_ifs with h0
  · exact h0.symm
  have hn0 : n ≠ 0 := by rintro rfl; simp at h0
  have hy : 0 < |(n : ℚ) * 2 ^ t| := abs_pos.2 h0
  set L := Int.log 2 |(n : ℚ) * 2 ^ t|
  have habs : |(n : ℚ) * 2 ^ t| = |(n : ℚ)| * 2 ^ t := by
    rw [abs_mul, abs_of_pos (zpow_pos (by norm_num : (0 : ℚ) < 2) _)]
  have hle : |(n : ℚ) * 2 ^ t| ≤ (2 : ℚ) ^ ((p : ℤ) + t) := by
    rw [habs, zpow_add₀ (by norm_num), zpow_natCast]
    gcongr
    exact_mod_cast hn
  have hL : L ≤ p + t := by
    have := Int.log_mono_right (b := 2) hy hle
    rwa [show ((2 : ℚ) ^ ((p : ℤ) + t)) = ((2 : ℕ) : ℚ) ^ ((p : ℤ) + t) by norm_num,
      Int.log_zpow (by norm_num)] at this
  rcases lt_or_eq_of_le hL with hlt | heq
  · have hq : ((n : ℚ) * 2 ^ t) / 2 ^ (L - (p - 1 : ℤ)) = ((n * 2 ^ (t - (L - (p - 1))).toNat : ℤ) : ℚ) := by
      push_cast
      rw [mul_div_assoc, ← zpow_sub₀ (by norm_num)]
      congr 1
      rw [← zpow_natCast, Int.toNat_of_nonneg (by omega)]
    rw [hq, roundEven_int]
    push_cast
    rw [mul_assoc, ← zpow_natCast, Int.toNat_of_nonneg (by omega), ← zpow_add₀ (by norm_num)]
    congr 2; ring
  · have habs' : |(n : ℚ)| * 2 ^ t = 2 ^ ((p : ℤ) + t) := by
      have h1 : ((2 : ℕ) : ℚ) ^ L ≤ |(n : ℚ) * 2 ^ t| := Int.zpow_log_le_self (by norm_num) hy
      rw [heq] at h1
      push_cast at h1
      rw [← habs]; exact le_antisymm hle h1
    have hnp : |(n : ℚ)| = 2 ^ p := by
      rw [zpow_add₀ (by norm_num), zpow_natCast] at habs'
      exact mul_right_cancel₀ (zpow_pos (by norm_num : (0 : ℚ) < 2) t).ne' habs'
    have hq : ((n : ℚ) * 2 ^ t) / 2 ^ (L - (p - 1 : ℤ)) = ((n / 2 : ℤ) : ℚ) := by
      rw [heq]
      have h2 : (2 : ℤ) ∣ n := by
        have : |n| = 2 ^ p := by exact_mod_cast hnp
        have hd : (2 : ℤ) ∣ |n| := by
          rw [this]; exact dvd_pow_self 2 (by omega)
        exact (dvd_abs _ _).1 hd
      rw [Int.cast_div h2 (by norm_num)]
      rw [mul_div_assoc, ← zpow_sub₀ (by norm_num)]
      rw [show t - ((p : ℤ) + t - (p - 1)) = -1 by ring, zpow_neg_one]
      push_cast; ring
    rw [hq, roundEven_int, heq]
    have h2 : (2 : ℤ) ∣ n := by
      have : |n| = 2 ^ p := by exact_mod_cast hnp
      have hd : (2 : ℤ) ∣ |n| := by rw [this]; exact dvd_pow_self 2 (by omega)
      exact (dvd_abs _ _).1 hd
    rw [Int.cast_div h2 (by norm_num)]
    rw [show (p : ℤ) + t - (p - 1) = t + 1 by ring, zpow_add_one₀ (by norm_num)]
    push_cast; ring

theorem flp_repr (p : ℕ) (x : ℚ) : ∃ n t : ℤ, flp p x = n * 2 ^ t ∧ |n| ≤ 2 ^ p := by
  unfold flp
  split_ifs with hx
  · exact ⟨0, 0, by simp, by simp⟩
  set L := Int.log 2 |x|
  set q : ℚ := 2 ^ (L - (p - 1 : ℤ))
  refine ⟨roundEven (x / q), L - (p - 1 : ℤ), rfl, ?_⟩
  have hq : 0 < q := zpow_pos (by norm_num) _
  have hlt : |x| < (2 : ℚ) ^ (L + 1) := by
    have := Int.lt_zpow_succ_log_self (R := ℚ) (b := 2) (by norm_num) |x|
    exact_mod_cast this
  have hxq : |x / q| < 2 ^ p := by
    rw [abs_div, abs_of_pos hq, div_lt_iff₀ hq]
    calc |x| < (2 : ℚ) ^ (L + 1) := hlt
      _ = 2 ^ p * q := by
        simp only [q]; rw [← zpow_natCast, ← zpow_add₀ (by norm_num)]; congr 1; ring
  have hr := roundEven_near (x / q)
  have : |(roundEven (x / q) : ℚ)| < 2 ^ p + 1 := by
    calc |(roundEven (x / q) : ℚ)| ≤ |(roundEven (x / q) : ℚ) - x / q| + |x / q| := by
          have := abs_sub_abs_le_abs_sub (roundEven (x / q) : ℚ) (x / q); linarith
      _ < 2 ^ p + 1 := by linarith
  have h2 : |roundEven (x / q)| < 2 ^ p + 1 := by exact_mod_cast this
  omega

theorem fl_fl (x : ℚ) : fl (fl x) = fl x := by
  obtain ⟨n, t, h, hn⟩ := flp_repr 53 x
  unfold fl; rw [h]; exact flp_of_int_mul 53 (by norm_num) n t hn

theorem fl_fl_add_zero (x : ℚ) : fl (fl x + 0) = fl x := by rw [add_zero, fl_fl]

end Repsilon.Float
