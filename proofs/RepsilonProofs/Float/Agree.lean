import RepsilonProofs.Float.Expr
import RepsilonProofs.Float.Exact

namespace Repsilon.Float.E

theorem halfUp_agrees (e : E) (h : e.ok) {θ M : ℚ} {N : ℤ} {D : ℕ} (hD : 0 < D)
    (hex : e.exact = N / D) (hl : 1 - θ ≤ e.lo) (hh : e.hi ≤ 1 + θ) (hM : e.exact ≤ M)
    (hs : θ * M * (2 * D) < 1) (hnt : ∀ k : ℤ, e.exact ≠ k + 1 / 2) :
    roundHalfUp e.dbl = roundHalfUp e.exact := by
  have hn := near e h hl hh
  have hx := (bounds e h).1
  have hθ : 0 ≤ θ := by
    by_contra hc; rw [not_le] at hc; nlinarith [abs_nonneg (e.dbl - e.exact)]
  have hD' : (0 : ℚ) < D := by exact_mod_cast hD
  apply roundHalfUp_agrees (d := 1 / (2 * D))
  · calc |e.dbl - e.exact| ≤ θ * e.exact := hn
      _ ≤ θ * M := by gcongr
      _ < 1 / (2 * D) := by rw [lt_div_iff₀ (by positivity)]; linarith
  · intro k; rw [hex]; exact lattice_gap_half N D hD k (by rw [← hex]; exact hnt k)

theorem floor_agrees' (e : E) (h : e.ok) {θ M : ℚ} {N : ℤ} {D : ℕ} (hD : 0 < D)
    (hex : e.exact = N / D) (hl : 1 - θ ≤ e.lo) (hh : e.hi ≤ 1 + θ) (hM : e.exact ≤ M)
    (hs : θ * M * D < 1) (hnt : ∀ k : ℤ, e.exact ≠ k) :
    ⌊e.dbl⌋ = ⌊e.exact⌋ := by
  have hn := near e h hl hh
  have hx := (bounds e h).1
  have hθ : 0 ≤ θ := by
    by_contra hc; rw [not_le] at hc; nlinarith [abs_nonneg (e.dbl - e.exact)]
  have hD' : (0 : ℚ) < D := by exact_mod_cast hD
  apply floor_agrees (d := 1 / D)
  · calc |e.dbl - e.exact| ≤ θ * e.exact := hn
      _ ≤ θ * M := by gcongr
      _ < 1 / D := by rw [lt_div_iff₀ (by positivity)]; linarith
  · intro k; rw [hex]; exact lattice_gap_int N D hD k (by rw [← hex]; exact hnt k)

theorem halfUp_agrees_far (e : E) (h : e.ok) {θ δ : ℚ} (hl : 1 - θ ≤ e.lo) (hh : e.hi ≤ 1 + θ)
    (hδ : θ * e.exact < δ) (hfar : ∀ k : ℤ, δ ≤ |e.exact - ((k : ℚ) + 1 / 2)|) :
    roundHalfUp e.dbl = roundHalfUp e.exact :=
  roundHalfUp_agrees (lt_of_le_of_lt (near e h hl hh) hδ) hfar

theorem lo_sum (acc : E) (bs : List ℚ) (m : ℕ) (hm : 1 ≤ m) (hl : (1 - u) ^ m ≤ acc.lo)
    (hh : acc.hi ≤ (1 + u) ^ m) :
    (1 - u) ^ (m + bs.length) ≤ (bs.foldl (fun a b => .add a (.dec b)) acc).lo ∧
      (bs.foldl (fun a b => .add a (.dec b)) acc).hi ≤ (1 + u) ^ (m + bs.length) := by
  induction bs generalizing acc m with
  | nil => simpa using ⟨hl, hh⟩
  | cons b bs ih =>
    simp only [List.foldl_cons, List.length_cons]
    have hu := u_pos
    have hu1 := u_lt
    have hp : (1 - u) ^ m ≤ 1 - u := by
      calc (1 - u) ^ m ≤ (1 - u) ^ 1 := pow_le_pow_of_le_one (by linarith) (by linarith) hm
        _ = 1 - u := pow_one _
    have hq : 1 + u ≤ (1 + u) ^ m := by
      calc 1 + u = (1 + u) ^ 1 := (pow_one _).symm
        _ ≤ (1 + u) ^ m := pow_le_pow_right₀ (by linarith) hm
    have := ih (.add acc (.dec b)) (m + 1) (by omega) ?_ ?_
    · rw [show m + (bs.length + 1) = m + 1 + bs.length by ring]; exact this
    · simp only [lo, bnd]
      rw [pow_succ]
      apply mul_le_mul_of_nonneg_right _ (by linarith)
      exact le_min hl hp
    · simp only [hi, bnd]
      rw [pow_succ]
      apply mul_le_mul_of_nonneg_right _ (by linarith)
      exact max_le hh hq

end Repsilon.Float.E
