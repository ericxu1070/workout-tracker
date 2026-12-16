import RepsilonProofs.Float.Binary64

namespace Repsilon.Float

inductive E where
  | num : ℚ → E
  | dec : ℚ → E
  | add : E → E → E
  | mul : E → E → E
  | div : E → E → E

namespace E

def exact : E → ℚ
  | num q => q
  | dec q => q
  | add a b => a.exact + b.exact
  | mul a b => a.exact * b.exact
  | div a b => a.exact / b.exact

def dbl : E → ℚ
  | num q => q
  | dec q => fl q
  | add a b => fl (a.dbl + b.dbl)
  | mul a b => fl (a.dbl * b.dbl)
  | div a b => fl (a.dbl / b.dbl)

def bnd : E → ℚ × ℚ
  | num _ => (1, 1)
  | dec _ => (1 - u, 1 + u)
  | add a b => (min a.bnd.1 b.bnd.1 * (1 - u), max a.bnd.2 b.bnd.2 * (1 + u))
  | mul a b => (a.bnd.1 * b.bnd.1 * (1 - u), a.bnd.2 * b.bnd.2 * (1 + u))
  | div a b => (a.bnd.1 * (1 - u) / b.bnd.2, a.bnd.2 * (1 + u) / b.bnd.1)

def lo (e : E) : ℚ := e.bnd.1

def hi (e : E) : ℚ := e.bnd.2

def ok : E → Prop
  | num q => 0 < q
  | dec q => 0 < q
  | add a b => a.ok ∧ b.ok
  | mul a b => a.ok ∧ b.ok
  | div a b => a.ok ∧ b.ok

theorem u_pos : (0 : ℚ) < u := by unfold u; norm_num

theorem u_lt : u < 1 := by unfold u; norm_num

theorem fl_bounds {y : ℚ} (hy : 0 ≤ y) : (1 - u) * y ≤ fl y ∧ fl y ≤ (1 + u) * y := by
  have := fl_near y
  rw [abs_of_nonneg hy, abs_le] at this
  constructor <;> nlinarith [this.1, this.2]

theorem bounds (e : E) (h : e.ok) :
    0 < e.exact ∧ 0 < e.lo ∧ e.lo ≤ e.hi ∧ e.lo * e.exact ≤ e.dbl ∧ e.dbl ≤ e.hi * e.exact := by
  have hu := u_pos
  have hu1 := u_lt
  induction e with
  | num q =>
    simp only [ok] at h
    simp only [exact, lo, hi, bnd, dbl]; refine ⟨h, by norm_num, le_rfl, by simp, by simp⟩
  | dec q =>
    simp only [ok] at h
    simp only [exact, lo, hi, bnd, dbl]
    obtain ⟨l, r⟩ := fl_bounds h.le
    refine ⟨h, by linarith, by linarith, l, r⟩
  | add a b iha ihb =>
    obtain ⟨A, la, lha, al, ah⟩ := iha h.1
    obtain ⟨B, lb, lhb, bl, bh⟩ := ihb h.2
    simp only [lo, hi] at la lha al ah lb lhb bl bh
    have ad : 0 < a.dbl := lt_of_lt_of_le (mul_pos la A) al
    have bd : 0 < b.dbl := lt_of_lt_of_le (mul_pos lb B) bl
    have ha : 0 < a.bnd.2 := lt_of_lt_of_le la lha
    have hb : 0 < b.bnd.2 := lt_of_lt_of_le lb lhb
    simp only [exact, lo, hi, bnd, dbl]
    have m1 : min a.bnd.1 b.bnd.1 * (a.exact + b.exact) ≤ a.dbl + b.dbl := by
      nlinarith [min_le_left a.bnd.1 b.bnd.1, min_le_right a.bnd.1 b.bnd.1]
    have m2 : a.dbl + b.dbl ≤ max a.bnd.2 b.bnd.2 * (a.exact + b.exact) := by
      nlinarith [le_max_left a.bnd.2 b.bnd.2, le_max_right a.bnd.2 b.bnd.2]
    have hm : 0 < min a.bnd.1 b.bnd.1 := lt_min la lb
    have hs : 0 ≤ a.dbl + b.dbl := by nlinarith
    obtain ⟨l, r⟩ := fl_bounds hs
    refine ⟨by linarith, by nlinarith, ?_, by nlinarith, by nlinarith⟩
    have : min a.bnd.1 b.bnd.1 ≤ max a.bnd.2 b.bnd.2 :=
      (min_le_left _ _).trans (lha.trans (le_max_left _ _))
    nlinarith
  | mul a b iha ihb =>
    obtain ⟨A, la, lha, al, ah⟩ := iha h.1
    obtain ⟨B, lb, lhb, bl, bh⟩ := ihb h.2
    simp only [lo, hi] at la lha al ah lb lhb bl bh
    have ad : 0 < a.dbl := lt_of_lt_of_le (mul_pos la A) al
    have bd : 0 < b.dbl := lt_of_lt_of_le (mul_pos lb B) bl
    have ha : 0 < a.bnd.2 := lt_of_lt_of_le la lha
    have hb : 0 < b.bnd.2 := lt_of_lt_of_le lb lhb
    simp only [exact, lo, hi, bnd, dbl]
    have p1 : a.bnd.1 * b.bnd.1 * (a.exact * b.exact) ≤ a.dbl * b.dbl := by
      have := mul_le_mul al bl (mul_pos lb B).le ad.le
      calc _ = (a.bnd.1 * a.exact) * (b.bnd.1 * b.exact) := by ring
        _ ≤ _ := this
    have p2 : a.dbl * b.dbl ≤ a.bnd.2 * b.bnd.2 * (a.exact * b.exact) := by
      have := mul_le_mul ah bh bd.le (mul_pos ha A).le
      calc _ ≤ (a.bnd.2 * a.exact) * (b.bnd.2 * b.exact) := this
        _ = _ := by ring
    obtain ⟨l, r⟩ := fl_bounds (mul_pos ad bd).le
    have m := mul_le_mul lha lhb lb.le ha.le
    have u1 : 0 ≤ 1 - u := by linarith
    refine ⟨mul_pos A B, mul_pos (mul_pos la lb) (sub_pos.2 hu1), by nlinarith [mul_pos la lb], ?_, ?_⟩
    · calc a.bnd.1 * b.bnd.1 * (1 - u) * (a.exact * b.exact)
          = (1 - u) * (a.bnd.1 * b.bnd.1 * (a.exact * b.exact)) := by ring
        _ ≤ (1 - u) * (a.dbl * b.dbl) := mul_le_mul_of_nonneg_left p1 u1
        _ ≤ _ := l
    · calc fl (a.dbl * b.dbl) ≤ (1 + u) * (a.dbl * b.dbl) := r
        _ ≤ (1 + u) * (a.bnd.2 * b.bnd.2 * (a.exact * b.exact)) := by gcongr
        _ = _ := by ring
  | div a b iha ihb =>
    obtain ⟨A, la, lha, al, ah⟩ := iha h.1
    obtain ⟨B, lb, lhb, bl, bh⟩ := ihb h.2
    simp only [lo, hi] at la lha al ah lb lhb bl bh
    have ad : 0 < a.dbl := lt_of_lt_of_le (mul_pos la A) al
    have bd : 0 < b.dbl := lt_of_lt_of_le (mul_pos lb B) bl
    have ha : 0 < a.bnd.2 := lt_of_lt_of_le la lha
    have hb : 0 < b.bnd.2 := lt_of_lt_of_le lb lhb
    simp only [exact, lo, hi, bnd, dbl]
    have q1 : a.bnd.1 / b.bnd.2 * (a.exact / b.exact) ≤ a.dbl / b.dbl := by
      rw [div_mul_div_comm]; exact div_le_div₀ ad.le al bd bh
    have q2 : a.dbl / b.dbl ≤ a.bnd.2 / b.bnd.1 * (a.exact / b.exact) := by
      rw [div_mul_div_comm]; exact div_le_div₀ (mul_pos ha A).le ah (mul_pos lb B) bl
    obtain ⟨l, r⟩ := fl_bounds (div_pos ad bd).le
    have u1 : 0 ≤ 1 - u := by linarith
    refine ⟨div_pos A B, div_pos (mul_pos la (sub_pos.2 hu1)) hb, ?_, ?_, ?_⟩
    · exact div_le_div₀ (by nlinarith) (by nlinarith) lb lhb
    · calc a.bnd.1 * (1 - u) / b.bnd.2 * (a.exact / b.exact)
          = (1 - u) * (a.bnd.1 / b.bnd.2 * (a.exact / b.exact)) := by ring
        _ ≤ (1 - u) * (a.dbl / b.dbl) := mul_le_mul_of_nonneg_left q1 u1
        _ ≤ _ := l
    · calc fl (a.dbl / b.dbl) ≤ (1 + u) * (a.dbl / b.dbl) := r
        _ ≤ (1 + u) * (a.bnd.2 / b.bnd.1 * (a.exact / b.exact)) := by gcongr
        _ = _ := by ring

theorem near (e : E) (h : e.ok) {θ : ℚ} (hl : 1 - θ ≤ e.lo) (hh : e.hi ≤ 1 + θ) :
    |e.dbl - e.exact| ≤ θ * e.exact := by
  obtain ⟨hx, _, _, l, r⟩ := bounds e h
  rw [abs_le]; constructor <;> nlinarith

end E

end Repsilon.Float
