import RepsilonProofs.Float.Agree

namespace Repsilon.Float.Sites

open E

def dartEpley (load : ℚ) (r : ℕ) : ℤ :=
  if r ≤ 1 then roundHalfUp load else roundHalfUp (fl (load * fl (1 + fl ((r : ℚ) / 30))))

def epleyE (load : E) (r : ℕ) : E := .mul load (.add (.num 1) (.div (.num r) (.num 30)))

def dartBwLoad (F B A : ℕ) : ℚ := fl (fl (fl ((F : ℚ) / 100) * fl ((B : ℚ) / 10)) + A)

def bwE (F B : ℕ) : E := .mul (.dec ((F : ℚ) / 100)) (.dec ((B : ℚ) / 10))

theorem dartBwLoad_zero (F B : ℕ) : dartBwLoad F B 0 = (bwE F B).dbl := by
  simp only [dartBwLoad, bwE, dbl, Nat.cast_zero, add_zero, fl_fl]

theorem epley_whole_loads_round_exactly_off_ties (L r : ℕ) (hL : 1 ≤ L) (hL2 : L ≤ 2000)
    (hr : 2 ≤ r) (hr2 : r ≤ 12) (hnt : ∀ k : ℤ, (L : ℚ) * (30 + r) / 30 ≠ k + 1 / 2) :
    dartEpley L r = roundHalfUp ((L : ℚ) * (30 + r) / 30) := by
  have hex : (epleyE (.num L) r).exact = ((L * (30 + r) : ℕ) : ℤ) / (30 : ℕ) := by
    simp only [epleyE, exact]; push_cast; field_simp
  have hex' : (epleyE (.num L) r).exact = (L : ℚ) * (30 + r) / 30 := by
    simp only [epleyE, exact]; field_simp
  have hd : dartEpley L r = roundHalfUp (epleyE (.num L) r).dbl := by
    simp [dartEpley, epleyE, dbl, show ¬ r ≤ 1 by omega]
  rw [hd, ← hex']
  have hLq : (L : ℚ) ≤ 2000 := by exact_mod_cast hL2
  have hrq : (r : ℚ) ≤ 12 := by exact_mod_cast hr2
  refine halfUp_agrees _ ?_ (θ := 4 * u) (M := 2800) (by norm_num) hex ?_ ?_ ?_ (by norm_num [u])
    (by rwa [hex'])
  · simp only [epleyE, ok]
    exact ⟨by exact_mod_cast hL, by norm_num, by exact_mod_cast (by omega : 0 < r), by norm_num⟩
  · simp only [epleyE, lo, bnd]; norm_num [u]
  · simp only [epleyE, hi, bnd]; norm_num [u]
  · rw [hex']; have : (0 : ℚ) ≤ L := by positivity
    nlinarith

theorem bodyweight_load_rounds_exactly_off_ties (F B : ℕ) (hF : 1 ≤ F) (hF2 : F ≤ 100)
    (hB : 1 ≤ B) (hB2 : B ≤ 10000) (hnt : ∀ k : ℤ, (F * B : ℚ) / 1000 ≠ k + 1 / 2) :
    dartEpley (dartBwLoad F B 0) 1 = roundHalfUp ((F * B : ℚ) / 1000) := by
  have hex' : (bwE F B).exact = (F * B : ℚ) / 1000 := by
    simp only [bwE, exact]; field_simp; ring
  have hex : (bwE F B).exact = ((F * B : ℕ) : ℤ) / (1000 : ℕ) := by rw [hex']; push_cast; ring
  simp only [dartEpley, le_refl, ite_true, dartBwLoad_zero]
  rw [← hex']
  have hFq : (F : ℚ) ≤ 100 := by exact_mod_cast hF2
  have hBq : (B : ℚ) ≤ 10000 := by exact_mod_cast hB2
  refine halfUp_agrees _ ?_ (θ := 4 * u) (M := 1000) (by norm_num) hex ?_ ?_ ?_ (by norm_num [u])
    (by rwa [hex'])
  · simp only [bwE, ok]
    exact ⟨div_pos (by exact_mod_cast hF) (by norm_num), div_pos (by exact_mod_cast hB) (by norm_num)⟩
  · simp only [bwE, lo, bnd]; norm_num [u]
  · simp only [bwE, hi, bnd]; norm_num [u]
  · rw [hex']; have : (0 : ℚ) ≤ F := by positivity
    have : (0 : ℚ) ≤ B := by positivity
    rw [div_le_iff₀ (by norm_num)]; nlinarith

theorem epley_bodyweight_rounds_exactly_off_ties (F B r : ℕ) (hF : 1 ≤ F) (hF2 : F ≤ 100)
    (hB : 1 ≤ B) (hB2 : B ≤ 10000) (hr : 2 ≤ r) (hr2 : r ≤ 12)
    (hnt : ∀ k : ℤ, (F * B * (30 + r) : ℚ) / 30000 ≠ k + 1 / 2) :
    dartEpley (dartBwLoad F B 0) r = roundHalfUp ((F * B * (30 + r) : ℚ) / 30000) := by
  have hex' : (epleyE (bwE F B) r).exact = (F * B * (30 + r) : ℚ) / 30000 := by
    simp only [epleyE, bwE, exact]; field_simp; ring
  have hex : (epleyE (bwE F B) r).exact = ((F * B * (30 + r) : ℕ) : ℤ) / (30000 : ℕ) := by
    rw [hex']; push_cast; ring
  have hd : dartEpley (dartBwLoad F B 0) r = roundHalfUp (epleyE (bwE F B) r).dbl := by
    simp [dartEpley, epleyE, dbl, dartBwLoad_zero, show ¬ r ≤ 1 by omega]
  rw [hd, ← hex']
  have hFq : (F : ℚ) ≤ 100 := by exact_mod_cast hF2
  have hBq : (B : ℚ) ≤ 10000 := by exact_mod_cast hB2
  have hrq : (r : ℚ) ≤ 12 := by exact_mod_cast hr2
  refine halfUp_agrees _ ?_ (θ := 7 * u) (M := 1400) (by norm_num) hex ?_ ?_ ?_ (by norm_num [u])
    (by rwa [hex'])
  · simp only [epleyE, bwE, ok]
    exact ⟨⟨div_pos (by exact_mod_cast hF) (by norm_num), div_pos (by exact_mod_cast hB) (by norm_num)⟩,
      by norm_num, by exact_mod_cast (by omega : 0 < r), by norm_num⟩
  · simp only [epleyE, bwE, lo, bnd]; norm_num [u]
  · simp only [epleyE, bwE, hi, bnd]; norm_num [u]
  · rw [hex']; have : (0 : ℚ) ≤ F := by positivity
    have : (0 : ℚ) ≤ B := by positivity
    rw [div_le_iff₀ (by norm_num)]
    have : (F : ℚ) * B ≤ 1000000 := by nlinarith
    nlinarith

def dartWeightField (e r F B : ℕ) : ℤ :=
  let load := fl ((e : ℚ) / fl (1 + fl ((r : ℚ) / 30)))
  max 0 (roundHalfUp (fl (fl (load - fl (fl ((F : ℚ) / 100) * fl ((B : ℚ) / 10))) / 5)) * 5)

def exactWeightField (e r F B : ℕ) : ℚ := (30 * e / (30 + r) - F * B / 1000 : ℚ) / 5

theorem weight_field_rounds_exactly_off_ties (e r F B : ℕ) (he : 1 ≤ e) (he2 : e ≤ 2000)
    (hr : 2 ≤ r) (hr2 : r ≤ 12) (hF : 1 ≤ F) (hF2 : F ≤ 100) (hB : 1 ≤ B) (hB2 : B ≤ 10000)
    (hnt : ∀ k : ℤ, exactWeightField e r F B ≠ k + 1 / 2) :
    dartWeightField e r F B = max 0 (roundHalfUp (exactWeightField e r F B) * 5) := by
  set t1 : E := .div (.num e) (.add (.num 1) (.div (.num r) (.num 30)))
  have hok1 : t1.ok := by
    simp only [t1, ok]
    exact ⟨by exact_mod_cast he, by norm_num, by exact_mod_cast (by omega : 0 < r), by norm_num⟩
  have hok2 : (bwE F B).ok :=
    ⟨div_pos (by exact_mod_cast hF) (by norm_num), div_pos (by exact_mod_cast hB) (by norm_num)⟩
  have n1 := near t1 hok1 (θ := 4 * u) (by simp only [t1, lo, bnd]; norm_num [u])
    (by simp only [t1, hi, bnd]; norm_num [u])
  have n2 := near (bwE F B) hok2 (θ := 4 * u) (by simp only [bwE, lo, bnd]; norm_num [u])
    (by simp only [bwE, hi, bnd]; norm_num [u])
  have e1 : t1.exact = 30 * e / (30 + r) := by simp only [t1, exact]; field_simp
  have e2 : (bwE F B).exact = F * B / 1000 := by simp only [bwE, exact]; field_simp; ring
  have hd1 : t1.dbl = fl ((e : ℚ) / fl (1 + fl ((r : ℚ) / 30))) := by simp [t1, dbl]
  have hd2 : (bwE F B).dbl = fl (fl ((F : ℚ) / 100) * fl ((B : ℚ) / 10)) := by simp [bwE, dbl]
  rw [e1, hd1] at n1
  rw [e2, hd2] at n2
  have hrq : (2 : ℚ) ≤ r := by exact_mod_cast hr
  have heq : (e : ℚ) ≤ 2000 := by exact_mod_cast he2
  have hFq : (F : ℚ) ≤ 100 := by exact_mod_cast hF2
  have hBq : (B : ℚ) ≤ 10000 := by exact_mod_cast hB2
  have b1 : 30 * (e : ℚ) / (30 + r) ≤ 2000 := by
    rw [div_le_iff₀ (by positivity)]; nlinarith
  have b1' : 0 ≤ 30 * (e : ℚ) / (30 + r) := by positivity
  have b2 : (F : ℚ) * B / 1000 ≤ 1000 := by
    rw [div_le_iff₀ (by norm_num)]; nlinarith [(Nat.cast_nonneg F : (0 : ℚ) ≤ F)]
  have b2' : 0 ≤ (F : ℚ) * B / 1000 := by positivity
  set c1 := fl ((e : ℚ) / fl (1 + fl ((r : ℚ) / 30)))
  set c2 := fl (fl ((F : ℚ) / 100) * fl ((B : ℚ) / 10))
  have hu : u = 1 / 2 ^ 53 := rfl
  rw [abs_le] at n1 n2
  have x1 := fl_near (c1 - c2)
  rw [abs_le] at x1
  have hc : |c1 - c2| ≤ 3100 := by rw [abs_le]; constructor <;> nlinarith [n1.1, n1.2, n2.1, n2.2]
  rw [abs_le] at hc
  set x := fl (c1 - c2)
  have hx : |x| ≤ 3200 := by
    rw [abs_le]; constructor <;> nlinarith [abs_nonneg (c1 - c2), abs_le.2 hc, le_abs_self (c1 - c2),
      neg_abs_le (c1 - c2)]
  have x2 := fl_near (x / 5)
  rw [abs_le] at x2 hx
  have hr3 : (r : ℚ) ≤ 12 := by exact_mod_cast hr2
  have m1 : |x - (c1 - c2)| ≤ u * 3100 := by
    calc _ ≤ u * |c1 - c2| := fl_near _
      _ ≤ u * 3100 := by gcongr; exact abs_le.2 hc
  have hxabs : |x / 5| ≤ 640 := by
    rw [abs_div, abs_of_pos (by norm_num : (0 : ℚ) < 5), div_le_iff₀ (by norm_num)]
    have := abs_le.2 hx; linarith
  have m2 : |fl (x / 5) - x / 5| ≤ u * 640 := by
    calc _ ≤ u * |x / 5| := fl_near _
      _ ≤ u * 640 := by gcongr
  have hd0 : |fl (x / 5) - exactWeightField e r F B| < 1 / 420000 := by
    rw [abs_le] at m1 m2
    rw [abs_lt]
    unfold exactWeightField
    rw [hu] at m1 m2 n1 n2
    constructor <;> nlinarith [n1.1, n1.2, n2.1, n2.2, m1.1, m1.2, m2.1, m2.2]
  have hden : (1 : ℚ) / 420000 ≤ 1 / (2 * ((5000 * (30 + r) : ℕ) : ℚ)) := by
    push_cast; gcongr; linarith
  have hdist := lt_of_lt_of_le hd0 hden
  have hlat : exactWeightField e r F B =
      (((30000 * e - F * B * (30 + r) : ℤ)) : ℚ) / ((5000 * (30 + r) : ℕ) : ℚ) := by
    unfold exactWeightField; push_cast; field_simp; ring
  have := roundHalfUp_agrees hdist (fun k => by
    rw [hlat]; exact lattice_gap_half _ _ (by positivity) k (by rw [← hlat]; exact hnt k))
  simp only [dartWeightField]
  rw [this]

end Repsilon.Float.Sites
