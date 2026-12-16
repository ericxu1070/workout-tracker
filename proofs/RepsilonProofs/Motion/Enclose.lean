import Mathlib.Analysis.SpecialFunctions.Trigonometric.SeriesBounds
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Bounds
import Mathlib.Analysis.Real.Pi.Bounds
import RepsilonProofs.Motion.SpringModel

namespace Repsilon.Motion

open Real

/-- A closed interval with rational ends. -/
structure Box where
  lo : ℚ
  hi : ℚ

def Box.has (b : Box) (x : ℝ) : Prop := (b.lo : ℝ) ≤ x ∧ x ≤ b.hi

def down (q : ℚ) : ℚ := (⌊q * 2 ^ 64⌋ : ℚ) / 2 ^ 64
def up (q : ℚ) : ℚ := (⌈q * 2 ^ 64⌉ : ℚ) / 2 ^ 64

theorem down_le (q : ℚ) : down q ≤ q := by
  unfold down; rw [div_le_iff₀ (by positivity)]; exact Int.floor_le _

theorem le_up (q : ℚ) : q ≤ up q := by
  unfold up; rw [le_div_iff₀ (by positivity)]; exact Int.le_ceil _

def Box.exact (q : ℚ) : Box := ⟨q, q⟩
def Box.add (a b : Box) : Box := ⟨a.lo + b.lo, a.hi + b.hi⟩
def Box.neg (a : Box) : Box := ⟨-a.hi, -a.lo⟩
def Box.mul (a b : Box) : Box :=
  ⟨down (min (min (a.lo * b.lo) (a.lo * b.hi)) (min (a.hi * b.lo) (a.hi * b.hi))),
    up (max (max (a.lo * b.lo) (a.lo * b.hi)) (max (a.hi * b.lo) (a.hi * b.hi)))⟩
def Box.widen (a : Box) (e : ℚ) : Box := ⟨a.lo - e, a.hi + e⟩

theorem Box.exact_has (q : ℚ) : (Box.exact q).has q := ⟨le_rfl, le_rfl⟩

theorem Box.add_has {a b : Box} {x y : ℝ} (ha : a.has x) (hb : b.has y) : (a.add b).has (x + y) := by
  unfold Box.has Box.add at *; push_cast; constructor <;> linarith [ha.1, ha.2, hb.1, hb.2]

theorem Box.neg_has {a : Box} {x : ℝ} (ha : a.has x) : a.neg.has (-x) := by
  unfold Box.has Box.neg at *; push_cast; constructor <;> linarith [ha.1, ha.2]

theorem Box.widen_has {a : Box} {x y : ℝ} (e : ℚ) (ha : a.has x) (hxy : |y - x| ≤ e) : (a.widen e).has y := by
  unfold Box.has Box.widen at *; push_cast; rw [abs_le] at hxy; constructor <;> linarith [ha.1, ha.2]

theorem mul_between {x y a₁ a₂ b₁ b₂ : ℝ} (hx : a₁ ≤ x ∧ x ≤ a₂) (hy : b₁ ≤ y ∧ y ≤ b₂) :
    min (min (a₁ * b₁) (a₁ * b₂)) (min (a₂ * b₁) (a₂ * b₂)) ≤ x * y ∧
      x * y ≤ max (max (a₁ * b₁) (a₁ * b₂)) (max (a₂ * b₁) (a₂ * b₂)) := by
  obtain ⟨h1, h2⟩ := hx
  obtain ⟨h3, h4⟩ := hy
  have l1 : ∀ a : ℝ, min (a * b₁) (a * b₂) ≤ a * y ∧ a * y ≤ max (a * b₁) (a * b₂) := fun a => by
    rcases le_total 0 a with ha | ha
    · exact ⟨min_le_of_left_le (by nlinarith), le_max_of_le_right (by nlinarith)⟩
    · exact ⟨min_le_of_right_le (by nlinarith), le_max_of_le_left (by nlinarith)⟩
  have m1 := l1 a₁
  have m2 := l1 a₂
  rcases le_total 0 y with hy0 | hy0
  · have : a₁ * y ≤ x * y := by nlinarith
    have : x * y ≤ a₂ * y := by nlinarith
    constructor
    · exact min_le_of_left_le (m1.1.trans (by linarith))
    · exact le_max_of_le_right ((by linarith : x * y ≤ a₂ * y).trans m2.2)
  · have : a₂ * y ≤ x * y := by nlinarith
    have : x * y ≤ a₁ * y := by nlinarith
    constructor
    · exact min_le_of_right_le (m2.1.trans (by linarith))
    · exact le_max_of_le_left ((by linarith : x * y ≤ a₁ * y).trans m1.2)

theorem Box.mul_has {a b : Box} {x y : ℝ} (ha : a.has x) (hb : b.has y) : (a.mul b).has (x * y) := by
  obtain ⟨l, h⟩ := mul_between ha hb
  have dl := down_le (min (min (a.lo * b.lo) (a.lo * b.hi)) (min (a.hi * b.lo) (a.hi * b.hi)))
  have uh := le_up (max (max (a.lo * b.lo) (a.lo * b.hi)) (max (a.hi * b.lo) (a.hi * b.hi)))
  unfold Box.has Box.mul
  constructor
  · calc ((down _ : ℚ) : ℝ) ≤ ((min (min (a.lo * b.lo) (a.lo * b.hi)) (min (a.hi * b.lo) (a.hi * b.hi)) : ℚ) : ℝ) :=
          by exact_mod_cast dl
      _ ≤ x * y := by push_cast; exact l
  · calc x * y ≤ ((max (max (a.lo * b.lo) (a.lo * b.hi)) (max (a.hi * b.lo) (a.hi * b.hi)) : ℚ) : ℝ) := by
          push_cast; exact h
      _ ≤ _ := by exact_mod_cast uh

def expSum (x : ℚ) : ℕ → ℚ
  | 0 => 0
  | n + 1 => expSum x n + x ^ n / n.factorial

theorem expSum_cast (x : ℚ) (n : ℕ) :
    (expSum x n : ℝ) = ∑ i ∈ Finset.range n, (x : ℝ) ^ i / i.factorial := by
  induction n with
  | zero => simp [expSum]
  | succ n ih => rw [Finset.sum_range_succ, ← ih]; simp [expSum]

def expTerms : ℕ := 20

/-- `exp y` for `0 ≤ y ≤ 1`, from its Taylor sum and Lagrange's remainder. -/
def expSmall (y : ℚ) : Box :=
  ⟨down (expSum y expTerms), up (expSum y expTerms + y ^ expTerms * (expTerms + 1) / (expTerms.factorial * expTerms))⟩

theorem expSmall_has (y : ℚ) (h0 : 0 ≤ y) (h1 : y ≤ 1) : (expSmall y).has (exp y) := by
  have hy0 : (0 : ℝ) ≤ y := by exact_mod_cast h0
  have lo := Real.sum_le_exp_of_nonneg hy0 expTerms
  have hi := Real.exp_bound' hy0 (by exact_mod_cast h1) (n := expTerms) (by norm_num [expTerms])
  rw [← expSum_cast] at lo hi
  unfold Box.has expSmall
  constructor
  · exact le_trans (by exact_mod_cast down_le _) lo
  · have u := le_up (expSum y expTerms + y ^ expTerms * (expTerms + 1) / (expTerms.factorial * expTerms))
    have u' : ((expSum y expTerms + y ^ expTerms * (expTerms + 1) / (expTerms.factorial * expTerms) : ℚ) : ℝ) ≤
        ((up (expSum y expTerms + y ^ expTerms * (expTerms + 1) / (expTerms.factorial * expTerms)) : ℚ) : ℝ) := by
      exact_mod_cast u
    push_cast at u' ⊢
    linarith

def Box.sq (a : Box) : Box := ⟨down (a.lo ^ 2), up (a.hi ^ 2)⟩

theorem Box.sq_has {a : Box} {x : ℝ} (h0 : (0 : ℝ) ≤ a.lo) (ha : a.has x) : a.sq.has (x ^ 2) := by
  unfold Box.has Box.sq at *
  constructor
  · calc ((down (a.lo ^ 2) : ℚ) : ℝ) ≤ ((a.lo ^ 2 : ℚ) : ℝ) := by exact_mod_cast down_le _
      _ ≤ x ^ 2 := by push_cast; exact pow_le_pow_left₀ h0 ha.1 2
  · calc x ^ 2 ≤ ((a.hi ^ 2 : ℚ) : ℝ) := by push_cast; exact pow_le_pow_left₀ (h0.trans ha.1) ha.2 2
      _ ≤ _ := by exact_mod_cast le_up _

theorem one_le_down (q : ℚ) (h : 1 ≤ q) : 1 ≤ down q := by
  unfold down
  rw [le_div_iff₀ (by positivity), one_mul]
  have : ((2 : ℤ) ^ 64 : ℤ) ≤ ⌊q * 2 ^ 64⌋ := Int.le_floor.2 (by push_cast; nlinarith)
  exact_mod_cast this

def squarings (x : ℚ) : ℕ := Nat.log 2 ⌈x⌉₊ + 2

def expNN (x : ℚ) : Box := (Box.sq)^[squarings x] (expSmall (x / 2 ^ squarings x))

theorem expSmall_lo_ge_one (y : ℚ) (h : 0 ≤ y) : 1 ≤ (expSmall y).lo := by
  apply one_le_down
  have : ∀ n, 1 ≤ expSum y (n + 1) := fun n => by
    induction n with
    | zero => simp [expSum]
    | succ n ih =>
      rw [expSum]; exact le_add_of_le_of_nonneg ih (div_nonneg (pow_nonneg h _) (by positivity))
  exact this 19

theorem iterate_sq_has (j : ℕ) (b : Box) (y : ℝ) (h0 : 1 ≤ b.lo) (hb : b.has (exp y)) :
    ((Box.sq)^[j] b).has (exp (y * 2 ^ j)) ∧ 1 ≤ ((Box.sq)^[j] b).lo := by
  induction j generalizing b y with
  | zero => simpa using ⟨hb, h0⟩
  | succ j ih =>
    rw [Function.iterate_succ_apply]
    have hs := Box.sq_has (by exact_mod_cast (show (0 : ℚ) ≤ b.lo by linarith)) hb
    rw [← Real.exp_natCast_mul] at hs
    have := ih b.sq (2 * y) (one_le_down _ (one_le_pow₀ h0)) (by push_cast at hs; exact hs)
    rw [pow_succ]; ring_nf at this ⊢; exact this

theorem expNN_has (x : ℚ) (h : 0 ≤ x) : (expNN x).has (exp x) ∧ 1 ≤ (expNN x).lo := by
  have hj : x / 2 ^ squarings x ≤ 1 := by
    rw [div_le_one (by positivity)]
    have := Nat.lt_pow_succ_log_self (by norm_num : 1 < 2) ⌈x⌉₊
    have hc : x ≤ ⌈x⌉₊ := Nat.le_ceil x
    have : (⌈x⌉₊ : ℚ) < 2 ^ (Nat.log 2 ⌈x⌉₊).succ := by exact_mod_cast this
    unfold squarings
    calc x ≤ _ := hc
      _ ≤ 2 ^ (Nat.log 2 ⌈x⌉₊).succ := this.le
      _ ≤ 2 ^ (Nat.log 2 ⌈x⌉₊ + 2) := pow_le_pow_right₀ (by norm_num) (by omega)
  have h0 : 0 ≤ x / 2 ^ squarings x := by positivity
  have := iterate_sq_has (squarings x) _ _ (expSmall_lo_ge_one _ h0) (expSmall_has _ h0 hj)
  unfold expNN
  push_cast at this
  rwa [div_mul_cancel₀ _ (by positivity)] at this

def Box.inv (a : Box) : Box := ⟨down (1 / a.hi), up (1 / a.lo)⟩

def expBox (x : ℚ) : Box := if 0 ≤ x then expNN x else (expNN (-x)).inv

theorem expBox_has (x : ℚ) : (expBox x).has (exp x) := by
  unfold expBox
  split
  · exact (expNN_has x (by assumption)).1
  · rename_i hx
    obtain ⟨⟨l, h⟩, h1⟩ := expNN_has (-x) (by linarith [not_le.1 hx])
    push_cast at l h
    have hp : 0 < exp (-(x : ℝ)) := exp_pos _
    have hlo : (0 : ℝ) < (expNN (-x)).lo := by
      have : (0 : ℚ) < (expNN (-x)).lo := by linarith
      exact_mod_cast this
    unfold Box.has Box.inv
    rw [show exp (x : ℝ) = 1 / exp (-(x : ℝ)) by rw [exp_neg, one_div, inv_inv]]
    constructor
    · calc ((down (1 / (expNN (-x)).hi) : ℚ) : ℝ) ≤ ((1 / (expNN (-x)).hi : ℚ) : ℝ) := by exact_mod_cast down_le _
        _ ≤ 1 / exp (-(x : ℝ)) := by push_cast; exact one_div_le_one_div_of_le hp h
    · calc 1 / exp (-(x : ℝ)) ≤ ((1 / (expNN (-x)).lo : ℚ) : ℝ) := by
            push_cast; exact one_div_le_one_div_of_le hlo l
        _ ≤ _ := by exact_mod_cast le_up _

def sinSum (x : ℚ) : ℕ → ℚ
  | 0 => 0
  | n + 1 => sinSum x n + (-1) ^ n * x ^ (2 * n + 1) / (2 * n + 1).factorial

def cosSum (x : ℚ) : ℕ → ℚ
  | 0 => 0
  | n + 1 => cosSum x n + (-1) ^ n * x ^ (2 * n) / (2 * n).factorial

theorem sinSum_cast (x : ℚ) (n : ℕ) :
    (sinSum x n : ℝ) = ∑ i ∈ Finset.range n, (-1) ^ i * (x : ℝ) ^ (2 * i + 1) / (2 * i + 1).factorial := by
  induction n with
  | zero => simp [sinSum]
  | succ n ih => rw [Finset.sum_range_succ, ← ih]; simp [sinSum]

theorem cosSum_cast (x : ℚ) (n : ℕ) :
    (cosSum x n : ℝ) = ∑ i ∈ Finset.range n, (-1) ^ i * (x : ℝ) ^ (2 * i) / (2 * i).factorial := by
  induction n with
  | zero => simp [cosSum]
  | succ n ih => rw [Finset.sum_range_succ, ← ih]; simp [cosSum]

def sinPos (y : ℚ) : Box := ⟨down (sinSum y 16), up (sinSum y 17)⟩

theorem sinPos_has (y : ℚ) (h : 0 < y) : (sinPos y).has (sin y) := by
  have hy : (0 : ℝ) < y := by exact_mod_cast h
  have lo := Real.sum_lt_sin_of_pos hy (n := 16) (by decide) (by norm_num)
  have hi := Real.sin_lt_sum_of_pos hy (n := 17) (by decide)
  rw [← sinSum_cast] at lo hi
  exact ⟨le_trans (by exact_mod_cast down_le _) lo.le, hi.le.trans (by exact_mod_cast le_up _)⟩

def sinRat (y : ℚ) : Box := if 0 < y then sinPos y else if y < 0 then (sinPos (-y)).neg else Box.exact 0

theorem sinRat_has (y : ℚ) : (sinRat y).has (sin y) := by
  unfold sinRat
  split
  · exact sinPos_has y (by assumption)
  split
  · have := Box.neg_has (sinPos_has (-y) (by linarith))
    push_cast at this; rwa [sin_neg, neg_neg] at this
  · have : y = 0 := by linarith [not_lt.1 (by assumption : ¬ 0 < y), not_lt.1 (by assumption : ¬ y < 0)]
    subst this; simpa using Box.exact_has 0

def cosRat (y : ℚ) : Box := if y = 0 then Box.exact 1 else ⟨down (cosSum y 16), up (cosSum y 17)⟩

theorem cosRat_has (y : ℚ) : (cosRat y).has (cos y) := by
  unfold cosRat
  split
  · rename_i h; subst h; simpa using Box.exact_has 1
  · rename_i h
    have hy : (y : ℝ) ≠ 0 := by exact_mod_cast h
    have lo := Real.sum_lt_cos hy (n := 16) (by decide) (by norm_num)
    have hi := Real.cos_le_sum (y : ℝ) (n := 17) (by decide)
    rw [← cosSum_cast] at lo hi
    exact ⟨le_trans (by exact_mod_cast down_le _) lo.le, hi.trans (by exact_mod_cast le_up _)⟩

def piQ : ℚ := 3.14159265358979323846

theorem pi_near_piQ : |π - piQ| ≤ 1 / 10 ^ 20 := by
  have h1 := Real.pi_gt_d20
  have h2 := Real.pi_lt_d20
  rw [abs_le]; unfold piQ; push_cast; constructor <;> norm_num at h1 h2 ⊢ <;> linarith

/-- The turns to take off `θ` before its Taylor sums, and the error that leaves. -/
def turns (θ : ℚ) : ℤ := round (θ / (2 * piQ))
def reduced (θ : ℚ) : ℚ := down (θ - turns θ * (2 * piQ))
def reduceError (θ : ℚ) : ℚ := 2 * |(turns θ : ℚ)| / 10 ^ 20 + 1 / 2 ^ 64

theorem reduced_near (θ : ℚ) : |((θ : ℝ) - turns θ * (2 * π)) - reduced θ| ≤ reduceError θ := by
  have hp := pi_near_piQ
  have hd := down_le (θ - turns θ * (2 * piQ))
  have hd2 : θ - turns θ * (2 * piQ) - down (θ - turns θ * (2 * piQ)) ≤ 1 / 2 ^ 64 := by
    have key := Int.lt_floor_add_one ((θ - turns θ * (2 * piQ)) * 2 ^ 64)
    have a : θ - turns θ * (2 * piQ) < (⌊(θ - turns θ * (2 * piQ)) * 2 ^ 64⌋ + 1) / 2 ^ 64 := by
      rw [lt_div_iff₀ (by positivity)]; exact key
    have b : ((⌊(θ - turns θ * (2 * piQ)) * 2 ^ 64⌋ : ℚ) + 1) / 2 ^ 64 =
        down (θ - turns θ * (2 * piQ)) + 1 / 2 ^ 64 := by unfold down; ring
    linarith
  unfold reduceError reduced
  have e1 : |((θ : ℝ) - turns θ * (2 * π)) - ((θ - turns θ * (2 * piQ) : ℚ) : ℝ)| ≤
      2 * |((turns θ : ℚ) : ℝ)| / 10 ^ 20 := by
    push_cast
    rw [show (θ : ℝ) - turns θ * (2 * π) - (θ - turns θ * (2 * piQ)) = -(2 * turns θ) * (π - piQ) by ring,
      abs_mul, abs_neg, abs_mul, abs_two]
    have := mul_le_mul_of_nonneg_left hp (by positivity : (0 : ℝ) ≤ 2 * |(turns θ : ℝ)|)
    calc 2 * |(turns θ : ℝ)| * |π - piQ| ≤ 2 * |(turns θ : ℝ)| * (1 / 10 ^ 20) := this
      _ = _ := by ring
  have e2 : |((θ - turns θ * (2 * piQ) : ℚ) : ℝ) - ((down (θ - turns θ * (2 * piQ)) : ℚ) : ℝ)| ≤ 1 / 2 ^ 64 := by
    rw [abs_le]; constructor
    · have : ((down (θ - turns θ * (2 * piQ)) : ℚ) : ℝ) ≤ ((θ - turns θ * (2 * piQ) : ℚ) : ℝ) := by
        exact_mod_cast hd
      have : (0 : ℝ) ≤ 1 / 2 ^ 64 := by positivity
      linarith
    · have := (Rat.cast_le (K := ℝ)).2 hd2
      push_cast at this ⊢; linarith
  calc _ ≤ |((θ : ℝ) - turns θ * (2 * π)) - ((θ - turns θ * (2 * piQ) : ℚ) : ℝ)| +
        |((θ - turns θ * (2 * piQ) : ℚ) : ℝ) - ((down (θ - turns θ * (2 * piQ)) : ℚ) : ℝ)| := abs_sub_le _ _ _
    _ ≤ _ := by push_cast at e1 e2 ⊢; linarith

def sinBox (θ : ℚ) : Box := (sinRat (reduced θ)).widen (reduceError θ)
def cosBox (θ : ℚ) : Box := (cosRat (reduced θ)).widen (reduceError θ)

theorem sinBox_has (θ : ℚ) : (sinBox θ).has (sin θ) := by
  refine Box.widen_has _ (sinRat_has _) ?_
  rw [← sin_sub_int_mul_two_pi (θ : ℝ) (turns θ)]
  exact (abs_sin_sub_sin_le _ _).trans (reduced_near θ)

theorem cosBox_has (θ : ℚ) : (cosBox θ).has (cos θ) := by
  refine Box.widen_has _ (cosRat_has _) ?_
  rw [← cos_sub_int_mul_two_pi (θ : ℝ) (turns θ)]
  exact (abs_cos_sub_cos_le _ _).trans (reduced_near θ)

/-- Boxes around `Roots.solution`'s x and dx, by the same formulas. -/
def Roots.box (s : Roots) (d v t : ℚ) : Box × Box :=
  let c := s.coeffs d v
  match s with
  | .over r₁ r₂ =>
    let e₁ := expBox (r₁ * t)
    let e₂ := expBox (r₂ * t)
    (((Box.exact c.1).mul e₁).add ((Box.exact c.2).mul e₂),
      ((Box.exact (c.1 * r₁)).mul e₁).add ((Box.exact (c.2 * r₂)).mul e₂))
  | .critical r =>
    let e := expBox (r * t)
    ((Box.exact (c.1 + c.2 * t)).mul e,
      ((Box.exact (r * (c.1 + c.2 * t))).mul e).add ((Box.exact c.2).mul e))
  | .under w r =>
    let e := expBox (r * t)
    let co := cosBox (w * t)
    let si := sinBox (w * t)
    (e.mul (((Box.exact c.1).mul co).add ((Box.exact c.2).mul si)),
      (e.mul (((Box.exact (c.2 * w)).mul co).add ((Box.exact (c.1 * w)).mul si).neg)).add
        ((Box.exact r).mul (e.mul (((Box.exact c.2).mul si).add ((Box.exact c.1).mul co)))))

theorem Roots.box_has (s : Roots) (d v t : ℚ) :
    (s.box d v t).1.has (s.solution d v t).1 ∧ (s.box d v t).2.has (s.solution d v t).2 := by
  have ex := fun q : ℚ => Box.exact_has q
  rcases s with ⟨r₁, r₂⟩ | ⟨r⟩ | ⟨w, r⟩
  · have e₁ := expBox_has (r₁ * t)
    have e₂ := expBox_has (r₂ * t)
    push_cast at e₁ e₂
    simp only [Roots.box, Roots.solution]
    constructor
    · have := Box.add_has (Box.mul_has (ex ((Roots.over r₁ r₂).coeffs d v).1) e₁)
        (Box.mul_has (ex ((Roots.over r₁ r₂).coeffs d v).2) e₂)
      exact this
    · have := Box.add_has (Box.mul_has (ex (((Roots.over r₁ r₂).coeffs d v).1 * r₁)) e₁)
        (Box.mul_has (ex (((Roots.over r₁ r₂).coeffs d v).2 * r₂)) e₂)
      push_cast at this
      exact this
  · have e := expBox_has (r * t)
    push_cast at e
    simp only [Roots.box, Roots.solution]
    set c := (Roots.critical r).coeffs d v
    constructor
    · have := Box.mul_has (ex (c.1 + c.2 * t)) e
      push_cast at this
      exact this
    · have := Box.add_has (Box.mul_has (ex (r * (c.1 + c.2 * t))) e) (Box.mul_has (ex c.2) e)
      push_cast at this
      exact this
  · have e := expBox_has (r * t)
    have co := cosBox_has (w * t)
    have si := sinBox_has (w * t)
    push_cast at e co si
    simp only [Roots.box, Roots.solution]
    set c := (Roots.under w r).coeffs d v
    constructor
    · exact Box.mul_has e (Box.add_has (Box.mul_has (ex c.1) co) (Box.mul_has (ex c.2) si))
    · have := Box.add_has
        (Box.mul_has e (Box.add_has (Box.mul_has (ex (c.2 * w)) co) (Box.neg_has (Box.mul_has (ex (c.1 * w)) si))))
        (Box.mul_has (ex r) (Box.mul_has e (Box.add_has (Box.mul_has (ex c.2) si) (Box.mul_has (ex c.1) co))))
      push_cast at this
      convert this using 2; ring

def Roots.rates : Roots → ℚ
  | .over r₁ r₂ => |r₁| + |r₂|
  | .critical r => |r|
  | .under w r => |r| + |w|

/-- A hypothesis, not proved here: Flutter's double evaluation of `SpringSimulation.x` lies within
`2⁻⁴⁶ (|end| + |c₁| + |c₂| + |d|)` of the exact value of the same formula, and `dx` within
`2⁻⁴⁶ (|c₁| + |c₂| + |d|) (1 + rates)`. -/
def Roots.floatSlack (s : Roots) (d v stop : ℚ) : ℚ × ℚ :=
  let amp := |(s.coeffs d v).1| + |(s.coeffs d v).2| + |d|
  ((|stop| + amp) / 2 ^ 46, amp * (1 + s.rates) / 2 ^ 46)

end Repsilon.Motion
