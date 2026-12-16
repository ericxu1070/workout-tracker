import Mathlib.Analysis.Real.Pi.Bounds
import Mathlib.Analysis.Complex.ExponentialBounds
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Bounds
import Mathlib.Analysis.Calculus.Deriv.MeanValue
import RepsilonProofs.Motion.SpringModel

namespace Repsilon.Motion

open Real Finset

def Roots.regimeOf : Roots → ℚ → Prop
  | .over _ _, c => 0 < c
  | .critical _, c => c = 0
  | .under _ _, c => c < 0

theorem every_spring_runs_the_regime_its_cmk_picks :
    ∀ p ∈ springs, p.2.roots.regimeOf p.2.cmk := by
  norm_num [springs, Roots.regimeOf, highlight, follow, lift, swell, appear, zoom, pages, land,
    sheetSettle, magnify, bloom, collapse, swipe, scrollDefault]

theorem every_spring_damps_at_its_ratio_to_a_part_in_a_quadrillion :
    ∀ p ∈ springs, |p.2.damping ^ 2 - 4 * p.2.ratio ^ 2 * p.2.mass * p.2.stiffness| ≤
      1 / 10 ^ 15 * (4 * p.2.ratio ^ 2 * p.2.mass * p.2.stiffness) := by
  norm_num [springs, highlight, follow, lift, swell, appear, zoom, pages, land,
    sheetSettle, magnify, bloom, collapse, swipe, scrollDefault, abs_le]

def FlutterSpring.rootsMatch (s : FlutterSpring) : Prop :=
  match s.roots with
  | .over r₁ r₂ => |((r₂ - r₁) * s.mass) ^ 2 - s.cmk| ≤ 1 / 10 ^ 8 * s.cmk ∧
      |(r₁ + r₂) / 2 + s.damping / (2 * s.mass)| ≤ 1 / 10 ^ 15 * (s.damping / (2 * s.mass))
  | .critical r => r = -s.damping / (2 * s.mass)
  | .under w r => |w ^ 2 - -s.cmk / (4 * s.mass ^ 2)| ≤ 1 / 10 ^ 15 * (-s.cmk / (4 * s.mass ^ 2)) ∧
      r = -s.damping / (2 * s.mass)

theorem every_spring_has_the_roots_of_its_damping : ∀ p ∈ springs, p.2.rootsMatch := by
  norm_num [springs, FlutterSpring.rootsMatch, highlight, follow, lift, swell, appear, zoom, pages,
    land, sheetSettle, magnify, bloom, collapse, swipe, scrollDefault, abs_le]

noncomputable section

def criticalCurve (r d v t : ℝ) : ℝ × ℝ :=
  ((d + (v - r * d) * t) * exp (r * t),
    r * (d + (v - r * d) * t) * exp (r * t) + (v - r * d) * exp (r * t))

def overdampedCurve (r₁ r₂ d v t : ℝ) : ℝ × ℝ :=
  ((d - (v - r₁ * d) / (r₂ - r₁)) * exp (r₁ * t) + (v - r₁ * d) / (r₂ - r₁) * exp (r₂ * t),
    (d - (v - r₁ * d) / (r₂ - r₁)) * r₁ * exp (r₁ * t) +
      (v - r₁ * d) / (r₂ - r₁) * r₂ * exp (r₂ * t))

def underdampedCurve (w r d v t : ℝ) : ℝ × ℝ :=
  (exp (r * t) * (d * cos (w * t) + (v - r * d) / w * sin (w * t)),
    exp (r * t) * ((v - r * d) / w * w * cos (w * t) - d * w * sin (w * t)) +
      r * exp (r * t) * ((v - r * d) / w * sin (w * t) + d * cos (w * t)))

def Roots.solutionR : Roots → ℝ → ℝ → ℝ → ℝ × ℝ
  | .over r₁ r₂, d, v, t => overdampedCurve r₁ r₂ d v t
  | .critical r, d, v, t => criticalCurve r d v t
  | .under w r, d, v, t => underdampedCurve w r d v t

theorem the_solution_is_the_real_solution_at_rational_inputs (s : Roots) (d v : ℚ) (t : ℝ) :
    s.solution d v t = s.solutionR d v t := by
  cases s <;> simp [Roots.solution, Roots.solutionR, Roots.coeffs, criticalCurve, overdampedCurve,
    underdampedCurve]

theorem critical_restarts_where_it_left_off (r d v t₁ t₂ : ℝ) :
    criticalCurve r (criticalCurve r d v t₁).1 (criticalCurve r d v t₁).2 t₂ =
      criticalCurve r d v (t₁ + t₂) := by
  simp only [criticalCurve, mul_add, exp_add, Prod.mk.injEq]
  constructor <;> ring

theorem overdamped_restarts_where_it_left_off (r₁ r₂ d v t₁ t₂ : ℝ) (h : r₁ ≠ r₂) :
    overdampedCurve r₁ r₂ (overdampedCurve r₁ r₂ d v t₁).1 (overdampedCurve r₁ r₂ d v t₁).2 t₂ =
      overdampedCurve r₁ r₂ d v (t₁ + t₂) := by
  have : r₂ - r₁ ≠ 0 := sub_ne_zero.2 (Ne.symm h)
  simp only [overdampedCurve, mul_add, exp_add, Prod.mk.injEq]
  constructor <;> field_simp <;> ring

theorem underdamped_restarts_where_it_left_off (w r d v t₁ t₂ : ℝ) (h : w ≠ 0) :
    underdampedCurve w r (underdampedCurve w r d v t₁).1 (underdampedCurve w r d v t₁).2 t₂ =
      underdampedCurve w r d v (t₁ + t₂) := by
  simp only [underdampedCurve, mul_add, exp_add, cos_add, sin_add, Prod.mk.injEq]
  constructor <;> field_simp <;> ring

def Roots.Distinct : Roots → Prop
  | .over r₁ r₂ => r₁ ≠ r₂
  | .critical _ => True
  | .under w _ => w ≠ 0

theorem every_spring_has_distinct_roots : ∀ p ∈ springs, p.2.roots.Distinct := by
  norm_num [springs, Roots.Distinct, highlight, follow, lift, swell, appear, zoom, pages,
    land, sheetSettle, magnify, bloom, collapse, swipe, scrollDefault]

theorem a_spring_restarted_from_where_it_is_follows_one_curve (s : Roots) (h : s.Distinct)
    (d v t₁ t₂ : ℝ) :
    s.solutionR (s.solutionR d v t₁).1 (s.solutionR d v t₁).2 t₂ = s.solutionR d v (t₁ + t₂) := by
  rcases s with ⟨r₁, r₂⟩ | r | ⟨w, r⟩
  · exact overdamped_restarts_where_it_left_off _ _ _ _ _ _ (by exact_mod_cast (h : r₁ ≠ r₂))
  · exact critical_restarts_where_it_left_off _ _ _ _ _
  · exact underdamped_restarts_where_it_left_off _ _ _ _ _ _ (by exact_mod_cast (h : w ≠ 0))

theorem every_spring_restarted_each_frame_follows_one_curve (p : String × FlutterSpring)
    (hp : p ∈ springs) (d v t₁ t₂ : ℝ) :
    p.2.roots.solutionR (p.2.roots.solutionR d v t₁).1 (p.2.roots.solutionR d v t₁).2 t₂ =
      p.2.roots.solutionR d v (t₁ + t₂) :=
  a_spring_restarted_from_where_it_is_follows_one_curve _ (every_spring_has_distinct_roots p hp) _ _ _ _

theorem a_critical_spring_from_rest_has_a_closed_form (r d t : ℝ) :
    criticalCurve r d 0 t = (d * (1 - r * t) * exp (r * t), -(d * r ^ 2 * t * exp (r * t))) := by
  simp only [criticalCurve, Prod.mk.injEq]; constructor <;> ring

theorem an_overdamped_spring_from_rest_has_a_closed_form (r₁ r₂ d t : ℝ) (h : r₁ ≠ r₂) :
    overdampedCurve r₁ r₂ d 0 t = (d * (r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t)) / (r₂ - r₁),
      d * r₁ * r₂ * (exp (r₁ * t) - exp (r₂ * t)) / (r₂ - r₁)) := by
  have : r₂ - r₁ ≠ 0 := sub_ne_zero.2 (Ne.symm h)
  simp only [overdampedCurve, Prod.mk.injEq]; constructor <;> field_simp <;> ring

theorem a_critical_spring_from_rest_never_crosses_its_end (r d t : ℝ) (hr : r ≤ 0) (ht : 0 ≤ t) :
    0 ≤ d * (criticalCurve r d 0 t).1 := by
  rw [a_critical_spring_from_rest_has_a_closed_form]
  have : 0 ≤ 1 - r * t := by nlinarith
  have := exp_pos (r * t)
  have : d * (d * (1 - r * t) * exp (r * t)) = d ^ 2 * ((1 - r * t) * exp (r * t)) := by ring
  rw [this]; positivity

theorem an_overdamped_spring_from_rest_never_crosses_its_end (r₁ r₂ d t : ℝ) (h₁ : r₁ < r₂)
    (h₂ : r₂ ≤ 0) (ht : 0 ≤ t) : 0 ≤ d * (overdampedCurve r₁ r₂ d 0 t).1 := by
  rw [an_overdamped_spring_from_rest_has_a_closed_form _ _ _ _ h₁.ne]
  have e : exp (r₁ * t) ≤ exp (r₂ * t) := exp_le_exp.2 (by nlinarith)
  have := exp_pos (r₁ * t)
  have : 0 ≤ r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t) := by nlinarith
  have : d * (d * (r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t)) / (r₂ - r₁)) =
    d ^ 2 * ((r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t)) / (r₂ - r₁)) := by ring
  rw [this]; have := sub_pos.2 h₁; positivity

def Roots.NoOvershoot : Roots → Prop
  | .over r₁ r₂ => r₁ < r₂ ∧ r₂ ≤ 0
  | .critical r => r ≤ 0
  | .under _ _ => False

theorem a_spring_with_real_roots_from_rest_never_crosses_its_end (s : FlutterSpring)
    (h : s.roots.NoOvershoot) (start stop : ℚ) (t : ℝ) (ht : 0 ≤ t) :
    0 ≤ ((start - stop : ℚ) : ℝ) * (s.x start stop 0 t - stop) := by
  rw [FlutterSpring.x, add_sub_cancel_left, the_solution_is_the_real_solution_at_rational_inputs]
  rcases hs : s.roots with ⟨r₁, r₂⟩ | r | ⟨w, r⟩ <;> rw [hs] at h <;>
    simp only [Roots.NoOvershoot] at h
  · exact an_overdamped_spring_from_rest_never_crosses_its_end _ _ _ _ (by exact_mod_cast h.1)
      (by exact_mod_cast h.2) ht
  · exact a_critical_spring_from_rest_never_crosses_its_end _ _ _ (by exact_mod_cast (h : r ≤ 0)) ht

def noOvershootSprings : List (String × FlutterSpring) :=
  [("highlight", highlight), ("lift", lift), ("swell", swell), ("appear", appear), ("zoom", zoom),
    ("sheetSettle", sheetSettle), ("collapse", collapse), ("swipe", swipe),
    ("scrollDefault", scrollDefault)]

theorem nine_springs_from_rest_never_overshoot : ∀ p ∈ noOvershootSprings,
    ∀ start stop : ℚ, ∀ t : ℝ, 0 ≤ t →
      0 ≤ ((start - stop : ℚ) : ℝ) * (p.2.x start stop 0 t - stop) := by
  intro p hp
  apply a_spring_with_real_roots_from_rest_never_crosses_its_end
  revert p
  norm_num [noOvershootSprings, Roots.NoOvershoot, highlight, lift, swell, appear, zoom,
    sheetSettle, collapse, swipe, scrollDefault]

theorem a_damped_wave_falls_over_its_first_half_turn (a : ℝ) :
    AntitoneOn (fun θ => exp (-a * θ) * (cos θ + a * sin θ)) (Set.Icc 0 π) := by
  have hd : ∀ θ, HasDerivAt (fun θ => exp (-a * θ) * (cos θ + a * sin θ))
      (-(1 + a ^ 2) * exp (-a * θ) * sin θ) θ := by
    intro θ
    have h1 : HasDerivAt (fun θ => exp (-a * θ)) (exp (-a * θ) * (-a)) θ := by
      simpa using ((hasDerivAt_id θ).const_mul (-a)).exp
    have h2 : HasDerivAt (fun θ => cos θ + a * sin θ) (-sin θ + a * cos θ) θ :=
      (hasDerivAt_cos θ).add ((hasDerivAt_sin θ).const_mul a)
    convert h1.mul h2 using 1; ring
  apply antitoneOn_of_deriv_nonpos (convex_Icc 0 π)
  · exact Continuous.continuousOn (by fun_prop)
  · exact fun θ _ => (hd θ).differentiableAt.differentiableWithinAt
  · intro θ hθ
    rw [interior_Icc] at hθ
    rw [(hd θ).deriv]
    have := sin_pos_of_pos_of_lt_pi hθ.1 hθ.2
    have : 0 ≤ (1 + a ^ 2) * exp (-a * θ) * sin θ := by positivity
    linarith

theorem a_damped_wave_never_dips_below_its_first_trough (a θ : ℝ) (ha : 0 ≤ a) (hθ : 0 ≤ θ) :
    -exp (-a * π) ≤ exp (-a * θ) * (cos θ + a * sin θ) := by
  by_cases h : θ ≤ π
  · have := a_damped_wave_falls_over_its_first_half_turn a ⟨hθ, h⟩ ⟨pi_pos.le, le_rfl⟩ h
    simpa using this
  · replace h := not_le.1 h
    have hφ : 0 ≤ θ - π := by linarith
    have hc : cos θ = -cos (θ - π) := by rw [← cos_add_pi, sub_add_cancel]
    have hs : sin θ = -sin (θ - π) := by rw [← sin_add_pi, sub_add_cancel]
    have he : exp (-a * θ) = exp (-a * π) * exp (-(a * (θ - π))) := by rw [← exp_add]; ring_nf
    have h1 : cos (θ - π) + a * sin (θ - π) ≤ exp (a * (θ - π)) := by
      have := cos_le_one (θ - π)
      have := mul_le_mul_of_nonneg_left (sin_le hφ) ha
      have := add_one_le_exp (a * (θ - π))
      linarith
    have h2 : exp (-(a * (θ - π))) * exp (a * (θ - π)) = 1 := by rw [← exp_add]; simp
    have h3 := mul_le_mul_of_nonneg_left h1 (exp_pos (-(a * (θ - π)))).le
    rw [hc, hs, he]
    have := exp_pos (-a * π)
    nlinarith

theorem an_underdamped_spring_from_rest_has_a_closed_form (w r d t : ℝ) (hw : w ≠ 0) :
    (underdampedCurve w r d 0 t).1 =
      d * (exp (-(-r / w) * (w * t)) * (cos (w * t) + -r / w * sin (w * t))) := by
  simp only [underdampedCurve]
  rw [show -(-r / w) * (w * t) = r * t by field_simp]
  ring

theorem an_underdamped_spring_from_rest_overshoots_at_most_once_its_first_swing (w r d t : ℝ)
    (hw : 0 < w) (hr : r ≤ 0) (ht : 0 ≤ t) :
    -(d * (underdampedCurve w r d 0 t).1) ≤ d ^ 2 * exp (r * π / w) := by
  rw [an_underdamped_spring_from_rest_has_a_closed_form _ _ _ _ hw.ne']
  have ha : 0 ≤ -r / w := div_nonneg (by linarith) hw.le
  have := a_damped_wave_never_dips_below_its_first_trough _ _ ha (mul_nonneg hw.le ht)
  rw [show -(-r / w) * π = r * π / w by ring] at this
  nlinarith [sq_nonneg d]

theorem an_underdamped_spring_from_rest_reaches_its_first_swing_at_half_a_turn (w r d : ℝ)
    (hw : 0 < w) : (underdampedCurve w r d 0 (π / w)).1 = -(d * exp (r * π / w)) := by
  rw [an_underdamped_spring_from_rest_has_a_closed_form _ _ _ _ hw.ne', show w * (π / w) = π by field_simp]
  rw [show -(-r / w) * π = r * π / w by ring]
  simp

def Roots.Swings : Roots → Prop
  | .under w r => 0 < w ∧ r ≤ 0
  | _ => False

def Roots.swing : Roots → ℝ
  | .under w r => exp (r * π / w)
  | _ => 0

def Roots.halfTurn : Roots → ℝ
  | .under w _ => π / w
  | _ => 0

theorem a_swinging_spring_from_rest_overshoots_its_end_by_at_most_its_swing (s : FlutterSpring)
    (h : s.roots.Swings) (start stop : ℚ) (t : ℝ) (ht : 0 ≤ t) :
    -(((start - stop : ℚ) : ℝ) * (s.x start stop 0 t - stop)) ≤
      ((start - stop : ℚ) : ℝ) ^ 2 * s.roots.swing := by
  rw [FlutterSpring.x, add_sub_cancel_left, the_solution_is_the_real_solution_at_rational_inputs]
  rcases hs : s.roots with ⟨r₁, r₂⟩ | r | ⟨w, r⟩ <;> rw [hs] at h <;> simp only [Roots.Swings] at h
  exact an_underdamped_spring_from_rest_overshoots_at_most_once_its_first_swing _ _ _ _
    (by exact_mod_cast h.1) (by exact_mod_cast h.2) ht

theorem a_swinging_spring_from_rest_overshoots_its_end_by_its_swing_at_half_a_turn
    (s : FlutterSpring) (h : s.roots.Swings) (start stop : ℚ) :
    s.x start stop 0 s.roots.halfTurn - stop = -(((start - stop : ℚ) : ℝ) * s.roots.swing) := by
  rw [FlutterSpring.x, add_sub_cancel_left, the_solution_is_the_real_solution_at_rational_inputs]
  rcases hs : s.roots with ⟨r₁, r₂⟩ | r | ⟨w, r⟩ <;> rw [hs] at h <;> simp only [Roots.Swings] at h
  exact an_underdamped_spring_from_rest_reaches_its_first_swing_at_half_a_turn _ _ _
    (by exact_mod_cast h.1)

def swingingSprings : List (String × FlutterSpring) :=
  [("follow", follow), ("pages", pages), ("land", land), ("magnify", magnify), ("bloom", bloom)]

theorem five_springs_swing : ∀ p ∈ swingingSprings, p.2.roots.Swings := by
  norm_num [swingingSprings, Roots.Swings, follow, pages, land, magnify, bloom]

theorem exp_is_at_least_a_power_of_its_series (x : ℝ) (m n : ℕ) (hx : 0 ≤ x) (hm : 0 < m) :
    (∑ i ∈ range n, (x / m) ^ i / i.factorial) ^ m ≤ exp x := by
  have h := sum_le_exp_of_nonneg (div_nonneg hx (Nat.cast_nonneg m)) n
  have h0 : 0 ≤ ∑ i ∈ range n, (x / m) ^ i / i.factorial := sum_nonneg fun i _ => by positivity
  calc _ ≤ exp (x / m) ^ m := pow_le_pow_left₀ h0 h m
    _ = exp x := by rw [← exp_natCast_mul]; congr 1; field_simp

theorem exp_is_at_most_a_power_of_its_bounded_series (x : ℝ) (m n : ℕ) (hx : 0 ≤ x) (hm : 0 < m)
    (hn : 0 < n) (h1 : x / m ≤ 1) :
    exp x ≤ (∑ i ∈ range n, (x / m) ^ i / i.factorial +
      (x / m) ^ n * (n + 1) / (n.factorial * n)) ^ m := by
  have h := exp_bound' (div_nonneg hx (Nat.cast_nonneg m)) h1 hn
  calc exp x = exp (x / m) ^ m := by rw [← exp_natCast_mul]; congr 1; field_simp
    _ ≤ _ := pow_le_pow_left₀ (exp_pos _).le h m

theorem exp_neg_falls_below_the_inverse_power_of_its_series
    (u lo q : ℝ) (m n : ℕ) (hlo : lo ≤ u) (h0 : 0 ≤ lo) (hm : 0 < m)
    (hq : 0 < q) (h : 1 < q * (∑ i ∈ range n, (lo / m) ^ i / i.factorial) ^ m) : exp (-u) < q := by
  have e := exp_is_at_least_a_power_of_its_series lo m n h0 hm
  have e1 : exp (-u) ≤ exp (-lo) := exp_le_exp.2 (by linarith)
  have e2 : exp (-lo) * exp lo = 1 := by rw [← exp_add]; simp
  have := exp_pos (-lo)
  nlinarith [mul_le_mul_of_nonneg_left e hq.le]

theorem exp_neg_stays_above_the_inverse_power_of_its_bounded_series
    (u hi q : ℝ) (m n : ℕ) (hhi : u ≤ hi) (h0 : 0 ≤ hi) (hm : 0 < m)
    (hn : 0 < n) (h1 : hi / m ≤ 1) (hq : 0 ≤ q)
    (h : q * (∑ i ∈ range n, (hi / m) ^ i / i.factorial +
      (hi / m) ^ n * (n + 1) / (n.factorial * n)) ^ m < 1) :
    q < exp (-u) := by
  have e := exp_is_at_most_a_power_of_its_bounded_series hi m n h0 hm hn h1
  have e1 : exp (-hi) ≤ exp (-u) := exp_le_exp.2 (by linarith)
  have e2 : exp (-hi) * exp hi = 1 := by rw [← exp_add]; simp
  have := exp_pos (-hi)
  nlinarith [mul_le_mul_of_nonneg_left e hq]

theorem a_swing_lies_between_its_series_bounds (w r alo ahi qlo qhi : ℝ) (hlo : alo ≤ -r / w)
    (hhi : -r / w ≤ ahi) (h0 : 0 ≤ alo) {m n : ℕ} (hm : 0 < m) (hn : 0 < n)
    (h1 : ahi * 3.141593 / m ≤ 1) (hq : 0 < qlo)
    (hl : qlo * (∑ i ∈ range n, (ahi * 3.141593 / m) ^ i / i.factorial +
      (ahi * 3.141593 / m) ^ n * (n + 1) / (n.factorial * n)) ^ m < 1)
    (hu : 1 < qhi * (∑ i ∈ range n, (alo * 3.141592 / m) ^ i / i.factorial) ^ m) :
    qlo < exp (r * π / w) ∧ exp (r * π / w) < qhi := by
  have hu' : r * π / w = -(-r / w * π) := by ring
  have hp := pi_gt_d6
  have hp' := pi_lt_d6
  rw [hu']
  constructor
  · exact exp_neg_stays_above_the_inverse_power_of_its_bounded_series
      _ _ _ m n (by nlinarith) (by nlinarith) hm hn h1 hq.le hl
  · exact exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ m n (by nlinarith) (by positivity) hm (by
      by_contra hc; replace hc := not_lt.1 hc
      have : 0 ≤ (∑ i ∈ range n, (alo * 3.141592 / m) ^ i / i.factorial) ^ m :=
        pow_nonneg (sum_nonneg fun i _ => by positivity) m
      nlinarith) hu

theorem land_overshoots_by_about_nine_and_a_half_percent :
    0.0947 < land.roots.swing ∧ land.roots.swing < 0.0948 := by
  simp only [land, Roots.swing]
  apply a_swing_lies_between_its_series_bounds
      _ _ 0.75 0.75 _ _ (by norm_num) (by norm_num) (by norm_num)
    (m := 4) (n := 9) (by norm_num) (by norm_num) (by norm_num) (by norm_num) <;>
    norm_num [sum_range_succ, Nat.factorial]

theorem bloom_overshoots_by_about_eight_and_a_third_percent :
    0.0835 < bloom.roots.swing ∧ bloom.roots.swing < 0.0836 := by
  simp only [bloom, Roots.swing]
  apply a_swing_lies_between_its_series_bounds
      _ _ (7902097 / 10000000) (3951049 / 5000000) _ _ (by norm_num) (by norm_num)
    (by norm_num) (m := 4) (n := 9) (by norm_num) (by norm_num) (by norm_num) (by norm_num) <;>
    norm_num [sum_range_succ, Nat.factorial]

theorem follow_overshoots_by_about_four_and_a_half_percent :
    0.0459 < follow.roots.swing ∧ follow.roots.swing < 0.0460 := by
  simp only [follow, Roots.swing]
  apply a_swing_lies_between_its_series_bounds
      _ _ (245049 / 250000) (9801961 / 10000000) _ _ (by norm_num) (by norm_num)
    (by norm_num) (m := 4) (n := 10) (by norm_num) (by norm_num) (by norm_num) (by norm_num) <;>
    norm_num [sum_range_succ, Nat.factorial]

theorem magnify_overshoots_by_about_two_percent :
    0.0199 < magnify.roots.swing ∧ magnify.roots.swing < 0.0200 := by
  simp only [magnify, Roots.swing]
  apply a_swing_lies_between_its_series_bounds
      _ _ (6232227 / 5000000) (2492891 / 2000000) _ _ (by norm_num) (by norm_num)
    (by norm_num) (m := 4) (n := 10) (by norm_num) (by norm_num) (by norm_num) (by norm_num) <;>
    norm_num [sum_range_succ, Nat.factorial]

theorem pages_overshoots_by_about_a_seventh_of_a_percent :
    0.00152 < pages.roots.swing ∧ pages.roots.swing < 0.00153 := by
  simp only [pages, Roots.swing]
  apply a_swing_lies_between_its_series_bounds
      _ _ (2580927 / 1250000) (20647417 / 10000000) _ _ (by norm_num) (by norm_num)
    (by norm_num) (m := 8) (n := 10) (by norm_num) (by norm_num) (by norm_num) (by norm_num) <;>
    norm_num [sum_range_succ, Nat.factorial]

theorem an_underdamped_spring_stays_inside_its_envelope (w r d v t : ℝ) :
    (underdampedCurve w r d v t).1 ^ 2 ≤ exp (r * t) ^ 2 * (d ^ 2 + ((v - r * d) / w) ^ 2) := by
  simp only [underdampedCurve]
  have h := sin_sq_add_cos_sq (w * t)
  nlinarith [sq_nonneg (exp (r * t) * (d * sin (w * t) - (v - r * d) / w * cos (w * t)))]

theorem an_underdamped_spring_moves_inside_its_envelope (w r d v t : ℝ) :
    (underdampedCurve w r d v t).2 ^ 2 ≤
      exp (r * t) ^ 2 * (d ^ 2 + ((v - r * d) / w) ^ 2) * (r ^ 2 + w ^ 2) := by
  simp only [underdampedCurve]
  have h := sin_sq_add_cos_sq (w * t)
  set c := (v - r * d) / w
  nlinarith [sq_nonneg (exp (r * t) * ((c * w + r * d) * sin (w * t) -
    (r * c - d * w) * cos (w * t)))]

theorem one_add_times_decay_falls (u u' : ℝ) (hu : 0 ≤ u) (h : u ≤ u') :
    (1 + u') * exp (-u') ≤ (1 + u) * exp (-u) := by
  have e := add_one_le_exp (u' - u)
  have : exp (-u') * exp (u' - u) = exp (-u) := by rw [← exp_add]; ring_nf
  have hp := exp_pos (-u')
  nlinarith [mul_nonneg hu (sub_nonneg.2 h),
    mul_le_mul_of_nonneg_left e (by positivity : (0 : ℝ) ≤ (1 + u) * exp (-u'))]

theorem times_decay_falls_past_one (u u' : ℝ) (hu : 1 ≤ u) (h : u ≤ u') :
    u' * exp (-u') ≤ u * exp (-u) := by
  have e := add_one_le_exp (u' - u)
  have : exp (-u') * exp (u' - u) = exp (-u) := by rw [← exp_add]; ring_nf
  have hp := exp_pos (-u')
  nlinarith [mul_nonneg (sub_nonneg.2 hu) (sub_nonneg.2 h),
    mul_le_mul_of_nonneg_left e (by positivity : (0 : ℝ) ≤ u * exp (-u'))]

theorem settles_inside_a_critical_envelope (x dx : ℝ → ℝ) (ρ ρl ρh T tol q : ℝ) (hl : ρl ≤ ρ)
    (hρl : 0 < ρl) (hρh : 0 < ρh) (hT : 1 ≤ ρl * T)
    (hx : ∀ t, 0 ≤ t → |x t| ≤ (1 + ρ * t) * exp (-(ρ * t)))
    (hdx : ∀ t, 0 ≤ t → |dx t| ≤ ρh * (ρ * t * exp (-(ρ * t))))
    (hq : exp (-(ρl * T)) < q) (h1 : (1 + ρl * T) * q ≤ tol) (h2 : ρh * (ρl * T * q) ≤ tol) :
    ∀ t, T ≤ t → |x t| < tol ∧ |dx t| < tol := by
  intro t ht
  have hT0 : 0 < T := by nlinarith
  have hu : ρl * T ≤ ρ * t := mul_le_mul hl ht hT0.le (by linarith)
  have a := one_add_times_decay_falls _ _ (by linarith) hu
  have b := times_decay_falls_past_one _ _ hT hu
  have ht0 : 0 ≤ t := by linarith
  constructor
  · have := hx t ht0
    nlinarith
  · have := hdx t ht0
    have := mul_le_mul_of_nonneg_left b hρh.le
    have := mul_lt_mul_of_pos_left hq (by positivity : 0 < ρh * (ρl * T))
    nlinarith

theorem settles_inside_an_exponential_envelope (x dx : ℝ → ℝ) (ρ ρl T tol q A B : ℝ)
    (hl : ρl ≤ ρ) (hρl : 0 ≤ ρl) (hT : 0 ≤ T) (htol : 0 ≤ tol)
    (hx : ∀ t, 0 ≤ t → x t ^ 2 ≤ exp (-(ρ * t)) ^ 2 * A)
    (hdx : ∀ t, 0 ≤ t → dx t ^ 2 ≤ exp (-(ρ * t)) ^ 2 * B)
    (hq : exp (-(ρl * T)) < q) (hA : 0 ≤ A) (hB : 0 ≤ B) (h1 : A * q ^ 2 < tol ^ 2)
    (h2 : B * q ^ 2 < tol ^ 2) :
    ∀ t, T ≤ t → |x t| < tol ∧ |dx t| < tol := by
  intro t ht
  have ht0 : 0 ≤ t := by linarith
  have e : exp (-(ρ * t)) ≤ exp (-(ρl * T)) := exp_le_exp.2 (by nlinarith)
  have e2 : exp (-(ρ * t)) ^ 2 ≤ q ^ 2 := pow_le_pow_left₀ (exp_pos _).le (by linarith) 2
  constructor
  · exact abs_lt_of_sq_lt_sq (by nlinarith [hx t ht0, mul_le_mul_of_nonneg_right e2 hA]) htol
  · exact abs_lt_of_sq_lt_sq (by nlinarith [hdx t ht0, mul_le_mul_of_nonneg_right e2 hB]) htol

theorem a_critical_unit_step_stays_inside_its_envelope (r t : ℝ) (hr : r ≤ 0) (ht : 0 ≤ t) :
    |(criticalCurve r (-1) 0 t).1| ≤ (1 + -r * t) * exp (-(-r * t)) ∧
      |(criticalCurve r (-1) 0 t).2| ≤ -r * (-r * t * exp (-(-r * t))) := by
  rw [a_critical_spring_from_rest_has_a_closed_form]; simp only [neg_mul, neg_neg]
  have hE := exp_pos (r * t)
  have h1 : 0 ≤ 1 - r * t := by nlinarith
  constructor
  · rw [abs_le]; constructor <;> nlinarith
  · rw [abs_le]; constructor <;> nlinarith [mul_nonneg (mul_nonneg (sq_nonneg r) ht) hE.le]

theorem the_slower_rate_bounds_an_exponential_gap (r₁ r₂ t : ℝ) (h : r₁ < r₂) (ht : 0 ≤ t) :
    0 ≤ exp (r₂ * t) - exp (r₁ * t) ∧ exp (r₂ * t) - exp (r₁ * t) ≤ (r₂ - r₁) * t * exp (r₂ * t) ∧
      exp (r₂ * t) - exp (r₁ * t) ≤ exp (r₂ * t) := by
  have e1 : exp (r₁ * t) = exp (r₂ * t) * exp (-((r₂ - r₁) * t)) := by rw [← exp_add]; ring_nf
  have e2 := add_one_le_exp (-((r₂ - r₁) * t))
  have := exp_pos (r₂ * t)
  have := exp_pos (-((r₂ - r₁) * t))
  have e3 : exp (-((r₂ - r₁) * t)) ≤ 1 := exp_le_one_iff.2 (by nlinarith)
  rw [e1]
  refine ⟨by nlinarith, by nlinarith, by nlinarith⟩

theorem an_overdamped_unit_step_stays_inside_the_slower_critical_envelope (r₁ r₂ t : ℝ)
    (h : r₁ < r₂) (h₂ : r₂ ≤ 0) (ht : 0 ≤ t) :
    |(overdampedCurve r₁ r₂ (-1) 0 t).1| ≤ (1 + -r₂ * t) * exp (-(-r₂ * t)) ∧
      |(overdampedCurve r₁ r₂ (-1) 0 t).2| ≤ -r₁ * (-r₂ * t * exp (-(-r₂ * t))) := by
  rw [an_overdamped_spring_from_rest_has_a_closed_form _ _ _ _ h.ne]; simp only [neg_mul (r₂) t, neg_neg]
  obtain ⟨g0, g1, -⟩ := the_slower_rate_bounds_an_exponential_gap r₁ r₂ t h ht
  have hδ : 0 < r₂ - r₁ := by linarith
  have := exp_pos (r₂ * t)
  have k1 : -1 * (r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t)) / (r₂ - r₁) =
    -(exp (r₂ * t) + -r₂ * ((exp (r₂ * t) - exp (r₁ * t)) / (r₂ - r₁))) := by field_simp; ring
  have k2 : -1 * r₁ * r₂ * (exp (r₁ * t) - exp (r₂ * t)) / (r₂ - r₁) =
    r₁ * r₂ * ((exp (r₂ * t) - exp (r₁ * t)) / (r₂ - r₁)) := by field_simp; ring
  have q0 : 0 ≤ (exp (r₂ * t) - exp (r₁ * t)) / (r₂ - r₁) := div_nonneg g0 hδ.le
  have q1 : (exp (r₂ * t) - exp (r₁ * t)) / (r₂ - r₁) ≤ t * exp (r₂ * t) := by
    rw [div_le_iff₀ hδ]; linarith
  have hr : 0 ≤ -r₂ := by linarith
  have hr1 : 0 ≤ -r₁ := by linarith
  rw [k1, k2, abs_neg, abs_le, abs_le]
  constructor
  · constructor <;> nlinarith [mul_le_mul_of_nonneg_left q1 hr, mul_nonneg hr q0]
  · constructor <;> nlinarith [mul_le_mul_of_nonneg_left q1 (mul_nonneg hr1 hr),
      mul_nonneg (mul_nonneg hr1 hr) q0]

theorem an_overdamped_unit_step_stays_inside_its_slower_exponential (r₁ r₂ t : ℝ)
    (h : r₁ < r₂) (h₂ : r₂ ≤ 0) (ht : 0 ≤ t) :
    (overdampedCurve r₁ r₂ (-1) 0 t).1 ^ 2 ≤ exp (-(-r₂ * t)) ^ 2 * (1 + -r₂ / (r₂ - r₁)) ^ 2 ∧
      (overdampedCurve r₁ r₂ (-1) 0 t).2 ^ 2 ≤ exp (-(-r₂ * t)) ^ 2 * (r₁ * r₂ / (r₂ - r₁)) ^ 2 := by
  rw [an_overdamped_spring_from_rest_has_a_closed_form _ _ _ _ h.ne]; simp only [neg_mul (r₂) t, neg_neg]
  obtain ⟨g0, -, g2⟩ := the_slower_rate_bounds_an_exponential_gap r₁ r₂ t h ht
  have hδ : 0 < r₂ - r₁ := by linarith
  have := exp_pos (r₂ * t)
  have k1 : -1 * (r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t)) / (r₂ - r₁) =
    -(exp (r₂ * t) + -r₂ / (r₂ - r₁) * (exp (r₂ * t) - exp (r₁ * t))) := by field_simp; ring
  have k2 : -1 * r₁ * r₂ * (exp (r₁ * t) - exp (r₂ * t)) / (r₂ - r₁) =
    r₁ * r₂ / (r₂ - r₁) * (exp (r₂ * t) - exp (r₁ * t)) := by field_simp; ring
  have a0 : 0 ≤ -r₂ / (r₂ - r₁) := div_nonneg (by linarith) hδ.le
  have b0 : 0 ≤ r₁ * r₂ / (r₂ - r₁) := div_nonneg (by nlinarith) hδ.le
  rw [k1, k2, neg_sq, ← mul_pow, ← mul_pow]
  constructor
  · apply sq_le_sq' <;> nlinarith [mul_le_mul_of_nonneg_left g2 a0, mul_nonneg a0 g0]
  · apply sq_le_sq' <;> nlinarith [mul_le_mul_of_nonneg_left g2 b0, mul_nonneg b0 g0]

theorem an_underdamped_unit_step_stays_inside_its_envelope (w r t : ℝ) :
    (underdampedCurve w r (-1) 0 t).1 ^ 2 ≤ exp (-(-r * t)) ^ 2 * (1 + (r / w) ^ 2) ∧
      (underdampedCurve w r (-1) 0 t).2 ^ 2 ≤
        exp (-(-r * t)) ^ 2 * ((1 + (r / w) ^ 2) * (r ^ 2 + w ^ 2)) := by
  have a := an_underdamped_spring_stays_inside_its_envelope w r (-1) 0 t
  have b := an_underdamped_spring_moves_inside_its_envelope w r (-1) 0 t
  rw [neg_mul, neg_neg]
  have e : ((0 - r * -1) / w) ^ 2 = (r / w) ^ 2 := by ring
  rw [e] at a b
  norm_num at a b ⊢
  exact ⟨a, by linarith⟩

theorem the_unit_step_starts_one_below (s : Roots) (t : ℝ) :
    s.solution (0 - 1) 0 t = s.solutionR (-1) 0 t := by
  rw [the_solution_is_the_real_solution_at_rational_inputs]; norm_num

theorem a_critical_spring_settles (s : FlutterSpring) (r : ℚ) (hs : s.roots = .critical r) (tol : ℚ)
    (ρl ρh T q : ℝ) (hl : ρl ≤ -(r : ℝ)) (hh : -(r : ℝ) ≤ ρh) (hρl : 0 < ρl) (hT : 1 ≤ ρl * T)
    (hq : exp (-(ρl * T)) < q) (h1 : (1 + ρl * T) * q ≤ tol) (h2 : ρh * (ρl * T * q) ≤ tol) :
    ∀ t, T ≤ t → s.isDone tol tol 0 1 0 t := by
  intro t ht
  have hr : (r : ℝ) ≤ 0 := by linarith
  unfold FlutterSpring.isDone
  rw [hs, the_unit_step_starts_one_below]
  refine settles_inside_a_critical_envelope (fun t => (criticalCurve r (-1) 0 t).1)
    (fun t => (criticalCurve r (-1) 0 t).2) (-r) ρl ρh T tol q hl hρl (by linarith) hT
    (fun t ht => (a_critical_unit_step_stays_inside_its_envelope r t hr ht).1) (fun t ht => ?_)
    hq h1 h2 t ht
  refine (a_critical_unit_step_stays_inside_its_envelope r t hr ht).2.trans ?_
  have := exp_pos (-(-r * t))
  exact mul_le_mul_of_nonneg_right hh (by have : 0 ≤ -(r : ℝ) * t := by nlinarith
                                          positivity)

theorem a_near_critical_overdamped_spring_settles (s : FlutterSpring) (r₁ r₂ : ℚ)
    (hs : s.roots = .over r₁ r₂) (h₁ : r₁ < r₂) (h₂ : r₂ ≤ 0) (tol : ℚ)
    (ρl ρh T q : ℝ) (hl : ρl ≤ -(r₂ : ℝ)) (hh : -(r₁ : ℝ) ≤ ρh) (hρl : 0 < ρl) (hT : 1 ≤ ρl * T)
    (hq : exp (-(ρl * T)) < q) (h1 : (1 + ρl * T) * q ≤ tol) (h2 : ρh * (ρl * T * q) ≤ tol) :
    ∀ t, T ≤ t → s.isDone tol tol 0 1 0 t := by
  intro t ht
  have h₁' : (r₁ : ℝ) < r₂ := by exact_mod_cast h₁
  have h₂' : (r₂ : ℝ) ≤ 0 := by exact_mod_cast h₂
  unfold FlutterSpring.isDone
  rw [hs, the_unit_step_starts_one_below]
  refine settles_inside_a_critical_envelope (fun t => (overdampedCurve r₁ r₂ (-1) 0 t).1)
    (fun t => (overdampedCurve r₁ r₂ (-1) 0 t).2) (-r₂) ρl ρh T tol q hl hρl (by linarith) hT
    (fun t ht => (an_overdamped_unit_step_stays_inside_the_slower_critical_envelope r₁ r₂ t h₁' h₂' ht).1)
    (fun t ht => ?_) hq h1 h2 t ht
  refine (an_overdamped_unit_step_stays_inside_the_slower_critical_envelope r₁ r₂ t h₁' h₂' ht).2.trans ?_
  have := exp_pos (-(-r₂ * t))
  exact mul_le_mul_of_nonneg_right hh (by have : 0 ≤ -(r₂ : ℝ) * t := by nlinarith
                                          positivity)

theorem a_wide_overdamped_spring_settles (s : FlutterSpring) (r₁ r₂ : ℚ)
    (hs : s.roots = .over r₁ r₂) (h₁ : r₁ < r₂) (h₂ : r₂ ≤ 0) (tol : ℚ) (ρl T q A B : ℝ)
    (hl : ρl ≤ -(r₂ : ℝ)) (hρl : 0 ≤ ρl) (hT : 0 ≤ T) (htol : 0 ≤ tol)
    (hA : (1 + -(r₂ : ℝ) / (r₂ - r₁)) ^ 2 ≤ A) (hB : ((r₁ : ℝ) * r₂ / (r₂ - r₁)) ^ 2 ≤ B)
    (hq : exp (-(ρl * T)) < q) (h1 : A * q ^ 2 < tol ^ 2) (h2 : B * q ^ 2 < tol ^ 2) :
    ∀ t, T ≤ t → s.isDone tol tol 0 1 0 t := by
  intro t ht
  have h₁' : (r₁ : ℝ) < r₂ := by exact_mod_cast h₁
  have h₂' : (r₂ : ℝ) ≤ 0 := by exact_mod_cast h₂
  unfold FlutterSpring.isDone
  rw [hs, the_unit_step_starts_one_below]
  refine settles_inside_an_exponential_envelope (fun t => (overdampedCurve r₁ r₂ (-1) 0 t).1)
    (fun t => (overdampedCurve r₁ r₂ (-1) 0 t).2) (-r₂) ρl T tol q A B hl hρl hT (by exact_mod_cast htol)
    (fun t ht => ?_) (fun t ht => ?_) hq ((sq_nonneg _).trans hA) ((sq_nonneg _).trans hB)
    h1 h2 t ht
  · exact (an_overdamped_unit_step_stays_inside_its_slower_exponential r₁ r₂ t h₁' h₂' ht).1.trans
      (mul_le_mul_of_nonneg_left hA (sq_nonneg _))
  · exact (an_overdamped_unit_step_stays_inside_its_slower_exponential r₁ r₂ t h₁' h₂' ht).2.trans
      (mul_le_mul_of_nonneg_left hB (sq_nonneg _))

theorem an_underdamped_spring_settles (s : FlutterSpring) (w r : ℚ) (hs : s.roots = .under w r)
    (tol : ℚ) (ρl T q A B : ℝ) (hl : ρl ≤ -(r : ℝ)) (hρl : 0 ≤ ρl) (hT : 0 ≤ T) (htol : 0 ≤ tol)
    (hA : 1 + ((r : ℝ) / w) ^ 2 ≤ A) (hB : (1 + ((r : ℝ) / w) ^ 2) * ((r : ℝ) ^ 2 + (w : ℝ) ^ 2) ≤ B)
    (hq : exp (-(ρl * T)) < q) (h1 : A * q ^ 2 < tol ^ 2) (h2 : B * q ^ 2 < tol ^ 2) :
    ∀ t, T ≤ t → s.isDone tol tol 0 1 0 t := by
  intro t ht
  unfold FlutterSpring.isDone
  rw [hs, the_unit_step_starts_one_below]
  refine settles_inside_an_exponential_envelope (fun t => (underdampedCurve w r (-1) 0 t).1)
    (fun t => (underdampedCurve w r (-1) 0 t).2) (-r) ρl T tol q A B hl hρl hT (by exact_mod_cast htol)
    (fun t _ => ?_) (fun t _ => ?_) hq ((by positivity : (0 : ℝ) ≤ _).trans hA)
    ((by positivity : (0 : ℝ) ≤ _).trans hB) h1 h2 t ht
  · exact (an_underdamped_unit_step_stays_inside_its_envelope w r t).1.trans
      (mul_le_mul_of_nonneg_left hA (sq_nonneg _))
  · exact (an_underdamped_unit_step_stays_inside_its_envelope w r t).2.trans
      (mul_le_mul_of_nonneg_left hB (sq_nonneg _))

theorem highlight_settles_within_453_ms :
    ∀ t : ℝ, 453 / 1000 ≤ t → highlight.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_near_critical_overdamped_spring_settles highlight _ _ rfl (by norm_num) (by norm_num) _
    (282842709 / 10000000) (70710679 / 2500000) (453 / 1000) (1363 / 500000000) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num)
    (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num)
    (by norm_num)

theorem follow_settles_within_391_ms :
    ∀ t : ℝ, 391 / 1000 ≤ t → follow.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  an_underdamped_spring_settles follow _ _ rfl _ 28 (391 / 1000) (11 / 625000) (196079 / 100000)
    (627451 / 200) (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 16 7 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
    (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num) (by norm_num)

theorem lift_settles_within_622_ms :
    ∀ t : ℝ, 622 / 1000 ≤ t → lift.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_critical_spring_settles lift _ rfl _ 20 20 (622 / 1000) (1979 / 500000000) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num)
    (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num)
    (by norm_num)

theorem swell_settles_within_852_ms :
    ∀ t : ℝ, 852 / 1000 ≤ t → swell.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_near_critical_overdamped_spring_settles swell _ _ rfl (by norm_num) (by norm_num) _
    (70710677 / 5000000) (70710679 / 5000000) (852 / 1000) (117 / 20000000) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num)
    (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num)
    (by norm_num)

theorem appear_settles_within_340_ms :
    ∀ t : ℝ, 340 / 1000 ≤ t → appear.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_critical_spring_settles appear _ rfl _ (193649167 / 5000000) (77459667 / 2000000) (340 / 1000)
    (1911 / 1000000000) (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 16 8 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
    (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num) (by norm_num)

theorem zoom_settles_within_709_ms :
    ∀ t : ℝ, 709 / 1000 ≤ t → zoom.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_near_critical_overdamped_spring_settles zoom _ _ rfl (by norm_num) (by norm_num) _
    (86602539 / 5000000) (43301271 / 2500000) (709 / 1000) (4643 / 1000000000) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num)
    (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num)
    (by norm_num)

theorem pages_settles_within_327_ms :
    ∀ t : ℝ, 327 / 1000 ≤ t → pages.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  an_underdamped_spring_settles pages _ _ rfl _ (348568501 / 10000000) (327 / 1000) (561 / 50000000)
    (131579 / 25000) (7894737 / 1000) (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 7 le_rfl (by norm_num) (by norm_num)
    (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num) (by norm_num)

theorem land_settles_within_764_ms :
    ∀ t : ℝ, 764 / 1000 ≤ t → land.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  an_underdamped_spring_settles land _ _ rfl _ (67082039 / 5000000) (764 / 1000) (221 / 6250000)
    (25 / 16) (781251 / 1000) (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 16 7 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
    (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num) (by norm_num)

theorem sheet_settle_settles_within_622_ms :
    ∀ t : ℝ, 622 / 1000 ≤ t → sheetSettle.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_critical_spring_settles sheetSettle _ rfl _ 20 20 (622 / 1000) (1979 / 500000000) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num)
    (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num)
    (by norm_num)

theorem magnify_settles_within_591_ms :
    ∀ t : ℝ, 591 / 1000 ≤ t → magnify.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  an_underdamped_spring_settles magnify _ _ rfl _ (88933683 / 5000000) (591 / 1000)
    (2721 / 100000000) (255363 / 100000) (663943 / 500) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num)
    (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num)
    (by norm_num)

theorem bloom_settles_within_819_ms :
    ∀ t : ℝ, 819 / 1000 ≤ t → bloom.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  an_underdamped_spring_settles bloom _ _ rfl _ (62 / 5) (819 / 1000) (1943 / 50000000)
    (40611 / 25000) (649773 / 1000) (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num) (by norm_num)
    (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num) (by norm_num)

theorem collapse_settles_within_482_ms :
    ∀ t : ℝ, 482 / 1000 ≤ t → collapse.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_critical_spring_settles collapse _ rfl _ (264575131 / 10000000) (66143783 / 2500000)
    (482 / 1000) (181 / 62500000) (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 16 7 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
    (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num) (by norm_num)

theorem swipe_settles_within_622_ms :
    ∀ t : ℝ, 622 / 1000 ≤ t → swipe.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_critical_spring_settles swipe _ rfl _ 20 20 (622 / 1000) (1979 / 500000000) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (exp_neg_falls_below_the_inverse_power_of_its_series
      _ _ _ 16 8 le_rfl (by norm_num)
    (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num)
    (by norm_num)

theorem scroll_default_settles_within_1063_ms :
    ∀ t : ℝ, 1063 / 1000 ≤ t → scrollDefault.isDone (1 / 1000) (1 / 1000) 0 1 0 t :=
  a_wide_overdamped_spring_settles scrollDefault _ _ rfl (by norm_num) (by norm_num) _
    (22689021 / 2500000) (1063 / 1000) (323 / 5000000) (72267 / 25000) (29762 / 125) (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 16 7 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
    (by norm_num [sum_range_succ, Nat.factorial])) (by norm_num) (by norm_num)

def settleBoundMs : List (String × ℕ) :=
  [("highlight", 453), ("follow", 391), ("lift", 622), ("swell", 852), ("appear", 340),
    ("zoom", 709), ("pages", 327), ("land", 764), ("sheetSettle", 622), ("magnify", 591),
    ("bloom", 819), ("collapse", 482), ("swipe", 622), ("scrollDefault", 1063)]

theorem time_times_decay_is_at_most_the_inverse_rate (a t : ℝ) (ha : 0 < a) (ht : 0 ≤ t) :
    t * exp (-(a * t)) ≤ 1 / a ∧ t ^ 2 * exp (-(a * t)) ≤ 4 / a ^ 2 := by
  have e1 : exp (-(a * t)) * exp (a * t) = 1 := by rw [← exp_add]; simp
  have e2 : exp (a * t) = exp (a * t / 2) ^ 2 := by rw [← exp_natCast_mul]; ring_nf
  have h1 := add_one_le_exp (a * t)
  have h2 := add_one_le_exp (a * t / 2)
  have hE := exp_pos (-(a * t))
  have hat : 0 ≤ a * t := by positivity
  have h3 : (a * t / 2) ^ 2 ≤ exp (a * t) := by
    rw [e2]; exact pow_le_pow_left₀ (by positivity) (by linarith) 2
  constructor
  · rw [le_div_iff₀ ha]; nlinarith
  · rw [le_div_iff₀ (by positivity)]; nlinarith

theorem critical_curves_of_close_rates_stay_close (a b t : ℝ) (ha : 0 < a) (hab : a ≤ b)
    (ht : 0 ≤ t) : |(1 + a * t) * exp (-(a * t)) - (1 + b * t) * exp (-(b * t))| ≤ 5 * (b - a) / a := by
  obtain ⟨k1, k2⟩ := time_times_decay_is_at_most_the_inverse_rate a t ha ht
  have eb : exp (-(b * t)) = exp (-(a * t)) * exp (-((b - a) * t)) := by rw [← exp_add]; ring_nf
  have hE := exp_pos (-(a * t))
  have hF := exp_pos (-((b - a) * t))
  have f1 := add_one_le_exp (-((b - a) * t))
  have hba : 0 ≤ b - a := by linarith
  have f2 : exp (-((b - a) * t)) ≤ 1 := exp_le_one_iff.2 (by nlinarith)
  have g0 : 0 ≤ exp (-(a * t)) - exp (-(b * t)) := by rw [eb]; nlinarith
  have g1 : exp (-(a * t)) - exp (-(b * t)) ≤ (b - a) * t * exp (-(a * t)) := by rw [eb]; nlinarith
  have hd : (1 + a * t) * exp (-(a * t)) - (1 + b * t) * exp (-(b * t)) =
    (1 + a * t) * (exp (-(a * t)) - exp (-(b * t))) - (b - a) * (t * exp (-(b * t))) := by ring
  have up : (1 + a * t) * (exp (-(a * t)) - exp (-(b * t))) ≤ (b - a) * (1 / a + a * (4 / a ^ 2)) := by
    have := mul_le_mul_of_nonneg_left g1 (by positivity : (0 : ℝ) ≤ 1 + a * t)
    have : (1 + a * t) * ((b - a) * t * exp (-(a * t))) =
      (b - a) * (t * exp (-(a * t)) + a * (t ^ 2 * exp (-(a * t)))) := by ring
    have := mul_le_mul_of_nonneg_left (add_le_add k1 (mul_le_mul_of_nonneg_left k2 ha.le)) hba
    linarith
  have lo : (b - a) * (t * exp (-(b * t))) ≤ (b - a) * (1 / a) := by
    apply mul_le_mul_of_nonneg_left _ hba
    have : exp (-(b * t)) ≤ exp (-(a * t)) := by linarith
    nlinarith
  have e5 : (b - a) * (1 / a + a * (4 / a ^ 2)) = 5 * (b - a) / a := by field_simp; ring
  have e6 : 0 ≤ (b - a) * (1 / a) := by positivity
  have e7 : (b - a) * (1 / a) ≤ 5 * (b - a) / a := by
    rw [← e5]; nlinarith [mul_nonneg hba (by positivity : (0 : ℝ) ≤ a * (4 / a ^ 2))]
  rw [hd, abs_le]
  constructor <;> nlinarith [mul_nonneg (by positivity : (0 : ℝ) ≤ 1 + a * t) g0,
    mul_nonneg hba (mul_nonneg ht (exp_pos (-(b * t))).le)]

theorem an_overdamped_unit_step_trails_its_slower_critical_curve_closely (r₁ r₂ t : ℝ)
    (h : r₁ < r₂) (h₂ : r₂ < 0) (ht : 0 ≤ t) :
    |(overdampedCurve r₁ r₂ (-1) 0 t).1 + (1 + -r₂ * t) * exp (-(-r₂ * t))| ≤
      4 * (r₂ - r₁) / -r₂ := by
  rw [an_overdamped_spring_from_rest_has_a_closed_form _ _ _ _ h.ne]
  have hδ : 0 < r₂ - r₁ := by linarith
  set δ := r₂ - r₁
  set ρ := -r₂
  have hρ : 0 < ρ := by simp only [ρ]; linarith
  have e1 : exp (r₁ * t) = exp (-(ρ * t)) * exp (-(δ * t)) := by
    rw [← exp_add]; simp only [ρ, δ]; ring_nf
  have e2 : exp (r₂ * t) = exp (-(ρ * t)) := by simp only [ρ]; ring_nf
  have hk : (-1 * (r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t)) / δ, 0).1 + (1 + ρ * t) * exp (-(ρ * t)) =
      ρ * exp (-(ρ * t)) * (t - (1 - exp (-(δ * t))) / δ) := by
    simp only [e1, e2]
    rw [show r₁ = -ρ - δ by simp only [ρ, δ]; ring, show r₂ = -ρ by simp only [ρ]; ring]
    field_simp; ring
  have hk' : (-1 * (r₂ * exp (r₁ * t) - r₁ * exp (r₂ * t)) / (r₂ - r₁),
      -1 * r₁ * r₂ * (exp (r₁ * t) - exp (r₂ * t)) / (r₂ - r₁)).1 + (1 + -r₂ * t) * exp (-(-r₂ * t)) =
      ρ * exp (-(ρ * t)) * (t - (1 - exp (-(δ * t))) / δ) := hk
  rw [hk']
  have y0 : 0 ≤ δ * t := by positivity
  have f1 := add_one_le_exp (δ * t)
  have f2 : exp (-(δ * t)) * exp (δ * t) = 1 := by rw [← exp_add]; simp
  have hF := exp_pos (-(δ * t))
  have g0 : 0 ≤ t - (1 - exp (-(δ * t))) / δ := by
    rw [sub_nonneg, div_le_iff₀ hδ]; nlinarith [add_one_le_exp (-(δ * t))]
  have g1 : t - (1 - exp (-(δ * t))) / δ ≤ δ * t ^ 2 := by
    have : exp (-(δ * t)) * (1 + δ * t) ≤ 1 := by nlinarith
    rw [sub_le_iff_le_add, ← sub_le_iff_le_add', le_div_iff₀ hδ]
    nlinarith [mul_nonneg y0 (mul_nonneg y0 y0), mul_nonneg (mul_nonneg y0 y0) hF.le]
  obtain ⟨-, k2⟩ := time_times_decay_is_at_most_the_inverse_rate ρ t hρ ht
  have hE := exp_pos (-(ρ * t))
  rw [abs_of_nonneg (by positivity)]
  calc ρ * exp (-(ρ * t)) * (t - (1 - exp (-(δ * t))) / δ) ≤ ρ * exp (-(ρ * t)) * (δ * t ^ 2) :=
        mul_le_mul_of_nonneg_left g1 (by positivity)
    _ = ρ * δ * (t ^ 2 * exp (-(ρ * t))) := by ring
    _ ≤ ρ * δ * (4 / ρ ^ 2) := mul_le_mul_of_nonneg_left k2 (by positivity)
    _ = 4 * δ / ρ := by field_simp

theorem an_overdamped_unit_step_tracks_an_exact_critical_one (r₁ r₂ ρ c ε t : ℝ) (h : r₁ < r₂)
    (h₂ : r₂ < 0) (hc : 0 < c) (hcρ : c ≤ ρ) (hc₂ : c ≤ -r₂) (hε : |-r₂ - ρ| ≤ ε) (ht : 0 ≤ t) :
    |(overdampedCurve r₁ r₂ (-1) 0 t).1 - (criticalCurve (-ρ) (-1) 0 t).1| ≤
      4 * (r₂ - r₁) / -r₂ + 5 * ε / c := by
  have a := an_overdamped_unit_step_trails_its_slower_critical_curve_closely r₁ r₂ t h h₂ ht
  have hcrit : (criticalCurve (-ρ) (-1) 0 t).1 = -((1 + ρ * t) * exp (-(ρ * t))) := by
    simp only [criticalCurve]; ring_nf
  rw [hcrit]
  have b : |(1 + -r₂ * t) * exp (-(-r₂ * t)) - (1 + ρ * t) * exp (-(ρ * t))| ≤ 5 * ε / c := by
    rcases le_total ρ (-r₂) with hl | hl
    · have := critical_curves_of_close_rates_stay_close ρ (-r₂) t (by linarith) hl ht
      rw [abs_sub_comm] at this
      refine this.trans ?_
      rw [abs_of_nonneg (by linarith)] at hε
      rw [div_le_div_iff₀ (by linarith) hc]
      nlinarith
    · have := critical_curves_of_close_rates_stay_close (-r₂) ρ t (by linarith) hl ht
      refine this.trans ?_
      rw [abs_of_nonpos (by linarith)] at hε
      rw [div_le_div_iff₀ (by linarith) hc]
      nlinarith
  calc _ = |((overdampedCurve r₁ r₂ (-1) 0 t).1 + (1 + -r₂ * t) * exp (-(-r₂ * t))) -
        ((1 + -r₂ * t) * exp (-(-r₂ * t)) - (1 + ρ * t) * exp (-(ρ * t)))| := by ring_nf
    _ ≤ _ := (abs_sub _ _).trans (add_le_add a b)

theorem an_overdamped_spring_by_rounding_runs_as_its_exact_critical_spring (s : FlutterSpring)
    (r₁ r₂ : ℚ) (hs : s.roots = .over r₁ r₂) (h : r₁ < r₂) (h₂ : r₂ < 0) (k c ε D : ℝ) (hc : 0 < c)
    (hc₂ : c ≤ -(r₂ : ℝ)) (hlo : (r₂ : ℝ) ^ 2 ≤ k) (hhi : k ≤ (-(r₂ : ℝ) + ε) ^ 2)
    (hε : 0 ≤ ε) (hD : 4 * ((r₂ : ℝ) - r₁) / -(r₂ : ℝ) + 5 * ε / c ≤ D) (t : ℝ) (ht : 0 ≤ t) :
    |s.x 0 1 0 t - (1 + (criticalCurve (-√k) (-1) 0 t).1)| ≤ D := by
  rw [FlutterSpring.x, hs, the_unit_step_starts_one_below]
  have h₂' : (r₂ : ℝ) < 0 := by exact_mod_cast h₂
  have s1 : √k ≤ -(r₂ : ℝ) + ε := by
    rw [sqrt_le_left (by linarith)]; exact hhi
  have s2 : -(r₂ : ℝ) ≤ √k := (le_sqrt (by linarith) (by nlinarith)).2 (by nlinarith)
  have := an_overdamped_unit_step_tracks_an_exact_critical_one r₁ r₂ (√k) c ε t (by exact_mod_cast h)
    h₂' hc (by linarith) hc₂ (by rw [abs_le]; constructor <;> linarith) ht
  simp only [Roots.solutionR]
  push_cast
  calc _ = |(overdampedCurve r₁ r₂ (-1) 0 t).1 - (criticalCurve (-√k) (-1) 0 t).1| := by
        congr 1; ring
    _ ≤ _ := this.trans hD

theorem highlight_runs_within_a_millionth_of_an_exact_critical_spring (t : ℝ) (ht : 0 ≤ t) :
    |highlight.x 0 1 0 t - (1 + (criticalCurve (-√800) (-1) 0 t).1)| ≤ 1 / 10 ^ 6 :=
  an_overdamped_spring_by_rounding_runs_as_its_exact_critical_spring highlight _ _ rfl (by norm_num)
    (by norm_num) 800 28 (1 / 10 ^ 6) _ (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (by norm_num) t ht

theorem swell_runs_within_a_millionth_of_an_exact_critical_spring (t : ℝ) (ht : 0 ≤ t) :
    |swell.x 0 1 0 t - (1 + (criticalCurve (-√200) (-1) 0 t).1)| ≤ 1 / 10 ^ 6 :=
  an_overdamped_spring_by_rounding_runs_as_its_exact_critical_spring swell _ _ rfl (by norm_num)
    (by norm_num) 200 14 (1 / 10 ^ 6) _ (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (by norm_num) t ht

theorem zoom_runs_within_a_millionth_of_an_exact_critical_spring (t : ℝ) (ht : 0 ≤ t) :
    |zoom.x 0 1 0 t - (1 + (criticalCurve (-√300) (-1) 0 t).1)| ≤ 1 / 10 ^ 6 :=
  an_overdamped_spring_by_rounding_runs_as_its_exact_critical_spring zoom _ _ rfl (by norm_num)
    (by norm_num) 300 17 (1 / 10 ^ 6) _ (by norm_num) (by norm_num) (by norm_num) (by norm_num)
    (by norm_num) (by norm_num) t ht

def FlutterSpring.endJump (s : FlutterSpring) (T : ℝ) : ℝ := 1 - s.x 0 1 0 T

theorem an_underdamped_curve_jumps_at_its_end_by_at_most_its_envelope (s : FlutterSpring)
    (w r : ℚ) (hs : s.roots = .under w r) (T ρl q A e : ℝ) (hl : ρl ≤ -(r : ℝ)) (hT : 0 ≤ T)
    (hq : exp (-(ρl * T)) < q) (hA : 1 + ((r : ℝ) / w) ^ 2 ≤ A) (he : A * q ^ 2 ≤ e ^ 2)
    (he0 : 0 ≤ e) : |s.endJump T| ≤ e := by
  have hx : s.endJump T = -(underdampedCurve w r (-1) 0 T).1 := by
    rw [FlutterSpring.endJump, FlutterSpring.x, hs, the_unit_step_starts_one_below]
    simp only [Roots.solutionR]; push_cast; ring
  rw [hx, abs_neg]
  have a := (an_underdamped_unit_step_stays_inside_its_envelope w r T).1
  have e1 : exp (-(-(r : ℝ) * T)) ≤ exp (-(ρl * T)) := exp_le_exp.2 (by nlinarith)
  have e2 : exp (-(-(r : ℝ) * T)) ^ 2 ≤ q ^ 2 := pow_le_pow_left₀ (exp_pos _).le (by linarith) 2
  have hA0 : 0 ≤ 1 + ((r : ℝ) / w) ^ 2 := by positivity
  apply abs_le_of_sq_le_sq _ he0
  calc _ ≤ _ := a
    _ ≤ q ^ 2 * A := mul_le_mul e2 hA hA0 (sq_nonneg _)
    _ ≤ e ^ 2 := by linarith

theorem pages_spring_ends_its_curve_within_22_ten_thousandths_of_one :
    |pages.endJump (1 / 5)| ≤ 22 / 10000 :=
  an_underdamped_curve_jumps_at_its_end_by_at_most_its_envelope pages _ _ rfl (1 / 5) (348568501 / 10000000)
    (1173 / 1250000) (52632 / 10000) _ (by norm_num) (by norm_num)
    (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 8 8 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
      (by norm_num [sum_range_succ, Nat.factorial]))
    (by norm_num) (by norm_num) (by norm_num)

theorem land_spring_ends_its_curve_within_16_ten_thousandths_of_one :
    |land.endJump (1 / 2)| ≤ 16 / 10000 :=
  an_underdamped_curve_jumps_at_its_end_by_at_most_its_envelope land _ _ rfl (1 / 2) (67082039 / 5000000)
    (1221 / 1000000) (15626 / 10000) _ (by norm_num) (by norm_num)
    (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 8 8 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
      (by norm_num [sum_range_succ, Nat.factorial]))
    (by norm_num) (by norm_num) (by norm_num)

theorem follow_spring_ends_its_curve_within_8_hundred_thousandths_of_one :
    |follow.endJump (35 / 100)| ≤ 8 / 100000 :=
  an_underdamped_curve_jumps_at_its_end_by_at_most_its_envelope follow _ _ rfl (35 / 100) 28
    (2773 / 50000000) (19608 / 10000) _ (by norm_num) (by norm_num)
    (exp_neg_falls_below_the_inverse_power_of_its_series _ _ _ 16 7 le_rfl
      (by norm_num) (by norm_num) (by norm_num)
      (by norm_num [sum_range_succ, Nat.factorial]))
    (by norm_num) (by norm_num) (by norm_num)

theorem a_curve_past_half_a_turn_jumps_down_at_its_end (w r T q φlo φhi alo tol : ℝ)
    (hlo : φlo ≤ w * T - π) (hhi : w * T - π ≤ φhi) (h0 : 0 ≤ φlo) (h1 : φhi ≤ 1) (hw : 0 < w)
    (ha : alo ≤ -r / w) (ha0 : 0 ≤ alo) (hq : q < exp (r * T))
    (hL : 0 ≤ 1 - φhi ^ 2 / 2 + alo * (φlo - φlo ^ 3 / 6))
    (h : tol < q * (1 - φhi ^ 2 / 2 + alo * (φlo - φlo ^ 3 / 6))) :
    tol < (underdampedCurve w r (-1) 0 T).1 := by
  set φ := w * T - π
  have hθ : w * T = φ + π := by simp only [φ]; ring
  have hx : (underdampedCurve w r (-1) 0 T).1 = exp (r * T) * (cos φ + -r / w * sin φ) := by
    simp only [underdampedCurve]
    rw [hθ, cos_add_pi, sin_add_pi]
    field_simp; ring
  rw [hx]
  have c1 : 1 - φhi ^ 2 / 2 ≤ cos φ := by
    have := one_sub_sq_div_two_le_cos (x := φ)
    nlinarith
  have s1 : φlo - φlo ^ 3 / 6 ≤ sin φ := by
    rcases eq_or_lt_of_le (h0.trans hlo) with hz | hz
    · rw [← hz] at hlo ⊢
      have : φlo = 0 := by linarith
      subst this; simp
    · have := (sin_gt_sub_cube hz).le
      have hφ1 : φ ≤ 1 := hhi.trans h1
      have hq2 : 0 ≤ 1 - (φ ^ 2 + φ * φlo + φlo ^ 2) / 6 := by nlinarith
      nlinarith [mul_nonneg (sub_nonneg.2 hlo) hq2]
  have s0 : 0 ≤ sin φ := sin_nonneg_of_nonneg_of_le_pi (h0.trans hlo) (by linarith [pi_gt_three])
  have : alo * (φlo - φlo ^ 3 / 6) ≤ -r / w * sin φ := by
    have : φlo ≤ 1 := by linarith
    have hs0 : 0 ≤ φlo - φlo ^ 3 / 6 := by nlinarith [mul_nonneg h0 h0]
    exact mul_le_mul ha s1 hs0 (ha0.trans ha)
  have hE := exp_pos (r * T)
  have hL' : 1 - φhi ^ 2 / 2 + alo * (φlo - φlo ^ 3 / 6) ≤ cos φ + -r / w * sin φ := by linarith
  calc tol < q * (1 - φhi ^ 2 / 2 + alo * (φlo - φlo ^ 3 / 6)) := h
    _ ≤ exp (r * T) * (1 - φhi ^ 2 / 2 + alo * (φlo - φlo ^ 3 / 6)) :=
        mul_le_mul_of_nonneg_right hq.le hL
    _ ≤ _ := mul_le_mul_of_nonneg_left hL' hE.le

theorem pages_spring_is_more_than_a_thousandth_past_one_at_200_ms :
    pages.endJump (1 / 5) < -(1 / 1000) := by
  rw [FlutterSpring.endJump, FlutterSpring.x, pages, the_unit_step_starts_one_below]
  simp only [Roots.solutionR]
  push_cast
  have hp := pi_gt_d6
  have hp' := pi_lt_d6
  have key := a_curve_past_half_a_turn_jumps_down_at_its_end
    ((4751844517296975 / 281474976710656 : ℚ) : ℝ) ((-4905665537285211 / 140737488355328 : ℚ) : ℝ)
    (1 / 5) (9 / 10000) (16881943 / 5000000 - 3.141593) (168819431 / 50000000 - 3.141592)
    (2580927 / 1250000) (1 / 1000) (by norm_num; linarith) (by norm_num; linarith) (by norm_num)
    (by norm_num)
    (by norm_num) (by norm_num) (by norm_num) ?_ (by norm_num) (by norm_num)
  · push_cast at key
    linarith
  · have := exp_neg_stays_above_the_inverse_power_of_its_bounded_series
      (-((-4905665537285211 / 140737488355328 : ℚ) : ℝ) * (1 / 5))
      (174284251 / 25000000) (9 / 10000) 8 8 (by norm_num) (by norm_num) (by norm_num) (by norm_num)
      (by norm_num) (by norm_num) (by norm_num [sum_range_succ, Nat.factorial])
    rwa [neg_mul, neg_neg] at this

end

noncomputable def FlutterSpring.curve (s : FlutterSpring) (T u : ℝ) : ℝ := s.x 0 1 0 (u * T) / s.x 0 1 0 T

theorem a_spring_curve_ends_on_one (s : FlutterSpring) (T : ℝ) (h : |s.endJump T| < 1) :
    s.curve T 1 = 1 := by
  have : s.x 0 1 0 T ≠ 0 := fun h0 => by
    simp only [FlutterSpring.endJump, h0, sub_zero, abs_one, lt_self_iff_false] at h
  simp [FlutterSpring.curve, this]

theorem every_spring_curve_ends_on_one :
    pages.curve (1 / 5) 1 = 1 ∧ land.curve (1 / 2) 1 = 1 ∧ follow.curve (35 / 100) 1 = 1 := by
  refine ⟨a_spring_curve_ends_on_one _ _ ?_, a_spring_curve_ends_on_one _ _ ?_,
    a_spring_curve_ends_on_one _ _ ?_⟩
  · linarith [pages_spring_ends_its_curve_within_22_ten_thousandths_of_one]
  · linarith [land_spring_ends_its_curve_within_16_ten_thousandths_of_one]
  · linarith [follow_spring_ends_its_curve_within_8_hundred_thousandths_of_one]

end Repsilon.Motion
