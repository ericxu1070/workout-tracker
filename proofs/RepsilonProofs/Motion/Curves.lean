import Mathlib.Tactic

namespace Repsilon.Motion

structure Cubic where
  a : ℚ
  b : ℚ
  c : ℚ
  d : ℚ

def evaluate (a b m : ℚ) : ℚ :=
  3 * a * (1 - m) * (1 - m) * m + 3 * b * (1 - m) * m * m + m * m * m

def Cubic.x (k : Cubic) (m : ℚ) : ℚ := evaluate k.a k.c m

def Cubic.y (k : Cubic) (m : ℚ) : ℚ := evaluate k.b k.d m

def search (x : ℚ → ℚ) (t : ℚ) : ℕ → ℚ → ℚ → ℚ
  | 0, s, e => (s + e) / 2
  | n + 1, s, e =>
    if |t - x ((s + e) / 2)| < 1 / 1000 then (s + e) / 2
    else if x ((s + e) / 2) < t then search x t n ((s + e) / 2) e
    else search x t n s ((s + e) / 2)

def fuel : ℕ := 64

def Cubic.transform (k : Cubic) (t : ℚ) : ℚ :=
  if t ≤ 0 then 0 else if 1 ≤ t then 1 else k.y (search k.x t fuel 0 1)

def flip (f : ℚ → ℚ) (t : ℚ) : ℚ := 1 - f (1 - t)

def sheetEase : Cubic := ⟨32 / 100, 72 / 100, 0, 1⟩
def overshoot : Cubic := ⟨34 / 100, 156 / 100, 64 / 100, 1⟩
def trackFall : Cubic := ⟨3 / 10, 0, 1, 1⟩
def easeOutQuart : Cubic := ⟨25 / 100, 1, 5 / 10, 1⟩
def standard : Cubic := ⟨4 / 10, 0, 2 / 10, 1⟩
def rippleEase : Cubic := ⟨0, 0, 58 / 100, 1⟩

def curves : List (String × Cubic) :=
  [("sheetEase", sheetEase), ("overshoot", overshoot), ("trackFall", trackFall),
    ("easeOutQuart", easeOutQuart), ("standard", standard), ("rippleEase", rippleEase)]

theorem a_bezier_starts_at_zero (a b : ℚ) : evaluate a b 0 = 0 := by simp [evaluate]

theorem a_bezier_ends_at_one (a b : ℚ) : evaluate a b 1 = 1 := by simp [evaluate]

theorem a_bezier_steps_by_its_corners (a c m n : ℚ) :
    evaluate a c n - evaluate a c m = (n - m) * ((1 - a) * (1 - c) * (m * m + m * n + n * n) +
      a * (1 - c) * (3 * (m + n - 1) ^ 2 + (m - n) ^ 2) +
      (1 - a) * c * (3 * (m + n) - 2 * (m * m + m * n + n * n)) +
      a * c * (3 * (1 - m) * (1 - n) + (m - n) ^ 2)) := by
  unfold evaluate; ring

theorem a_bezier_rises_when_its_handles_lie_in_the_unit_box (a c m n : ℚ) (ha : 0 ≤ a) (ha1 : a ≤ 1)
    (hc : 0 ≤ c) (hc1 : c ≤ 1) (hm : 0 ≤ m) (hmn : m < n) (hn : n ≤ 1) :
    evaluate a c m < evaluate a c n := by
  have h := a_bezier_steps_by_its_corners a c m n
  have p0 : 0 < m * m + m * n + n * n := by nlinarith
  have p1 : 0 < 3 * (m + n - 1) ^ 2 + (m - n) ^ 2 := by nlinarith [sq_nonneg (m + n - 1)]
  have p2 : 0 < 3 * (m + n) - 2 * (m * m + m * n + n * n) := by nlinarith
  have p3 : 0 < 3 * (1 - m) * (1 - n) + (m - n) ^ 2 := by nlinarith
  have w0 := mul_nonneg (sub_nonneg.2 ha1) (sub_nonneg.2 hc1)
  have w1 := mul_nonneg ha (sub_nonneg.2 hc1)
  have w2 := mul_nonneg (sub_nonneg.2 ha1) hc
  have w3 := mul_nonneg ha hc
  have : 0 < (1 - a) * (1 - c) * (m * m + m * n + n * n) +
      a * (1 - c) * (3 * (m + n - 1) ^ 2 + (m - n) ^ 2) +
      (1 - a) * c * (3 * (m + n) - 2 * (m * m + m * n + n * n)) +
      a * c * (3 * (1 - m) * (1 - n) + (m - n) ^ 2) := by
    rcases w0.lt_or_eq with w0 | w0
    · nlinarith [mul_pos w0 p0, mul_nonneg w1 p1.le, mul_nonneg w2 p2.le, mul_nonneg w3 p3.le]
    rcases w1.lt_or_eq with w1 | w1
    · nlinarith [mul_pos w1 p1, mul_nonneg w2 p2.le, mul_nonneg w3 p3.le]
    rcases w2.lt_or_eq with w2 | w2
    · nlinarith [mul_pos w2 p2, mul_nonneg w3 p3.le]
    have : 0 < a * c := by nlinarith
    nlinarith [mul_pos this p3]
  nlinarith [mul_pos (sub_pos.2 hmn) this]

theorem a_bezier_never_falls_when_its_handles_lie_in_the_unit_box (a c m n : ℚ) (ha : 0 ≤ a)
    (ha1 : a ≤ 1) (hc : 0 ≤ c) (hc1 : c ≤ 1) (hm : 0 ≤ m) (hmn : m ≤ n) (hn : n ≤ 1) :
    evaluate a c m ≤ evaluate a c n := by
  rcases hmn.lt_or_eq with h | h
  · exact (a_bezier_rises_when_its_handles_lie_in_the_unit_box a c m n ha ha1 hc hc1 hm h hn).le
  · rw [h]

theorem a_bezier_climbs_at_most_three_times_its_step (a c m n : ℚ) (ha : 0 ≤ a) (ha1 : a ≤ 1)
    (hc : 0 ≤ c) (hc1 : c ≤ 1) (hm : 0 ≤ m) (hmn : m ≤ n) (hn : n ≤ 1) :
    evaluate a c n - evaluate a c m ≤ 3 * (n - m) := by
  rw [a_bezier_steps_by_its_corners]
  have w0 := mul_nonneg (sub_nonneg.2 ha1) (sub_nonneg.2 hc1)
  have w1 := mul_nonneg ha (sub_nonneg.2 hc1)
  have w2 := mul_nonneg (sub_nonneg.2 ha1) hc
  have w3 := mul_nonneg ha hc
  have p0 : m * m + m * n + n * n ≤ 3 := by nlinarith
  have p1 : 3 * (m + n - 1) ^ 2 + (m - n) ^ 2 ≤ 3 := by nlinarith
  have p2 : 3 * (m + n) - 2 * (m * m + m * n + n * n) ≤ 3 := by nlinarith [sq_nonneg (m + n - 3 / 2)]
  have p3 : 3 * (1 - m) * (1 - n) + (m - n) ^ 2 ≤ 3 := by nlinarith
  have : (1 - a) * (1 - c) * (m * m + m * n + n * n) +
      a * (1 - c) * (3 * (m + n - 1) ^ 2 + (m - n) ^ 2) +
      (1 - a) * c * (3 * (m + n) - 2 * (m * m + m * n + n * n)) +
      a * c * (3 * (1 - m) * (1 - n) + (m - n) ^ 2) ≤ 3 := by
    nlinarith [mul_le_mul_of_nonneg_left p0 w0, mul_le_mul_of_nonneg_left p1 w1,
      mul_le_mul_of_nonneg_left p2 w2, mul_le_mul_of_nonneg_left p3 w3]
  nlinarith [mul_le_mul_of_nonneg_left this (sub_nonneg.2 hmn)]

theorem the_search_stays_in_its_interval (x : ℚ → ℚ) (t : ℚ) (n : ℕ) (s e : ℚ) (h : s ≤ e) :
    s ≤ search x t n s e ∧ search x t n s e ≤ e := by
  induction n generalizing s e with
  | zero => simp only [search]; constructor <;> linarith
  | succ n ih =>
    simp only [search]
    split
    · constructor <;> linarith
    split
    · have := ih ((s + e) / 2) e (by linarith); constructor <;> linarith
    · have := ih s ((s + e) / 2) (by linarith); constructor <;> linarith

theorem the_search_never_falls_as_its_target_rises (x : ℚ → ℚ) (n : ℕ) (s e t₁ t₂ : ℚ) (h : s ≤ e)
    (ht : t₁ ≤ t₂) : search x t₁ n s e ≤ search x t₂ n s e := by
  induction n generalizing s e with
  | zero => simp [search]
  | succ n ih =>
    have r1 := the_search_stays_in_its_interval x t₁ n ((s + e) / 2) e (by linarith)
    have r2 := the_search_stays_in_its_interval x t₂ n ((s + e) / 2) e (by linarith)
    have l1 := the_search_stays_in_its_interval x t₁ n s ((s + e) / 2) (by linarith)
    have l2 := the_search_stays_in_its_interval x t₂ n s ((s + e) / 2) (by linarith)
    simp only [search]
    by_cases c1 : |t₁ - x ((s + e) / 2)| < 1 / 1000 <;>
      by_cases c2 : |t₂ - x ((s + e) / 2)| < 1 / 1000 <;>
      by_cases d1 : x ((s + e) / 2) < t₁ <;> by_cases d2 : x ((s + e) / 2) < t₂ <;>
      simp only [c1, c2, d1, d2, ite_true, ite_false] <;>
      first
      | linarith
      | exact ih _ _ (by linarith)
      | (simp only [abs_lt, not_and_or, not_lt] at c1 c2 d1 d2
         first
         | (rcases c1 with c1 | c1 <;> linarith)
         | (rcases c2 with c2 | c2 <;> linarith))

theorem the_search_lands_within_the_bound (x : ℚ → ℚ) (t : ℚ)
    (mono : ∀ m n, 0 ≤ m → m ≤ n → n ≤ 1 → x m ≤ x n)
    (lip : ∀ m n, 0 ≤ m → m ≤ n → n ≤ 1 → x n - x m ≤ 3 * (n - m)) (n : ℕ) (s e : ℚ)
    (hs : 0 ≤ s) (hse : s < e) (he : e ≤ 1) (hxs : x s < t) (hxe : t ≤ x e)
    (hw : 3 * (e - s) < 2 ^ n / 1000) : |t - x (search x t (n + 1) s e)| < 1 / 1000 := by
  induction n generalizing s e with
  | zero =>
    have a1 := mono s ((s + e) / 2) hs (by linarith) (by linarith)
    have a2 := mono ((s + e) / 2) e (by linarith) (by linarith) he
    have := lip s e hs hse.le he
    have : |t - x ((s + e) / 2)| < 1 / 1000 := by
      rw [abs_lt]; constructor <;> norm_num at hw <;> linarith
    simp only [search, this, ite_true]
  | succ n ih =>
    rw [search]
    split
    · assumption
    split
    · exact ih _ _ (by linarith) (by linarith) he (by assumption) hxe
        (by rw [pow_succ] at hw; linarith)
    · exact ih _ _ hs (by linarith) (by linarith) hxs (by push Not at *; assumption)
        (by rw [pow_succ] at hw; linarith)

theorem a_curve_is_zero_at_zero (k : Cubic) : k.transform 0 = 0 := by simp [Cubic.transform]

theorem a_curve_is_one_at_one (k : Cubic) : k.transform 1 = 1 := by simp [Cubic.transform]

theorem a_flipped_curve_is_zero_at_zero (f : ℚ → ℚ) (h : f 1 = 1) : flip f 0 = 0 := by
  simp [flip, h]

theorem a_flipped_curve_is_one_at_one (f : ℚ → ℚ) (h : f 0 = 0) : flip f 1 = 1 := by
  simp [flip, h]

def Cubic.inBox (k : Cubic) : Prop := 0 ≤ k.a ∧ k.a ≤ 1 ∧ 0 ≤ k.c ∧ k.c ≤ 1

def Cubic.rises (k : Cubic) : Prop := 0 ≤ k.b ∧ k.b ≤ 1 ∧ 0 ≤ k.d ∧ k.d ≤ 1

theorem every_curve_has_its_time_handles_in_the_box : ∀ p ∈ curves, p.2.inBox := by
  simp only [curves, List.mem_cons, List.not_mem_nil, or_false]
  rintro p (rfl | rfl | rfl | rfl | rfl | rfl) <;>
    simp only [Cubic.inBox, sheetEase, overshoot, trackFall, easeOutQuart, standard, rippleEase] <;>
    norm_num

theorem every_curve_but_overshoot_has_its_value_handles_in_the_box :
    ∀ p ∈ curves, p.1 ≠ "overshoot" → p.2.rises := by
  simp only [curves, List.mem_cons, List.not_mem_nil, or_false]
  rintro p (rfl | rfl | rfl | rfl | rfl | rfl) h <;>
    first
    | exact absurd rfl h
    | (simp only [Cubic.rises, sheetEase, trackFall, easeOutQuart, standard, rippleEase]; norm_num)

theorem a_curve_time_rises (k : Cubic) (h : k.inBox) (m n : ℚ) (hm : 0 ≤ m) (hmn : m < n)
    (hn : n ≤ 1) : k.x m < k.x n :=
  a_bezier_rises_when_its_handles_lie_in_the_unit_box _ _ _ _ h.1 h.2.1 h.2.2.1 h.2.2.2 hm hmn hn

theorem every_curve_time_rises : ∀ p ∈ curves, ∀ m n, 0 ≤ m → m < n → n ≤ 1 → p.2.x m < p.2.x n :=
  fun p hp => a_curve_time_rises p.2 (every_curve_has_its_time_handles_in_the_box p hp)

theorem a_curve_lands_within_a_thousandth (k : Cubic) (h : k.inBox) (t : ℚ) (h0 : 0 < t)
    (h1 : t < 1) : |t - k.x (search k.x t fuel 0 1)| < 1 / 1000 := by
  obtain ⟨ha, ha1, hc, hc1⟩ := h
  exact the_search_lands_within_the_bound k.x t
    (fun m n hm hmn hn => a_bezier_never_falls_when_its_handles_lie_in_the_unit_box _ _ _ _ ha ha1 hc hc1
      hm hmn hn)
    (fun m n hm hmn hn => a_bezier_climbs_at_most_three_times_its_step _ _ _ _ ha ha1 hc hc1 hm hmn hn)
    63 0 1 le_rfl one_pos le_rfl (by simpa [Cubic.x, evaluate] using h0)
    (by simpa [Cubic.x, evaluate] using h1.le) (by norm_num)

theorem every_curve_lands_within_a_thousandth : ∀ p ∈ curves, ∀ t, 0 < t → t < 1 →
    |t - p.2.x (search p.2.x t fuel 0 1)| < 1 / 1000 :=
  fun p hp => a_curve_lands_within_a_thousandth p.2 (every_curve_has_its_time_handles_in_the_box p hp)

theorem a_rising_curve_never_falls (k : Cubic) (h : k.rises) (t₁ t₂ : ℚ) (ht : t₁ ≤ t₂) :
    k.transform t₁ ≤ k.transform t₂ := by
  obtain ⟨hb, hb1, hd, hd1⟩ := h
  have hy : ∀ m n, 0 ≤ m → m ≤ n → n ≤ 1 → k.y m ≤ k.y n := fun m n hm hmn hn =>
    a_bezier_never_falls_when_its_handles_lie_in_the_unit_box _ _ _ _ hb hb1 hd hd1 hm hmn hn
  have r := fun t => the_search_stays_in_its_interval k.x t fuel 0 1 zero_le_one
  have y0 : k.y 0 = 0 := a_bezier_starts_at_zero _ _
  have y1 : k.y 1 = 1 := a_bezier_ends_at_one _ _
  have lo := fun t => hy 0 _ le_rfl (r t).1 (r t).2
  have hi := fun t => hy _ 1 (r t).1 (r t).2 le_rfl
  unfold Cubic.transform
  split_ifs <;> first
    | linarith [lo t₁, lo t₂, hi t₁, hi t₂]
    | exact hy _ _ (r t₁).1 (the_search_never_falls_as_its_target_rises k.x fuel 0 1 t₁ t₂ zero_le_one ht)
        (r t₂).2

theorem a_flipped_curve_never_falls (f : ℚ → ℚ) (hf : Monotone f) : Monotone (flip f) :=
  fun t₁ t₂ ht => by unfold flip; linarith [hf (show 1 - t₂ ≤ 1 - t₁ by linarith)]

theorem every_curve_but_overshoot_never_falls :
    ∀ p ∈ curves, p.1 ≠ "overshoot" → Monotone p.2.transform ∧ Monotone (flip p.2.transform) :=
  fun p hp ho => ⟨fun _ _ => a_rising_curve_never_falls p.2 (every_curve_but_overshoot_has_its_value_handles_in_the_box p hp ho) _ _,
    a_flipped_curve_never_falls _ fun _ _ => a_rising_curve_never_falls p.2
      (every_curve_but_overshoot_has_its_value_handles_in_the_box p hp ho) _ _⟩

def overshootPeak : ℚ := 123201 / 112225

def growClamp : ℚ := 115 / 100

theorem overshoot_peaks_at_39_67ths : overshoot.y (39 / 67) = overshootPeak := by
  norm_num [overshoot, Cubic.y, evaluate, overshootPeak]

theorem overshoot_never_passes_its_peak (m : ℚ) (hm : 0 ≤ m) (hm1 : m ≤ 1) :
    0 ≤ overshoot.y m ∧ overshoot.y m ≤ overshootPeak := by
  simp only [overshoot, Cubic.y, evaluate, overshootPeak]
  constructor
  · have := mul_nonneg hm (sub_nonneg.2 hm1)
    nlinarith [mul_nonneg this (sub_nonneg.2 hm1), mul_nonneg this hm, pow_nonneg hm 3]
  · nlinarith [mul_nonneg (sq_nonneg (m - 39 / 67)) (show (0 : ℚ) ≤ 81 / 67 - m by linarith)]

theorem overshoot_peak_lies_near_1_098 : 1097 / 1000 < overshootPeak ∧ overshootPeak < 1098 / 1000 := by
  norm_num [overshootPeak]

theorem overshoot_stays_under_the_grow_clamp (t : ℚ) :
    0 ≤ overshoot.transform t ∧ overshoot.transform t ≤ overshootPeak ∧ overshootPeak < growClamp := by
  have r := the_search_stays_in_its_interval overshoot.x t fuel 0 1 zero_le_one
  have := overshoot_never_passes_its_peak _ r.1 r.2
  have hp : 1 < overshootPeak := by norm_num [overshootPeak]
  refine ⟨?_, ?_, by norm_num [overshootPeak, growClamp]⟩ <;> unfold Cubic.transform <;> split_ifs <;>
    linarith

theorem a_rising_curve_stays_in_the_unit_interval (k : Cubic) (h : k.rises) (t : ℚ) :
    0 ≤ k.transform t ∧ k.transform t ≤ 1 := by
  have := a_rising_curve_never_falls k h
  have h0 := this (min t 0) t (min_le_left _ _)
  have h1 := this t (max t 1) (le_max_left _ _)
  have e0 : k.transform (min t 0) = 0 := by unfold Cubic.transform; simp
  have e1 : k.transform (max t 1) = 1 := by
    have a : ¬ max t 1 ≤ 0 := by have := le_max_right t 1; linarith
    unfold Cubic.transform
    simp only [a, le_max_right, ite_true, ite_false]
  exact ⟨e0 ▸ h0, e1 ▸ h1⟩

def interval (b e : ℚ) (f : ℚ → ℚ) (t : ℚ) : ℚ :=
  let u := max 0 (min 1 ((t - b) / (e - b)))
  if u = 0 ∨ u = 1 then u else f u

theorem an_interval_stays_in_the_unit_interval (b e : ℚ) (f : ℚ → ℚ)
    (hf : ∀ u, 0 ≤ u → u ≤ 1 → 0 ≤ f u ∧ f u ≤ 1) (t : ℚ) :
    0 ≤ interval b e f t ∧ interval b e f t ≤ 1 := by
  unfold interval
  dsimp only
  have h0 : (0 : ℚ) ≤ max 0 (min 1 ((t - b) / (e - b))) := le_max_left _ _
  have h1 : max 0 (min 1 ((t - b) / (e - b))) ≤ 1 := max_le zero_le_one (min_le_left _ _)
  split
  · exact ⟨h0, h1⟩
  · exact hf _ h0 h1

theorem an_interval_never_falls (b e : ℚ) (hbe : b < e) (f : ℚ → ℚ) (hf : Monotone f)
    (f0 : f 0 = 0) (f1 : f 1 = 1) : Monotone (interval b e f) := by
  have hu : Monotone fun t : ℚ => max 0 (min 1 ((t - b) / (e - b))) := fun s t hst => by
    have : (s - b) / (e - b) ≤ (t - b) / (e - b) :=
      div_le_div_of_nonneg_right (by linarith) (by linarith)
    exact max_le_max le_rfl (min_le_min le_rfl this)
  have g : ∀ t, interval b e f t = f (max 0 (min 1 ((t - b) / (e - b)))) := fun t => by
    unfold interval
    dsimp only
    split
    · rename_i h; rcases h with h | h <;> rw [h] <;> simp [f0, f1]
    · rfl
  intro s t hst
  rw [g, g]
  exact hf (hu hst)

theorem an_interval_is_done_at_its_end (b e : ℚ) (hbe : b < e) (f : ℚ → ℚ) (t : ℚ) (ht : e ≤ t) :
    interval b e f t = 1 := by
  unfold interval
  dsimp only
  have : 1 ≤ (t - b) / (e - b) := (one_le_div (by linarith)).2 (by linarith)
  rw [min_eq_left this, max_eq_right zero_le_one]
  simp

theorem an_interval_has_not_started_at_its_begin (b e : ℚ) (hbe : b < e) (f : ℚ → ℚ) (t : ℚ)
    (ht : t ≤ b) : interval b e f t = 0 := by
  unfold interval
  dsimp only
  have : (t - b) / (e - b) ≤ 0 := div_nonpos_of_nonpos_of_nonneg (by linarith) (by linarith)
  rw [min_eq_right (this.trans zero_le_one), max_eq_left this]
  simp

end Repsilon.Motion
