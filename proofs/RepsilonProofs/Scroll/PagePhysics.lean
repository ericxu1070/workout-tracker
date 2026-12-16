import Mathlib.Tactic

namespace Repsilon.Scroll

/-- Dart's `roundToDouble`: to the nearest whole number, half away from zero. -/
def roundAway (q : ℚ) : ℤ := if 0 ≤ q then ⌊q + 1 / 2⌋ else -⌊-q + 1 / 2⌋

/-- What a let-go hands back, as `createBallisticSimulation` decides it. -/
inductive Ballistic where
  | rest
  | page (k : ℤ)
  | edge (target : ℚ)
  | fling
  deriving DecidableEq, Repr

/-- `ClampingScrollPhysics.createBallisticSimulation`, the Android parent. -/
def clamping (px v tolV maxE : ℚ) : Ballistic :=
  if maxE < px then .edge maxE
  else if px < 0 then .edge 0
  else if |v| < tolV then .rest
  else if 0 < v ∧ maxE ≤ px then .rest
  else if v < 0 ∧ px ≤ 0 then .rest
  else .fling

/-- `PageScrollPhysics._getTargetPixels` as a page number. -/
def pageAim (vp px v tolV : ℚ) : ℤ :=
  roundAway (if v < -tolV then px / vp - 1 / 2 else if tolV < v then px / vp + 1 / 2 else px / vp)

/-- `SpringPages` over the Android default: `PageScrollPhysics.createBallisticSimulation`, which
hands an edge it heads out of to its parent. -/
def springPages (vp px v tolV maxE : ℚ) : Ballistic :=
  if (v ≤ 0 ∧ px ≤ 0) ∨ (0 ≤ v ∧ maxE ≤ px) then clamping px v tolV maxE
  else if (pageAim vp px v tolV : ℚ) * vp ≠ px then .page (pageAim vp px v tolV)
  else .rest

theorem roundAway_near (q : ℚ) : |(roundAway q : ℚ) - q| ≤ 1 / 2 := by
  unfold roundAway
  split
  · have h1 := Int.floor_le (q + 1 / 2)
    have h2 := Int.lt_floor_add_one (q + 1 / 2)
    rw [abs_le]; constructor <;> linarith
  · have h1 := Int.floor_le (-q + 1 / 2)
    have h2 := Int.lt_floor_add_one (-q + 1 / 2)
    rw [abs_le]; push_cast; constructor <;> linarith

theorem roundAway_nonneg (q : ℚ) (h : -1 / 2 < q) : 0 ≤ roundAway q := by
  unfold roundAway
  split
  · exact Int.floor_nonneg.2 (by linarith)
  · have : ⌊-q + 1 / 2⌋ = 0 := by
      rw [Int.floor_eq_iff]; constructor <;> push_cast <;> linarith
    rw [this]; rfl

theorem roundAway_le (q : ℚ) (n : ℤ) (h : q < n + 1 / 2) : roundAway q ≤ n := by
  unfold roundAway
  split
  · have := Int.floor_le (q + 1 / 2)
    have : (⌊q + 1 / 2⌋ : ℚ) < n + 1 := by linarith
    exact_mod_cast Int.lt_add_one_iff.1 (by exact_mod_cast this)
  · have : -n ≤ ⌊-q + 1 / 2⌋ := Int.le_floor.2 (by push_cast; linarith)
    omega

theorem a_page_target_is_a_page_in_range (vp px v tolV : ℚ) (n : ℕ) (hvp : 0 < vp) (htol : 0 ≤ tolV)
    (h0 : 0 ≤ px) (hmax : px ≤ n * vp) (k : ℤ) (hk : springPages vp px v tolV (n * vp) = .page k) :
    0 ≤ k ∧ k ≤ n := by
  unfold springPages at hk
  split at hk
  · unfold clamping at hk; split_ifs at hk
  rename_i hout
  push Not at hout
  split at hk
  · cases hk
    have hp0 : 0 ≤ px / vp := div_nonneg h0 hvp.le
    have hpn : px / vp ≤ n := (div_le_iff₀ hvp).2 hmax
    unfold pageAim
    split_ifs with h1 h2
    · have hpos : 0 < px := hout.1 (by linarith)
      have : 0 < px / vp := div_pos hpos hvp
      exact ⟨roundAway_nonneg _ (by linarith), roundAway_le _ _ (by push_cast; linarith)⟩
    · have hlt : px < n * vp := hout.2 (by linarith)
      have : px / vp < n := (div_lt_iff₀ hvp).2 hlt
      exact ⟨roundAway_nonneg _ (by linarith), roundAway_le _ _ (by push_cast; linarith)⟩
    · exact ⟨roundAway_nonneg _ (by linarith), roundAway_le _ _ (by push_cast; linarith)⟩
  · cases hk

theorem a_page_target_is_at_most_one_page_away (vp px v tolV maxE : ℚ) (k : ℤ)
    (hk : springPages vp px v tolV maxE = .page k) : |(k : ℚ) - px / vp| ≤ 1 := by
  unfold springPages at hk
  split at hk
  · unfold clamping at hk; split_ifs at hk
  split at hk
  · cases hk
    have := roundAway_near (if v < -tolV then px / vp - 1 / 2 else if tolV < v then px / vp + 1 / 2 else px / vp)
    unfold pageAim
    split_ifs at this ⊢ <;> rw [abs_le] at this ⊢ <;> constructor <;> linarith
  · cases hk

theorem a_still_release_snaps_to_the_nearest_page (vp px v tolV maxE : ℚ) (k : ℤ) (hv : |v| ≤ tolV)
    (hk : springPages vp px v tolV maxE = .page k) : |(k : ℚ) - px / vp| ≤ 1 / 2 := by
  unfold springPages at hk
  split at hk
  · unfold clamping at hk; split_ifs at hk
  split at hk
  · cases hk
    rw [abs_le] at hv
    unfold pageAim
    simp only [show ¬ v < -tolV by linarith, show ¬ tolV < v by linarith, ite_false]
    exact roundAway_near _
  · cases hk

theorem a_fling_never_lands_behind_where_it_let_go (vp px v tolV maxE : ℚ) (hvp : 0 < vp)
    (htol : 0 ≤ tolV) (k : ℤ)
    (hk : springPages vp px v tolV maxE = .page k) :
    (tolV < v → px ≤ k * vp) ∧ (v < -tolV → k * vp ≤ px) := by
  unfold springPages at hk
  split at hk
  · unfold clamping at hk; split_ifs at hk
  split at hk
  · cases hk
    constructor
    · intro hv
      have := roundAway_near (px / vp + 1 / 2)
      unfold pageAim
      by_cases h : v < -tolV
      · linarith
      simp only [h, hv, ite_true, ite_false]
      rw [abs_le] at this
      have : px / vp ≤ roundAway (px / vp + 1 / 2) := by linarith
      rwa [div_le_iff₀ hvp] at this
    · intro hv
      have := roundAway_near (px / vp - 1 / 2)
      unfold pageAim
      simp only [hv, ite_true]
      rw [abs_le] at this
      have : (roundAway (px / vp - 1 / 2) : ℚ) ≤ px / vp := by linarith
      rwa [le_div_iff₀ hvp] at this
  · cases hk

theorem out_of_range_springs_back_to_the_edge (vp px v tolV maxE : ℚ) (h0 : 0 ≤ maxE) :
    (maxE < px → 0 ≤ v → springPages vp px v tolV maxE = .edge maxE) ∧
      (px < 0 → v ≤ 0 → springPages vp px v tolV maxE = .edge 0) := by
  constructor
  · intro hp hv
    unfold springPages clamping
    simp only [hv, hp.le, hp, and_self, or_true, ite_true]
  · intro hp hv
    unfold springPages clamping
    simp only [hv, hp.le, and_self, true_or, show ¬ maxE < px by linarith, hp, ite_true, ite_false]

end Repsilon.Scroll
