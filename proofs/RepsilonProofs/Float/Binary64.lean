import Mathlib

namespace Repsilon.Float

def roundEven (y : ℚ) : ℤ :=
  if y - ⌊y⌋ < 1 / 2 then ⌊y⌋
  else if 1 / 2 < y - ⌊y⌋ then ⌊y⌋ + 1
  else if ⌊y⌋ % 2 = 0 then ⌊y⌋ else ⌊y⌋ + 1

theorem roundEven_near (y : ℚ) : |(roundEven y : ℚ) - y| ≤ 1 / 2 := by
  have h0 := Int.floor_le y
  have h1 := Int.lt_floor_add_one y
  unfold roundEven
  split_ifs <;> push_cast <;> rw [abs_le] <;> constructor <;> linarith

def flp (p : ℕ) (x : ℚ) : ℚ :=
  if x = 0 then 0
  else (roundEven (x / 2 ^ (Int.log 2 |x| - (p - 1 : ℤ))) : ℚ) * 2 ^ (Int.log 2 |x| - (p - 1 : ℤ))

def fl : ℚ → ℚ := flp 53

def fl32 : ℚ → ℚ := flp 24

theorem flp_near (p : ℕ) (x : ℚ) : |flp p x - x| ≤ |x| / 2 ^ p := by
  unfold flp
  split_ifs with hx
  · simp [hx]
  set L := Int.log 2 |x|
  set q : ℚ := 2 ^ (L - (p - 1 : ℤ))
  have hq : 0 < q := zpow_pos (by norm_num) _
  have hL : (2 : ℚ) ^ L ≤ |x| := Int.zpow_log_le_self (by norm_num) (abs_pos.2 hx)
  have hr := roundEven_near (x / q)
  have key : (roundEven (x / q) : ℚ) * q - x = ((roundEven (x / q) : ℚ) - x / q) * q := by
    field_simp
  rw [key, abs_mul, abs_of_pos hq]
  have hq2 : q / 2 = 2 ^ L / 2 ^ p := by
    simp only [q]
    rw [zpow_sub₀ (by norm_num : (2 : ℚ) ≠ 0)]
    have : (2 : ℚ) ^ ((p : ℤ) - 1) = 2 ^ p / 2 := by
      rw [zpow_sub₀ (by norm_num : (2 : ℚ) ≠ 0), zpow_natCast, zpow_one]
    rw [this]
    field_simp
  calc |(roundEven (x / q) : ℚ) - x / q| * q ≤ 1 / 2 * q := by gcongr
    _ = 2 ^ L / 2 ^ p := by rw [← hq2]; ring
    _ ≤ |x| / 2 ^ p := by gcongr

def u : ℚ := 1 / 2 ^ 53

theorem fl_near (x : ℚ) : |fl x - x| ≤ u * |x| := by
  have := flp_near 53 x
  unfold u; rw [fl]; linarith [show |x| / 2 ^ 53 = 1 / 2 ^ 53 * |x| by ring]

theorem fl32_near (x : ℚ) : |fl32 x - x| ≤ |x| / 2 ^ 24 := flp_near 24 x

def roundHalfUp (x : ℚ) : ℤ := ⌊x + 1 / 2⌋

theorem roundHalfUp_agrees {c e d : ℚ} (hc : |c - e| < d)
    (hd : ∀ k : ℤ, d ≤ |e - ((k : ℚ) + 1 / 2)|) : roundHalfUp c = roundHalfUp e := by
  unfold roundHalfUp
  set n := ⌊e + 1 / 2⌋
  have h0 := Int.floor_le (e + 1 / 2)
  have h1 := Int.lt_floor_add_one (e + 1 / 2)
  have lo := hd (n - 1)
  have hi := hd n
  push_cast at lo hi
  rw [abs_of_nonneg (by linarith)] at lo
  rw [abs_of_neg (by linarith)] at hi
  rw [abs_lt] at hc
  rw [Int.floor_eq_iff]
  constructor <;> linarith

theorem floor_agrees {c e d : ℚ} (hc : |c - e| < d) (hd : ∀ k : ℤ, d ≤ |e - k|) : ⌊c⌋ = ⌊e⌋ := by
  set n := ⌊e⌋
  have h0 := Int.floor_le e
  have h1 := Int.lt_floor_add_one e
  have lo := hd n
  have hi := hd (n + 1)
  push_cast at hi
  rw [abs_of_nonneg (by linarith)] at lo
  rw [abs_of_neg (by linarith)] at hi
  rw [abs_lt] at hc
  rw [Int.floor_eq_iff]
  constructor <;> linarith

theorem int_div_gap (z : ℤ) (D : ℚ) (hD : 0 < D) (hz : z ≠ 0) : 1 / D ≤ |(z : ℚ) / D| := by
  rw [abs_div, abs_of_pos hD]
  have : (1 : ℚ) ≤ |(z : ℚ)| := by rw [← Int.cast_abs]; exact_mod_cast Int.one_le_abs hz
  gcongr

theorem lattice_gap_half (N : ℤ) (D : ℕ) (hD : 0 < D) (k : ℤ)
    (h : (N : ℚ) / D ≠ k + 1 / 2) : 1 / (2 * D) ≤ |(N : ℚ) / D - (k + 1 / 2)| := by
  have hD' : (0 : ℚ) < D := by exact_mod_cast hD
  have e : (N : ℚ) / D - (k + 1 / 2) = ((2 * N - (2 * k + 1) * D : ℤ) : ℚ) / (2 * D) := by
    push_cast; field_simp
  rw [e]
  refine int_div_gap _ _ (by positivity) ?_
  intro h0; apply h
  have : (N : ℚ) / D - (k + 1 / 2) = 0 := by rw [e, h0]; simp
  linarith

theorem lattice_gap_int (N : ℤ) (D : ℕ) (hD : 0 < D) (k : ℤ)
    (h : (N : ℚ) / D ≠ k) : 1 / D ≤ |(N : ℚ) / D - k| := by
  have hD' : (0 : ℚ) < D := by exact_mod_cast hD
  have e : (N : ℚ) / D - k = ((N - k * D : ℤ) : ℚ) / D := by push_cast; field_simp
  rw [e]
  refine int_div_gap _ _ hD' ?_
  intro h0; apply h
  have : (N : ℚ) / D - k = 0 := by rw [e, h0]; simp
  linarith

end Repsilon.Float
