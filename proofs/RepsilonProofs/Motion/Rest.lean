import Mathlib.Analysis.Calculus.Deriv.MeanValue
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Deriv
import RepsilonProofs.Motion.Springs

namespace Repsilon.Motion

open Real

noncomputable section

def Roots.sum : Roots → ℝ
  | .over r₁ r₂ => r₁ + r₂
  | .critical r => 2 * r
  | .under _ r => 2 * r

def Roots.prod : Roots → ℝ
  | .over r₁ r₂ => r₁ * r₂
  | .critical r => r ^ 2
  | .under w r => r ^ 2 + w ^ 2

def Roots.energy (s : Roots) (x dx : ℝ) : ℝ := s.prod * x ^ 2 + dx ^ 2

theorem a_spring_moves_as_its_equation_says (s : Roots) (h : s.Distinct) (d v t : ℝ) :
    HasDerivAt (fun t => (s.solutionR d v t).1) (s.solutionR d v t).2 t ∧
      HasDerivAt (fun t => (s.solutionR d v t).2)
        (s.sum * (s.solutionR d v t).2 - s.prod * (s.solutionR d v t).1) t := by
  have e : ∀ a : ℝ, HasDerivAt (fun t => exp (a * t)) (a * exp (a * t)) t := fun a => by
    simpa [mul_comm] using ((hasDerivAt_id t).const_mul a).exp
  rcases s with ⟨r₁, r₂⟩ | ⟨r⟩ | ⟨w, r⟩
  · simp only [Roots.solutionR, overdampedCurve, Roots.sum, Roots.prod]
    set A : ℝ := d - (v - r₁ * d) / (r₂ - r₁)
    set B : ℝ := (v - r₁ * d) / (r₂ - r₁)
    have h1 : HasDerivAt (fun t => A * exp (r₁ * t) + B * exp (r₂ * t))
        (A * (r₁ * exp (r₁ * t)) + B * (r₂ * exp (r₂ * t))) t :=
      ((e r₁).const_mul A).add ((e r₂).const_mul B)
    have h2 : HasDerivAt (fun t => A * r₁ * exp (r₁ * t) + B * r₂ * exp (r₂ * t))
        (A * r₁ * (r₁ * exp (r₁ * t)) + B * r₂ * (r₂ * exp (r₂ * t))) t :=
      ((e r₁).const_mul (A * r₁)).add ((e r₂).const_mul (B * r₂))
    exact ⟨h1.congr_deriv (by ring), h2.congr_deriv (by ring)⟩
  · simp only [Roots.solutionR, criticalCurve, Roots.sum, Roots.prod]
    set c : ℝ := v - r * d
    have l : HasDerivAt (fun t => d + c * t) c t := by
      simpa using ((hasDerivAt_id t).const_mul c).const_add d
    have h1 : HasDerivAt (fun t => (d + c * t) * exp (r * t))
        (c * exp (r * t) + (d + c * t) * (r * exp (r * t))) t := l.mul (e r)
    have h2 : HasDerivAt (fun t => r * (d + c * t) * exp (r * t) + c * exp (r * t))
        (r * c * exp (r * t) + r * (d + c * t) * (r * exp (r * t)) + c * (r * exp (r * t))) t :=
      ((l.const_mul (r : ℝ)).mul (e r)).add ((e r).const_mul c)
    exact ⟨h1.congr_deriv (by ring), h2.congr_deriv (by ring)⟩
  · simp only [Roots.Distinct] at h
    simp only [Roots.solutionR, underdampedCurve, Roots.sum, Roots.prod]
    set c : ℝ := (v - r * d) / w
    have hw : (w : ℝ) ≠ 0 := by exact_mod_cast h
    have co : HasDerivAt (fun t => cos (w * t)) (-sin (w * t) * w) t := by
      simpa [mul_comm] using ((hasDerivAt_id t).const_mul (w : ℝ)).cos
    have si : HasDerivAt (fun t => sin (w * t)) (cos (w * t) * w) t := by
      simpa [mul_comm] using ((hasDerivAt_id t).const_mul (w : ℝ)).sin
    have h1 : HasDerivAt (fun t => exp (r * t) * (d * cos (w * t) + c * sin (w * t)))
        (r * exp (r * t) * (d * cos (w * t) + c * sin (w * t)) +
          exp (r * t) * (d * (-sin (w * t) * w) + c * (cos (w * t) * w))) t :=
      (e r).mul ((co.const_mul d).add (si.const_mul c))
    have h2 : HasDerivAt (fun t => exp (r * t) * (c * w * cos (w * t) - d * w * sin (w * t)) +
          r * exp (r * t) * (c * sin (w * t) + d * cos (w * t)))
        (r * exp (r * t) * (c * w * cos (w * t) - d * w * sin (w * t)) +
          exp (r * t) * (c * w * (-sin (w * t) * w) - d * w * (cos (w * t) * w)) +
          (r * (r * exp (r * t)) * (c * sin (w * t) + d * cos (w * t)) +
            r * exp (r * t) * (c * (cos (w * t) * w) + d * (-sin (w * t) * w)))) t :=
      ((e r).mul ((co.const_mul (c * w)).sub (si.const_mul (d * w)))).add
        (((e r).const_mul (r : ℝ)).mul ((si.const_mul c).add (co.const_mul d)))
    exact ⟨h1.congr_deriv (by ring), h2.congr_deriv (by ring)⟩

theorem a_damped_spring_never_gains_energy (s : Roots) (h : s.Distinct) (hs : s.sum ≤ 0)
    (d v : ℝ) : Antitone fun t => s.energy (s.solutionR d v t).1 (s.solutionR d v t).2 := by
  have hd : ∀ t, HasDerivAt (fun t => s.energy (s.solutionR d v t).1 (s.solutionR d v t).2)
      (2 * s.sum * (s.solutionR d v t).2 ^ 2) t := fun t => by
    obtain ⟨hx, hdx⟩ := a_spring_moves_as_its_equation_says s h d v t
    have h3 : HasDerivAt (fun t => s.prod * (s.solutionR d v t).1 ^ 2 + (s.solutionR d v t).2 ^ 2)
        (s.prod * (↑2 * (s.solutionR d v t).1 ^ (2 - 1) * (s.solutionR d v t).2) +
          ↑2 * (s.solutionR d v t).2 ^ (2 - 1) *
            (s.sum * (s.solutionR d v t).2 - s.prod * (s.solutionR d v t).1)) t :=
      ((hx.pow 2).const_mul s.prod).add (hdx.pow 2)
    simp only [Roots.energy]
    exact h3.congr_deriv (by push_cast; ring)
  apply antitone_of_deriv_nonpos fun t => (hd t).differentiableAt
  intro t
  rw [(hd t).deriv]
  have := sq_nonneg (s.solutionR d v t).2
  nlinarith

theorem a_spring_starts_where_it_is (s : Roots) (h : s.Distinct) (d v : ℝ) :
    s.solutionR d v 0 = (d, v) := by
  rcases s with ⟨r₁, r₂⟩ | ⟨r⟩ | ⟨w, r⟩
  · simp only [Roots.Distinct] at h
    simp only [Roots.solutionR, overdampedCurve, mul_zero, exp_zero, mul_one, Prod.mk.injEq]
    have : (r₂ : ℝ) - r₁ ≠ 0 := sub_ne_zero.2 (by exact_mod_cast Ne.symm h)
    constructor <;> field_simp <;> ring
  · simp [Roots.solutionR, criticalCurve]
  · simp only [Roots.Distinct] at h
    simp only [Roots.solutionR, underdampedCurve, mul_zero, exp_zero, cos_zero, sin_zero,
      Prod.mk.injEq]
    constructor
    · ring
    · field_simp
      ring

def Roots.Rests (s : Roots) (x dx tol : ℝ) : Prop :=
  s.energy x dx < s.prod * tol ^ 2 ∧ s.energy x dx < tol ^ 2

theorem a_spring_at_rest_stays_done (s : Roots) (h : s.Distinct) (hs : s.sum ≤ 0)
    (hp : 0 < s.prod) (d v tol t : ℝ) (ht : 0 ≤ t) (hr : s.Rests d v tol) :
    |(s.solutionR d v t).1| < |tol| ∧ |(s.solutionR d v t).2| < |tol| := by
  have he : s.energy (s.solutionR d v t).1 (s.solutionR d v t).2 ≤
      s.energy (s.solutionR d v 0).1 (s.solutionR d v 0).2 :=
    a_damped_spring_never_gains_energy s h hs d v ht
  rw [a_spring_starts_where_it_is s h d v] at he
  simp only [Roots.energy] at he
  obtain ⟨h1, h2⟩ := hr
  simp only [Roots.energy] at h1 h2
  have hx := sq_nonneg (s.solutionR d v t).1
  have hv := sq_nonneg (s.solutionR d v t).2
  constructor
  · rw [← sq_lt_sq]
    by_contra hc
    push Not at hc
    nlinarith [mul_le_mul_of_nonneg_left hc hp.le]
  · rw [← sq_lt_sq]
    nlinarith
