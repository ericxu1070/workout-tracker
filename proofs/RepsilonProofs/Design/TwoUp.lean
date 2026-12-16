import Mathlib.Tactic

namespace Repsilon.Design

inductive Fit where
  | besideOrUnder | halvesOrStacked
deriving DecidableEq, Repr

structure Rect where
  x : ℚ
  y : ℚ
  w : ℚ
  h : ℚ
deriving DecidableEq, Repr

structure Laid where
  a : Rect
  b : Rect
  w : ℚ
  h : ℚ
deriving DecidableEq, Repr

def twoUp (fit : Fit) (gap w minH aw ah bw bh : ℚ) : Laid :=
  match fit with
  | .halvesOrStacked =>
    let half := (w - gap) / 2
    if aw ≤ half ∧ bw ≤ half then
      ⟨⟨0, 0, half, ah⟩, ⟨half + gap, 0, w - gap - half, bh⟩, w, max (max ah bh) minH⟩
    else
      ⟨⟨0, bh + gap, w, ah⟩, ⟨0, 0, w, bh⟩, w, max (bh + gap + ah) minH⟩
  | .besideOrUnder =>
    let bW := min bw w
    if aw + bW ≤ w then
      let h := max (max ah bh) minH
      ⟨⟨0, (h - ah) / 2, min aw (w - bW), ah⟩, ⟨w - bW, (h - bh) / 2, bW, bh⟩, w, h⟩
    else
      let under := ah + if bh = 0 then 0 else gap
      ⟨⟨0, 0, min aw w, ah⟩, ⟨w - bW, under, bW, bh⟩, w, max (under + bh) minH⟩

def Rect.inside (r : Rect) (w h : ℚ) : Prop := 0 ≤ r.x ∧ 0 ≤ r.y ∧ r.x + r.w ≤ w ∧ r.y + r.h ≤ h

def apart (r s : Rect) : Prop := r.x + r.w ≤ s.x ∨ s.x + s.w ≤ r.x ∨ r.y + r.h ≤ s.y ∨ s.y + s.h ≤ r.y

theorem two_up_keeps_both_inside (fit : Fit) (gap w minH aw ah bw bh : ℚ)
    (hg : 0 ≤ gap) (hw : gap ≤ w) (ha : 0 ≤ aw) (hah : 0 ≤ ah) (hb : 0 ≤ bw) (hbh : 0 ≤ bh) :
    let l := twoUp fit gap w minH aw ah bw bh
    l.a.inside l.w l.h ∧ l.b.inside l.w l.h := by
  intro l
  cases fit <;> simp only [l, twoUp] <;> split <;>
    simp only [Rect.inside] <;> (try split) <;>
    refine ⟨⟨?_, ?_, ?_, ?_⟩, ⟨?_, ?_, ?_, ?_⟩⟩ <;>
    first
    | linarith [le_max_left (max ah bh) minH, le_max_left ah bh, le_max_right ah bh, min_le_left bw w,
        min_le_right bw w, le_max_left (ah + bh) minH, le_max_left (ah + gap + bh) minH,
        le_max_left (bh + gap + ah) minH, le_max_left (ah + 0 + bh) minH]
    | (apply le_min <;> linarith)
    | skip
  all_goals first
    | linarith [min_le_left aw (w - min bw w), min_le_right aw (w - min bw w), min_le_left bw w,
        min_le_right bw w, min_le_left aw w, min_le_right aw w, le_min hb (by linarith : (0 : ℚ) ≤ w)]
    | (simp_all; linarith [le_max_left (ah + bh) minH, le_max_left (ah + gap + bh) minH])
    | (have := le_max_left (max ah bh) minH; have := le_max_left ah bh; have := le_max_right ah bh
       apply div_nonneg <;> linarith)
    | (have := le_max_left (max ah bh) minH; have := le_max_left ah bh; have := le_max_right ah bh
       linarith)

theorem two_up_never_overlaps (fit : Fit) (gap w minH aw ah bw bh : ℚ)
    (hg : 0 ≤ gap) (ha : 0 ≤ aw) (hb : 0 ≤ bw) (hw : gap ≤ w) :
    let l := twoUp fit gap w minH aw ah bw bh
    apart l.a l.b := by
  intro l
  cases fit <;> simp only [l, twoUp] <;> split <;> simp only [apart]
  · left; linarith [min_le_right aw (w - min bw w)]
  · rename_i h; right; right; left
    split <;> linarith
  · left; linarith
  · right; right; right; linarith

theorem halves_are_equal (gap w minH aw ah bw bh : ℚ)
    (h : aw ≤ (w - gap) / 2 ∧ bw ≤ (w - gap) / 2) :
    let l := twoUp .halvesOrStacked gap w minH aw ah bw bh
    l.a.w = l.b.w ∧ l.b.x - (l.a.x + l.a.w) = gap := by
  intro l; simp only [l, twoUp, if_pos h]; constructor <;> ring

theorem stacked_puts_the_primary_on_top (gap w minH aw ah bw bh : ℚ)
    (h : ¬(aw ≤ (w - gap) / 2 ∧ bw ≤ (w - gap) / 2)) :
    (twoUp .halvesOrStacked gap w minH aw ah bw bh).b.y = 0 := by
  simp only [twoUp, if_neg h]

theorem trail_sits_at_the_end (gap w minH aw ah bw bh : ℚ) :
    let l := twoUp .besideOrUnder gap w minH aw ah bw bh
    l.b.x + l.b.w = w := by
  intro l; simp only [l, twoUp]; split <;> ring

theorem beside_shares_a_centre_line (gap w minH aw ah bw bh : ℚ) (h : aw + min bw w ≤ w) :
    let l := twoUp .besideOrUnder gap w minH aw ah bw bh
    l.a.y + l.a.h / 2 = l.b.y + l.b.h / 2 := by
  intro l; simp only [l, twoUp, if_pos h]; ring

theorem under_sits_a_gap_below (gap w minH aw ah bw bh : ℚ) (h : ¬aw + min bw w ≤ w) (hb : bh ≠ 0) :
    let l := twoUp .besideOrUnder gap w minH aw ah bw bh
    l.b.y = l.a.y + l.a.h + gap := by
  intro l; simp only [l, twoUp, if_neg h, if_neg hb]; ring

end Repsilon.Design
