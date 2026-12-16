import RepsilonProofs.Float.Agree

namespace Repsilon.Float.Sites

open E

def sumE (q0 : ℚ) (qs : List ℚ) : E := qs.foldl (fun a q => .add a (.dec q)) (.dec q0)

def dartSum (xs : List ℚ) : ℚ := xs.foldl (fun s x => fl (s + x)) 0

def dartAverage (xs : List ℚ) : ℚ := fl (dartSum xs / xs.length)

theorem fold_dbl (acc : E) (qs : List ℚ) :
    (qs.map fl).foldl (fun s x => fl (s + x)) acc.dbl =
      (qs.foldl (fun a q => .add a (.dec q)) acc).dbl := by
  induction qs generalizing acc with
  | nil => rfl
  | cons q qs ih => exact ih (.add acc (.dec q))

theorem fold_exact (acc : E) (qs : List ℚ) :
    (qs.foldl (fun a q => .add a (.dec q)) acc).exact = acc.exact + qs.sum := by
  induction qs generalizing acc with
  | nil => simp
  | cons q qs ih => rw [List.foldl_cons, ih]; simp [exact]; ring

theorem fold_ok (acc : E) (qs : List ℚ) (h : acc.ok) (hq : ∀ q ∈ qs, 0 < q) :
    (qs.foldl (fun a q => .add a (.dec q)) acc).ok := by
  induction qs generalizing acc with
  | nil => exact h
  | cons q qs ih =>
    exact ih _ ⟨h, hq q (by simp)⟩ (fun x hx => hq x (by simp [hx]))

theorem dartAverage_eq (q0 : ℚ) (qs : List ℚ) :
    dartAverage ((q0 :: qs).map fl) = (E.div (sumE q0 qs) (.num (qs.length + 1))).dbl := by
  simp only [dartAverage, dartSum, List.map_cons, List.foldl_cons, zero_add, fl_fl, dbl,
    List.length_cons, List.length_map, Nat.cast_add, Nat.cast_one]
  rw [show fl q0 = (E.dec q0).dbl from rfl, fold_dbl]
  rfl

theorem sum_div10 (bs : List ℕ) : (bs.map fun (b : ℕ) => (b : ℚ) / 10).sum = (bs.sum : ℚ) / 10 := by
  induction bs with
  | nil => simp
  | cons b bs ih => simp only [List.map_cons, List.sum_cons, ih]; push_cast; ring

def tenthsShown (shortest : ℚ) : ℤ := roundHalfUp (10 * shortest)

theorem the_average_shows_its_exact_tenth_off_ties (b0 : ℕ) (bs : List ℕ) (hn : bs.length ≤ 6)
    (hb : ∀ b ∈ b0 :: bs, 1 ≤ b ∧ b ≤ 10000) (S : ℚ)
    (hS : |S - dartAverage ((b0 :: bs).map fun (b : ℕ) => fl ((b : ℚ) / 10))| ≤
      u * |dartAverage ((b0 :: bs).map fun (b : ℕ) => fl ((b : ℚ) / 10))|)
    (hnt : ∀ k : ℤ, ((b0 :: bs).sum : ℚ) / (bs.length + 1) ≠ k + 1 / 2) :
    tenthsShown S = roundHalfUp (((b0 :: bs).sum : ℚ) / (bs.length + 1)) := by
  obtain ⟨qs, hqs⟩ : ∃ qs : List ℚ, qs = bs.map fun (b : ℕ) => (b : ℚ) / 10 := ⟨_, rfl⟩
  have hmap : ((b0 :: bs).map fun (b : ℕ) => fl ((b : ℚ) / 10)) = ((b0 / 10 : ℚ) :: qs).map fl := by
    simp [hqs, Function.comp_def]
  rw [hmap, dartAverage_eq] at hS
  set t := E.div (sumE ((b0 : ℚ) / 10) qs) (.num (qs.length + 1))
  have hlen : qs.length = bs.length := by simp [hqs]
  have hpos : ∀ b ∈ b0 :: bs, (0 : ℚ) < b := fun b hb' => by
    have := (hb b hb').1; exact Nat.cast_pos.2 (by omega)
  have hok : t.ok := by
    refine ⟨fold_ok _ _ (show (0 : ℚ) < (b0 : ℚ) / 10 from div_pos (hpos b0 List.mem_cons_self) (by norm_num)) ?_, ?_⟩
    · intro q hq
      rw [hqs] at hq
      obtain ⟨b, hb', hbq⟩ := List.mem_map.1 hq
      rw [← hbq]; exact div_pos (hpos b (by simp [hb'])) (by norm_num)
    · simp only [ok]; positivity
  have hu := u_pos
  have hu1 := u_lt
  obtain ⟨l1, h1⟩ := lo_sum (.dec ((b0 : ℚ) / 10)) qs 1 le_rfl (by simp [lo, bnd]) (by simp [hi, bnd])
  have hl : 1 - 9 * u ≤ t.lo := by
    have b8 : (1 - u) ^ 8 ≤ (1 - u) ^ (1 + qs.length) * (1 - u) := by
      rw [← pow_succ]; exact pow_le_pow_of_le_one (by linarith) (by linarith) (by omega)
    have bern : 1 - 8 * u ≤ (1 - u) ^ 8 := by
      have := one_add_mul_le_pow (a := -u) (by linarith) 8
      push_cast at this; linarith
    have h2 : 1 - 9 * u ≤ (sumE ((b0 : ℚ) / 10) qs).bnd.1 * (1 - u) :=
      le_trans (by linarith) (mul_le_mul_of_nonneg_right l1 (by linarith))
    simpa [t, lo, bnd] using h2
  have hh : t.hi ≤ 1 + 9 * u := by
    have b8 : (1 + u) ^ (1 + qs.length) * (1 + u) ≤ (1 + u) ^ 8 := by
      rw [← pow_succ]; exact pow_le_pow_right₀ (by linarith) (by omega)
    have c8 : (1 + u) ^ 8 ≤ 1 + 9 * u := by norm_num [u]
    have h2 : (sumE ((b0 : ℚ) / 10) qs).bnd.2 * (1 + u) ≤ 1 + 9 * u :=
      (mul_le_mul_of_nonneg_right h1 (by linarith)).trans (b8.trans c8)
    simpa [t, hi, bnd] using h2
  have hn' := near t hok hl hh
  have hex : t.exact = ((b0 :: bs).sum : ℚ) / (10 * (bs.length + 1)) := by
    simp only [t, sumE, exact, fold_exact]
    rw [hqs, sum_div10, List.length_map, List.sum_cons]
    push_cast; field_simp
  have hsum : ((b0 :: bs).sum : ℚ) ≤ 10000 * (bs.length + 1) := by
    have := List.sum_le_length_nsmul (b0 :: bs) 10000 (fun b hb' => (hb b hb').2)
    simp only [List.length_cons, smul_eq_mul] at this
    have h' : (((b0 :: bs).sum : ℕ) : ℚ) ≤ ((bs.length : ℚ) + 1) * 10000 := by exact_mod_cast this
    linarith
  have hnq : (bs.length : ℚ) ≤ 6 := by exact_mod_cast hn
  have hM : t.exact ≤ 1000 := by
    rw [hex, div_le_iff₀ (by positivity)]; linarith
  have hx := (bounds t hok).1
  have hc : |t.dbl| ≤ 1001 := by
    have m := mul_le_mul_of_nonneg_left hM (by linarith : (0 : ℚ) ≤ 9 * u)
    rw [abs_le] at hn' ⊢
    have : 9 * u * 1000 ≤ 1 := by norm_num [u]
    constructor <;> nlinarith [hn'.1, hn'.2]
  have hS' : |S - t.dbl| ≤ u * 1001 := hS.trans (mul_le_mul_of_nonneg_left hc hu.le)
  rw [abs_le] at hn'
  unfold tenthsShown
  apply roundHalfUp_agrees (d := 1 / (2 * (bs.length + 1 : ℕ)))
  · rw [abs_lt]
    have h10 : 10 * t.exact = ((b0 :: bs).sum : ℚ) / (bs.length + 1) := by
      rw [hex]; field_simp
    rw [abs_le] at hS'
    have hd : (1 : ℚ) / 14 ≤ 1 / (2 * ((bs.length + 1 : ℕ) : ℚ)) := by
      push_cast; gcongr; linarith
    rw [← h10]
    unfold u at hS' hn'
    constructor <;> nlinarith [hS'.1, hS'.2, hn'.1, hn'.2, hd]
  · intro k
    have e1 : (((b0 :: bs).sum : ℤ) : ℚ) = (((b0 :: bs).sum : ℕ) : ℚ) := Int.cast_natCast _
    have e2 : (((bs.length + 1 : ℕ)) : ℚ) = (bs.length : ℚ) + 1 := by push_cast; ring
    have := lattice_gap_half ((b0 :: bs).sum : ℤ) (bs.length + 1) (by omega) k (by
      rw [e1, e2]; exact hnt k)
    rw [e1, e2] at this; rw [e2]; exact this

end Repsilon.Float.Sites
