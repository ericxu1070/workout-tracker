import Mathlib.Analysis.SpecialFunctions.Exponential
import Mathlib.Analysis.SpecialFunctions.Pow.Asymptotics
import RepsilonProofs.Motion.SpringModel

namespace Repsilon.Scroll

open Real Repsilon.Motion

theorem a_critical_offset (r : ℚ) (d v : ℚ) (t : ℝ) :
    ((Roots.critical r).solution d v t).1 = (d + (v - r * d) * t) * exp (r * t) := by
  simp [Roots.solution, Roots.coeffs]

theorem a_critical_velocity (r : ℚ) (d v : ℚ) (t : ℝ) :
    ((Roots.critical r).solution d v t).2 = (v + r * (v - r * d) * t) * exp (r * t) := by
  simp only [Roots.solution, Roots.coeffs]; push_cast; ring

theorem sheet_and_swipe_springs_are_critical_at_20 :
    sheetSettle.roots = .critical (-20) ∧ swipe.roots = .critical (-20) := ⟨rfl, rfl⟩

theorem a_critical_spring_stays_on_its_side (r : ℚ) (d v : ℚ) (hd : 0 ≤ d) (hv : 0 ≤ v - r * d)
    (t : ℝ) (ht : 0 ≤ t) : 0 ≤ ((Roots.critical r).solution d v t).1 := by
  rw [a_critical_offset]
  have : (0 : ℝ) ≤ v - r * d := by exact_mod_cast hv
  have hd' : (0 : ℝ) ≤ d := by exact_mod_cast hd
  exact mul_nonneg (add_nonneg hd' (mul_nonneg this ht)) (exp_pos _).le

theorem a_critical_spring_flung_past_its_end_crosses_it (r : ℚ) (d v : ℚ) (hd : 0 ≤ d)
    (hv : v - r * d < 0) : ∃ t : ℝ, 0 < t ∧ ((Roots.critical r).solution d v t).1 < 0 := by
  refine ⟨(d + 1) / (r * d - v), by
    apply div_pos <;> [exact_mod_cast (by linarith : (0 : ℚ) < d + 1); exact_mod_cast (by linarith : (0 : ℚ) < r * d - v)], ?_⟩
  rw [a_critical_offset]
  apply mul_neg_of_neg_of_pos _ (exp_pos _)
  have hp : (0 : ℝ) < r * d - v := by exact_mod_cast (by linarith : (0 : ℚ) < r * d - v)
  have : ((v : ℝ) - r * d) * ((d + 1) / (r * d - v)) = -(d + 1) := by
    field_simp; ring
  rw [this]; linarith

theorem a_critical_spring_crosses_its_end_at_most_once (r : ℚ) (d v : ℚ) (hd : d ≠ 0) (t₁ t₂ : ℝ)
    (h₁ : ((Roots.critical r).solution d v t₁).1 = 0) (h₂ : ((Roots.critical r).solution d v t₂).1 = 0) :
    t₁ = t₂ := by
  rw [a_critical_offset] at h₁ h₂
  have a := (mul_eq_zero.1 h₁).resolve_right (exp_pos _).ne'
  have b := (mul_eq_zero.1 h₂).resolve_right (exp_pos _).ne'
  have hb : (v : ℝ) - r * d ≠ 0 := fun h => by
    rw [h] at a; exact hd (by exact_mod_cast (by linarith : (d : ℝ) = 0))
  exact mul_left_cancel₀ hb (by linarith)

theorem the_undo_bar_never_rises_past_its_place (drag : ℚ) (h : 0 ≤ drag) (t : ℝ) (ht : 0 ≤ t) :
    0 ≤ sheetSettle.x drag 0 0 t := by
  unfold FlutterSpring.x
  have := a_critical_spring_stays_on_its_side (-20) (drag - 0) 0 (by linarith) (by linarith) t ht
  simpa [sheetSettle] using this

theorem a_sheet_springs_past_open_only_when_flicked_up_hard (down speed : ℚ) (h : 0 ≤ down) :
    (speed < -20 * down → ∃ t : ℝ, 0 < t ∧ sheetSettle.x down 0 speed t < 0) ∧
      (-20 * down ≤ speed → ∀ t : ℝ, 0 ≤ t → 0 ≤ sheetSettle.x down 0 speed t) := by
  unfold FlutterSpring.x
  constructor
  · intro hs
    obtain ⟨t, ht, hx⟩ := a_critical_spring_flung_past_its_end_crosses_it (-20) (down - 0) speed
      (by linarith) (by linarith)
    exact ⟨t, ht, by simpa [sheetSettle] using hx⟩
  · intro hs t ht
    simpa [sheetSettle] using
      a_critical_spring_stays_on_its_side (-20) (down - 0) speed (by linarith) (by linarith) t ht

theorem a_critical_spring_passes_its_end_by_at_most (r : ℚ) (hr : r < 0) (d v : ℚ) (hd : 0 ≤ d)
    (t : ℝ) (ht : 0 ≤ t) :
    -((Roots.critical r).solution d v t).1 ≤ |(v : ℝ) - r * d| / (-r * exp 1) := by
  rw [a_critical_offset]
  have hr' : (0 : ℝ) < -r := by exact_mod_cast neg_pos.2 hr
  have hd' : (0 : ℝ) ≤ d := by exact_mod_cast hd
  have key : (-r * t) * exp (r * t) ≤ exp (-1) := by
    have h := add_one_le_exp (-r * t - 1)
    have : exp (-r * t - 1) * exp (r * t) = exp (-1) := by rw [← exp_add]; ring_nf
    nlinarith [exp_pos (r * t), exp_pos (-r * t - 1)]
  have he : exp (-1) * exp 1 = 1 := by rw [← exp_add]; simp
  rw [le_div_iff₀ (by positivity)]
  have h1 : -((d + (v - r * d) * t) * exp (r * t)) ≤ |(v : ℝ) - r * d| * t * exp (r * t) := by
    have := neg_abs_le ((v : ℝ) - r * d)
    have hE := exp_pos (r * t)
    nlinarith [mul_le_mul_of_nonneg_right this (mul_nonneg ht hE.le), mul_nonneg hd' hE.le]
  have h2 : |(v : ℝ) - r * d| * t * exp (r * t) * (-r * exp 1) =
      |(v : ℝ) - r * d| * ((-r * t) * exp (r * t)) * exp 1 := by ring
  have h3 : |(v : ℝ) - r * d| * ((-r * t) * exp (r * t)) * exp 1 ≤ |(v : ℝ) - r * d| * exp (-1) * exp 1 :=
    mul_le_mul_of_nonneg_right (mul_le_mul_of_nonneg_left key (abs_nonneg _)) (exp_pos 1).le
  have h4 := mul_le_mul_of_nonneg_right h1 (by positivity : (0 : ℝ) ≤ -r * exp 1)
  calc _ ≤ |(v : ℝ) - r * d| * t * exp (r * t) * (-r * exp 1) := h4
    _ ≤ |(v : ℝ) - r * d| * exp (-1) * exp 1 := h2 ▸ h3
    _ = |(v : ℝ) - r * d| := by rw [mul_assoc, he, mul_one]

theorem a_critical_spring_comes_to_rest (r : ℚ) (hr : r < 0) (d v tolX tolV : ℚ) (hx : 0 < tolX)
    (hv : 0 < tolV) : ∃ T : ℝ, ∀ t ≥ T,
      |((Roots.critical r).solution d v t).1| < tolX ∧ |((Roots.critical r).solution d v t).2| < tolV := by
  have hr' : (r : ℝ) < 0 := by exact_mod_cast hr
  have lim : ∀ (a b : ℝ), Filter.Tendsto (fun t : ℝ => (a + b * t) * exp (r * t)) Filter.atTop (nhds 0) := by
    intro a b
    have e0 : Filter.Tendsto (fun t : ℝ => exp (r * t)) Filter.atTop (nhds 0) :=
      tendsto_exp_atBot.comp (Filter.tendsto_id.const_mul_atTop_of_neg hr')
    have e1 : Filter.Tendsto (fun t : ℝ => t * exp (r * t)) Filter.atTop (nhds 0) := by
      have := (tendsto_pow_mul_exp_neg_atTop_nhds_zero 1).comp
        (Filter.tendsto_id.const_mul_atTop (by linarith : (0 : ℝ) < -r))
      have h2 := this.const_mul (1 / -(r : ℝ))
      simp only [mul_zero] at h2
      refine h2.congr (fun t => ?_)
      simp only [Function.comp, id, pow_one]
      have hr0 : (r : ℝ) ≠ 0 := hr'.ne
      field_simp
    have := (e0.const_mul a).add (e1.const_mul b)
    simp only [mul_zero, add_zero] at this
    exact this.congr (fun t => by ring)
  have l1 := (lim d (v - r * d)).abs
  have l2 := (lim v (r * (v - r * d))).abs
  simp only [abs_zero] at l1 l2
  obtain ⟨T₁, h₁⟩ := Filter.eventually_atTop.1 (l1.eventually (gt_mem_nhds (show (0 : ℝ) < (tolX : ℝ) by exact_mod_cast hx)))
  obtain ⟨T₂, h₂⟩ := Filter.eventually_atTop.1 (l2.eventually (gt_mem_nhds (show (0 : ℝ) < (tolV : ℝ) by exact_mod_cast hv)))
  refine ⟨max T₁ T₂, fun t ht => ⟨?_, ?_⟩⟩
  · rw [a_critical_offset]; exact h₁ t (le_of_max_le_left ht)
  · rw [a_critical_velocity]; exact h₂ t (le_of_max_le_right ht)

def landingSpeed (r d v : ℚ) : ℚ :=
  if 0 < d then max (r * d) (min v 0) else if d < 0 then min (r * d) (max v 0) else 0

theorem a_landing_spring_never_passes_its_end (r d v : ℚ) (t : ℝ) (ht : 0 ≤ t) :
    0 ≤ d * ((Roots.critical r).solution d (landingSpeed r d v) t).1 := by
  rw [a_critical_offset]
  unfold landingSpeed
  rcases lt_trichotomy 0 d with hd | hd | hd
  · simp only [hd, ↓reduceIte]
    have : (0 : ℝ) ≤ (max (r * d) (min v 0) : ℚ) - r * d := by
      exact_mod_cast sub_nonneg.2 (le_max_left _ _)
    have hd' : (0 : ℝ) < d := by exact_mod_cast hd
    exact mul_nonneg hd'.le (mul_nonneg (by nlinarith) (exp_pos _).le)
  · subst hd; simp
  · simp only [not_lt.2 hd.le, hd, ↓reduceIte]
    have : ((min (r * d) (max v 0) : ℚ) : ℝ) - r * d ≤ 0 := by
      exact_mod_cast sub_nonpos.2 (min_le_left _ _)
    have hd' : (d : ℝ) < 0 := by exact_mod_cast hd
    have : (d : ℝ) + (((min (r * d) (max v 0) : ℚ) : ℝ) - r * d) * t ≤ 0 := by nlinarith
    exact mul_nonneg_of_nonpos_of_nonpos hd'.le (mul_nonpos_of_nonpos_of_nonneg this (exp_pos _).le)

theorem a_landing_spring_never_heads_away (r d v : ℚ) (hr : r ≤ 0) (t : ℝ) (ht : 0 ≤ t) :
    d * ((Roots.critical r).solution d (landingSpeed r d v) t).1 ≤ d ^ 2 := by
  rw [a_critical_offset]
  have hu : (0 : ℝ) ≤ -r * t := mul_nonneg (by exact_mod_cast neg_nonneg.2 hr) ht
  have hdecay : (1 + -r * t) * exp (r * t) ≤ 1 := by
    have h1 := add_one_le_exp (-r * t)
    have h2 : exp (-r * t) * exp (r * t) = 1 := by rw [← exp_add]; ring_nf; simp
    nlinarith [exp_pos (r * t)]
  unfold landingSpeed
  rcases lt_trichotomy 0 d with hd | hd | hd
  · simp only [hd, ↓reduceIte]
    have hv : ((max (r * d) (min v 0) : ℚ) : ℝ) ≤ 0 := by
      exact_mod_cast max_le (mul_nonpos_of_nonpos_of_nonneg hr hd.le) (min_le_right _ _)
    have hd' : (0 : ℝ) < d := by exact_mod_cast hd
    have hx : ((d : ℝ) + (((max (r * d) (min v 0) : ℚ) : ℝ) - r * d) * t) ≤ d * (1 + -r * t) := by
      nlinarith
    have := mul_le_mul_of_nonneg_right hx (exp_pos (r * t)).le
    nlinarith [mul_le_mul_of_nonneg_left hdecay hd'.le, exp_pos (r * t)]
  · subst hd; simp
  · simp only [not_lt.2 hd.le, hd, ↓reduceIte]
    have hv : 0 ≤ ((min (r * d) (max v 0) : ℚ) : ℝ) := by
      exact_mod_cast le_min (mul_nonneg_of_nonpos_of_nonpos hr hd.le) (le_max_right _ _)
    have hd' : (d : ℝ) < 0 := by exact_mod_cast hd
    have hx : d * (1 + -r * t) ≤ ((d : ℝ) + (((min (r * d) (max v 0) : ℚ) : ℝ) - r * d) * t) := by
      nlinarith
    have := mul_le_mul_of_nonneg_right hx (exp_pos (r * t)).le
    nlinarith [mul_le_mul_of_nonneg_left hdecay (neg_nonneg.2 hd'.le), exp_pos (r * t)]

theorem a_let_go_sheet_never_passes_open_or_rises (down speed : ℚ) (t : ℝ) (ht : 0 ≤ t) :
    0 ≤ down * sheetSettle.x down 0 (landingSpeed (-20) down speed) t ∧
      down * sheetSettle.x down 0 (landingSpeed (-20) down speed) t ≤ down ^ 2 := by
  unfold FlutterSpring.x
  have a := a_landing_spring_never_passes_its_end (-20) down speed t ht
  have b := a_landing_spring_never_heads_away (-20) down speed (by norm_num) t ht
  simp only [sheetSettle, sub_zero, Rat.cast_zero, zero_add] at a b ⊢
  exact ⟨a, b⟩

def pagesEdge : FlutterSpring :=
  ⟨1, 1600, 1, 80, 0, .critical (-40)⟩

theorem pages_edge_is_critical_at_40 :
    pagesEdge.damping = 2 * pagesEdge.ratio * pagesEdge.mass * 40 ∧
      pagesEdge.cmk = pagesEdge.damping ^ 2 - 4 * pagesEdge.mass * pagesEdge.stiffness ∧
      pagesEdge.roots = .critical (-pagesEdge.damping / (2 * pagesEdge.mass)) := by
  norm_num [pagesEdge]

theorem a_fling_onto_an_edge_page_lands_without_passing_it (px edge v : ℚ) (t : ℝ) (ht : 0 ≤ t) :
    0 ≤ (px - edge) * (pagesEdge.x px edge (landingSpeed (-40) (px - edge) v) t - edge) := by
  unfold FlutterSpring.x
  simpa [pagesEdge] using a_landing_spring_never_passes_its_end (-40) (px - edge) v t ht

end Repsilon.Scroll
