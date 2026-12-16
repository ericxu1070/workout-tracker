import Mathlib.Analysis.Complex.Basic
import Mathlib.Tactic

namespace Repsilon.Motion

/-- One semi-implicit Euler substep of `springStep` (ui/thumb.dart): velocity first, then position. -/
def substep (k c target h : ℚ) (p : ℚ × ℚ) : ℚ × ℚ :=
  let nv := p.2 + (-k * (p.1 - target) - c * p.2) * h
  (p.1 + nv * h, nv)

/-- `springStep(x, v, to, dt, k, d)`: four substeps of `dt / 4`, with `c = 2 d √k` as Dart holds it. -/
def springStep (k c target dt : ℚ) (x v : ℚ) : ℚ × ℚ := (substep k c target (dt / 4))^[4] (x, v)

/-- The stiffness, the damping ratio and `2 * d * sqrt(k)` as the double `springStep` computes. -/
def thumbSprings : List (ℚ × ℚ × ℚ) :=
  [(800, 1, 124395540479019 / 2199023255552), (1600, 7 / 10, 56),
    (1500, 4 / 10, 4360591588697965 / 140737488355328), (1500, 1, 681342435734057 / 8796093022208)]

theorem a_substep_is_a_linear_map_of_the_offset (k c target h x v : ℚ) :
    substep k c target h (x, v) =
      (target + ((1 - h ^ 2 * k) * (x - target) + h * (1 - h * c) * v),
        -(h * k) * (x - target) + (1 - h * c) * v) := by
  simp only [substep, Prod.mk.injEq]; constructor <;> ring

theorem a_substep_holds_still_at_its_target (k c target h : ℚ) :
    substep k c target h (target, 0) = (target, 0) := by
  simp [substep]

theorem a_substep_has_trace_and_determinant (k c h : ℚ) :
    (1 - h ^ 2 * k) + (1 - h * c) = 2 - h * c - h ^ 2 * k ∧
      (1 - h ^ 2 * k) * (1 - h * c) - h * (1 - h * c) * -(h * k) = 1 - h * c := by
  constructor <;> ring

theorem a_root_of_a_jury_stable_quadratic_lies_in_the_unit_disc (T D : ℝ) (h1 : 0 < 1 - T + D)
    (h2 : 0 < 1 + T + D) (h3 : D < 1) (z : ℂ) (hz : z ^ 2 - T * z + D = 0) : ‖z‖ < 1 := by
  have hre := congrArg Complex.re hz
  have him := congrArg Complex.im hz
  simp only [sq, Complex.sub_re, Complex.add_re, Complex.mul_re, Complex.ofReal_re,
    Complex.ofReal_im, Complex.sub_im, Complex.add_im, Complex.mul_im, Complex.zero_re,
    Complex.zero_im] at hre him
  have hn : ‖z‖ ^ 2 = z.re ^ 2 + z.im ^ 2 := by
    rw [Complex.sq_norm, Complex.normSq_apply]; ring
  have : ‖z‖ ^ 2 < 1 := by
    rw [hn]
    have hb : z.im * (2 * z.re - T) = 0 := by linarith
    rcases mul_eq_zero.1 hb with hb | hb
    · rw [hb] at hre ⊢
      have hlo : -1 < z.re := by
        by_contra h; push Not at h
        nlinarith [mul_nonneg (by linarith : (0 : ℝ) ≤ -1 - z.re) (by linarith : (0 : ℝ) ≤ -1 - z.re)]
      have hhi : z.re < 1 := by
        by_contra h; push Not at h
        nlinarith [mul_nonneg (by linarith : (0 : ℝ) ≤ z.re - 1) (by linarith : (0 : ℝ) ≤ z.re - 1)]
      nlinarith
    · have : z.re = T / 2 := by linarith
      rw [this] at hre ⊢
      nlinarith
  nlinarith [norm_nonneg z]

theorem a_substep_is_jury_stable (k c h : ℚ) (hk : 0 < k) (hk1 : k ≤ 1600) (hc : 0 < c) (hc1 : c ≤ 80)
    (hh : 0 < h) (hh1 : h ≤ 1 / 120) :
    0 < 1 - (2 - h * c - h ^ 2 * k) + (1 - h * c) ∧ 0 < 1 + (2 - h * c - h ^ 2 * k) + (1 - h * c) ∧
      1 - h * c < 1 := by
  refine ⟨by nlinarith [mul_pos (mul_pos hh hh) hk], ?_, by nlinarith⟩
  have : h * c ≤ 2 / 3 := by nlinarith
  have : h ^ 2 * k ≤ 1 / 9 := by nlinarith [mul_le_mul hh1 hh1 hh.le (by norm_num)]
  linarith

theorem every_thumb_spring_is_jury_stable_up_to_30_hz :
    ∀ s ∈ thumbSprings, 0 < s.1 ∧ s.1 ≤ 1600 ∧ 0 < s.2.2 ∧ s.2.2 ≤ 80 := by
  simp only [thumbSprings, List.mem_cons, List.not_mem_nil, or_false]
  rintro s (rfl | rfl | rfl | rfl) <;> norm_num

theorem a_thumb_substep_never_blows_up (k c h : ℚ) (hk : 0 < k) (hk1 : k ≤ 1600) (hc : 0 < c)
    (hc1 : c ≤ 80) (hh : 0 < h) (hh1 : h ≤ 1 / 120) (z : ℂ)
    (hz : z ^ 2 - ((2 - h * c - h ^ 2 * k : ℚ) : ℝ) * z + ((1 - h * c : ℚ) : ℝ) = 0) : ‖z‖ < 1 := by
  obtain ⟨a, b, d⟩ := a_substep_is_jury_stable k c h hk hk1 hc hc1 hh hh1
  exact a_root_of_a_jury_stable_quadratic_lies_in_the_unit_disc _ _ (by exact_mod_cast a)
    (by exact_mod_cast b) (by exact_mod_cast d) z hz

/-- `ThumbMotion.step` with no momentum and no stretch: frames of `dt` until the rest test holds. -/
def framesToRest (k c target dt : ℚ) : ℕ → ℚ × ℚ → ℕ → Option ℕ
  | 0, _, _ => none
  | fuel + 1, (x, v), n =>
    let (nx, nv) := springStep k c target dt x v
    if |nx - target| < 1 / 1000 ∧ |nv| < 1 / 100 then some (n + 1)
    else framesToRest k c target dt fuel (nx, nv) (n + 1)

end Repsilon.Motion
