import Mathlib.Tactic

namespace Repsilon.Menu

variable {α : Type*} [Field α] [LinearOrder α] [IsStrictOrderedRing α]

def leanMax : ℚ := 12
def long : ℚ := 1 / 2
def thin : ℚ := 18 / 100
def clearGap : ℚ := 8
def gapXs : ℚ := 4

structure Egg (α : Type*) where
  aty : α
  dx : α
  dy : α
  back : α
  front : α
  b : α
deriving Repr

def egg (r below m dx dy l : α) : Egg α :=
  let u := l / (leanMax : α)
  let sink := -max 0 ((m - 1) * r - below)
  ⟨sink, dx, dy, m * r, m * r * (1 + 2 * (long : α) * u), m * r * max (1 / 2) (1 - (thin : α) * u)⟩

def Egg.glyph (e : Egg α) (m l : α) : α × α := (e.dx * (m * l), e.aty + e.dy * (m * l))

def Egg.reach (e : Egg α) : α := if e.dy < 0 then e.back else e.front

def Egg.supportSq (e : Egg α) : α := e.reach ^ 2 * e.dy ^ 2 + e.b ^ 2 * e.dx ^ 2

def Egg.along (e : Egg α) (qx qy : α) : α := qx * e.dx + (qy - e.aty) * e.dy

def Egg.across (e : Egg α) (qx qy : α) : α := qx * -e.dy + (qy - e.aty) * e.dx

def Egg.clear (e : Egg α) (gap qx qy : α) : α :=
  (e.along qx qy / ((if e.along qx qy < 0 then e.back else e.front) + gap)) ^ 2 +
    (e.across qx qy / (e.b + gap)) ^ 2

def Egg.mem (e : Egg α) (qx qy : α) : Prop := e.clear 0 qx qy ≤ 1

def dropFits (r below : α) (e : Egg α) : Bool :=
  decide (0 ≤ below + r - e.aty) && decide (e.supportSq ≤ (below + r - e.aty) ^ 2)

noncomputable def drop (r : ℝ) (e : Egg ℝ) : ℝ := max 0 (e.aty + Real.sqrt e.supportSq - r)

def step (fits : α → Bool) (p : α × α) : α × α :=
  if fits ((p.1 + p.2) / 2) then ((p.1 + p.2) / 2, p.2) else (p.1, (p.1 + p.2) / 2)

def bisect (fits : α → Bool) (len : α) : α :=
  if fits len then len else ((step fits)^[12] (0, len)).1

def mostFits (r below m dx dy : α) (finger : Option (α × α)) (l : α) : Bool :=
  let e := egg r below m dx dy l
  dropFits r below e &&
    match finger with
    | none => true
    | some (fx, fy) =>
      decide (min 1 ((egg r below m dx dy 0).clear (clearGap : α) fx fy) ≤ e.clear (clearGap : α) fx fy) &&
        decide (1 ≤ e.clear 0 fx fy)

def most (r below m dx dy len : α) (finger : Option (α × α)) : α :=
  bisect (mostFits r below m dx dy finger) len

structure Box (α : Type*) where
  l : α
  t : α
  r : α
  b : α
deriving Repr

def Box.under (c o : Box α) : Bool :=
  decide (c.b < o.b) && decide (o.l < c.r + (gapXs : α)) && decide (c.l < o.r + (gapXs : α))

def room (c : Box α) (line : α) (others : List (Box α)) : α :=
  max 0 (others.foldl (fun acc o => if o.under c then min acc (o.t - (gapXs : α) - c.b) else acc)
    (line - c.b))

omit [IsStrictOrderedRing α] in
theorem the_far_edge_stays (r below m dx dy l l' : α) :
    (egg r below m dx dy l).aty = (egg r below m dx dy l').aty ∧
      (egg r below m dx dy l).back = (egg r below m dx dy l').back ∧
      (egg r below m dx dy l).back = m * r := ⟨rfl, rfl, rfl⟩

theorem the_near_edge_takes_the_whole_stretch (r below m dx dy l : α) :
    (egg r below m dx dy l).front - (egg r below m dx dy l).back = m * r * l / 12 := by
  simp only [egg, long, leanMax]; push_cast; ring

theorem round_without_a_lean (r below m dx dy : α) :
    (egg r below m dx dy 0).front = m * r ∧ (egg r below m dx dy 0).b = m * r := by
  norm_num [egg]

omit [IsStrictOrderedRing α] in
theorem the_glyph_moves_by_the_lean (r below m dx dy l : α) :
    (egg r below m dx dy l).glyph m l = (dx * (m * l), (egg r below m dx dy 0).aty + dy * (m * l)) :=
  rfl

theorem along_bounds (e : Egg ℝ) (qx qy : ℝ) (hb : 0 < e.back) (hf : 0 < e.front)
    (h : e.mem qx qy) : -e.back ≤ e.along qx qy ∧ e.along qx qy ≤ e.front := by
  unfold Egg.mem Egg.clear at h
  simp only [add_zero] at h
  set a := e.along qx qy
  have hy := sq_nonneg (e.across qx qy / e.b)
  split_ifs at h with ha
  · have h1 : (a / e.back) ^ 2 ≤ 1 := by linarith
    have : |a / e.back| ≤ 1 := by
      rw [← sq_le_one_iff_abs_le_one]; exact h1
    rw [abs_le, le_div_iff₀ hb, div_le_iff₀ hb] at this
    constructor <;> nlinarith
  · have h1 : (a / e.front) ^ 2 ≤ 1 := by linarith
    have : |a / e.front| ≤ 1 := by
      rw [← sq_le_one_iff_abs_le_one]; exact h1
    rw [abs_le, le_div_iff₀ hf, div_le_iff₀ hf] at this
    constructor <;> nlinarith

theorem two_cauchy (a b c d : ℝ) : (a * c + b * d) ^ 2 ≤ (a ^ 2 + b ^ 2) * (c ^ 2 + d ^ 2) := by
  nlinarith [sq_nonneg (a * d - b * c)]

theorem the_egg_reaches_down_by_its_support (e : Egg ℝ) (qx qy : ℝ) (hb : 0 < e.back)
    (hf : 0 < e.front) (hw : 0 < e.b) (hu : e.dx ^ 2 + e.dy ^ 2 = 1) (h : e.mem qx qy) :
    qy ≤ e.aty + Real.sqrt e.supportSq := by
  have hq : qy - e.aty = e.along qx qy * e.dy + e.across qx qy * e.dx := by
    simp only [Egg.along, Egg.across]
    linear_combination (-(qy - e.aty)) * hu
  unfold Egg.mem Egg.clear at h
  simp only [add_zero] at h
  set a := e.along qx qy
  set c := e.across qx qy
  suffices a * e.dy + c * e.dx ≤ Real.sqrt e.supportSq by linarith
  have key : ∀ H a' : ℝ, 0 < H → (a' / H) ^ 2 + (c / e.b) ^ 2 ≤ 1 →
      a' * e.dy + c * e.dx ≤ Real.sqrt (H ^ 2 * e.dy ^ 2 + e.b ^ 2 * e.dx ^ 2) := by
    intro H a' hH hn
    have hcs := two_cauchy (a' / H) (c / e.b) (H * e.dy) (e.b * e.dx)
    have e1 : a' / H * (H * e.dy) + c / e.b * (e.b * e.dx) = a' * e.dy + c * e.dx := by
      field_simp
    rw [e1] at hcs
    have : (a' * e.dy + c * e.dx) ^ 2 ≤ H ^ 2 * e.dy ^ 2 + e.b ^ 2 * e.dx ^ 2 := by
      calc (a' * e.dy + c * e.dx) ^ 2
          ≤ ((a' / H) ^ 2 + (c / e.b) ^ 2) * ((H * e.dy) ^ 2 + (e.b * e.dx) ^ 2) := hcs
        _ ≤ 1 * ((H * e.dy) ^ 2 + (e.b * e.dx) ^ 2) := by gcongr
        _ = H ^ 2 * e.dy ^ 2 + e.b ^ 2 * e.dx ^ 2 := by ring
    exact Real.le_sqrt_of_sq_le this
  have across_only : ∀ H : ℝ, 0 < H → (c / e.b) ^ 2 ≤ 1 →
      c * e.dx ≤ Real.sqrt (H ^ 2 * e.dy ^ 2 + e.b ^ 2 * e.dx ^ 2) := by
    intro H hH hc
    have := key H 0 hH (by simpa using hc)
    simpa using this
  unfold Egg.supportSq Egg.reach
  split_ifs at h with ha <;> split_ifs with hd
  · exact key _ _ hb h
  · have h2 : (c / e.b) ^ 2 ≤ 1 := by nlinarith [sq_nonneg (a / e.back)]
    have : a * e.dy ≤ 0 := by nlinarith
    linarith [across_only e.front hf h2]
  · have h2 : (c / e.b) ^ 2 ≤ 1 := by nlinarith [sq_nonneg (a / e.front)]
    have : a * e.dy ≤ 0 := by nlinarith
    linarith [across_only e.back hb h2]
  · exact key _ _ hf h

theorem the_caption_clears_the_drawn_circle (r : ℝ) (e : Egg ℝ) (qx qy : ℝ) (hb : 0 < e.back)
    (hf : 0 < e.front) (hw : 0 < e.b) (hu : e.dx ^ 2 + e.dy ^ 2 = 1) (h : e.mem qx qy) :
    qy + 4 ≤ r + 4 + drop r e := by
  have := the_egg_reaches_down_by_its_support e qx qy hb hf hw hu h
  unfold drop
  linarith [le_max_right 0 (e.aty + Real.sqrt e.supportSq - r)]

theorem supportSq_nonneg (e : Egg ℝ) : 0 ≤ e.supportSq := by
  unfold Egg.supportSq; positivity

theorem dropFits_iff (r below : ℝ) (e : Egg ℝ) (hb : 0 ≤ below) :
    dropFits r below e = true ↔ drop r e ≤ below := by
  unfold dropFits drop
  simp only [Bool.and_eq_true, decide_eq_true_eq, max_le_iff, hb, true_and]
  rw [show e.aty + Real.sqrt e.supportSq - r ≤ below ↔ Real.sqrt e.supportSq ≤ below + r - e.aty by
    constructor <;> intro h <;> linarith]
  rw [Real.sqrt_le_iff]

theorem drop_without_a_lean (r below m dx dy : ℝ) (hr : 0 ≤ r) (hm : 0 ≤ m) (hb : 0 ≤ below)
    (hu : dx ^ 2 + dy ^ 2 = 1) : drop r (egg r below m dx dy 0) ≤ below := by
  have hS : (egg r below m dx dy 0).supportSq = (m * r) ^ 2 := by
    obtain ⟨hf, hw⟩ := round_without_a_lean r below m dx dy
    unfold Egg.supportSq Egg.reach
    rw [hw]
    split_ifs
    · simp only [egg]; linear_combination (m * r) ^ 2 * hu
    · rw [hf]; simp only [egg]; linear_combination (m * r) ^ 2 * hu
  unfold drop
  rw [hS, Real.sqrt_sq (mul_nonneg hm hr)]
  simp only [egg]
  rcases le_total ((m - 1) * r - below) 0 with h | h
  · rw [max_eq_left h]
    apply max_le hb
    linarith
  · rw [max_eq_right h]
    apply max_le hb
    linarith

omit [LinearOrder α] [IsStrictOrderedRing α] in
theorem bisect_spec (fits : α → Bool) (len : α) :
    (fits len = true ∧ bisect fits len = len) ∨ bisect fits len = 0 ∨
      fits (bisect fits len) = true := by
  unfold bisect
  split_ifs with h
  · exact Or.inl ⟨h, rfl⟩
  · right
    have inv : ∀ n : ℕ, ((step fits)^[n] (0, len)).1 = 0 ∨ fits ((step fits)^[n] (0, len)).1 = true := by
      intro n
      induction n with
      | zero => left; rfl
      | succ n ih =>
        rw [Function.iterate_succ_apply']
        unfold step
        split_ifs with hm
        · right; exact hm
        · exact ih
    exact inv 12

omit [IsStrictOrderedRing α] in
theorem the_lean_never_covers_the_finger (r below m dx dy len fx fy : α) :
    most r below m dx dy len (some (fx, fy)) = 0 ∨
      1 ≤ (egg r below m dx dy (most r below m dx dy len (some (fx, fy)))).clear 0 fx fy := by
  unfold most
  rcases bisect_spec (mostFits r below m dx dy (some (fx, fy))) len with ⟨h, hl⟩ | h | h
  · right; rw [hl]
    simp only [mostFits, Bool.and_eq_true, decide_eq_true_eq] at h
    exact h.2.2
  · left; exact h
  · right
    simp only [mostFits, Bool.and_eq_true, decide_eq_true_eq] at h
    exact h.2.2

theorem the_lean_keeps_the_caption_in_its_room (r below m dx dy len : ℝ) (f : Option (ℝ × ℝ))
    (hr : 0 ≤ r) (hm : 0 ≤ m) (hb : 0 ≤ below) (hu : dx ^ 2 + dy ^ 2 = 1) :
    drop r (egg r below m dx dy (most r below m dx dy len f)) ≤ below := by
  unfold most
  have hfit : ∀ l, mostFits r below m dx dy f l = true → drop r (egg r below m dx dy l) ≤ below := by
    intro l h
    simp only [mostFits, Bool.and_eq_true] at h
    exact (dropFits_iff r below _ hb).mp h.1
  rcases bisect_spec (mostFits r below m dx dy f) len with ⟨h, hl⟩ | h | h
  · rw [hl]; exact hfit _ h
  · rw [h]; exact drop_without_a_lean r below m dx dy hr hm hb hu
  · exact hfit _ h

omit [IsStrictOrderedRing α] in
theorem room_fold (c : Box α) (others : List (Box α)) (init : α) :
    others.foldl (fun acc o => if o.under c then min acc (o.t - (gapXs : α) - c.b) else acc) init ≤ init ∧
      ∀ o ∈ others, o.under c = true →
        others.foldl (fun acc o => if o.under c then min acc (o.t - (gapXs : α) - c.b) else acc) init ≤
          o.t - (gapXs : α) - c.b := by
  induction others generalizing init with
  | nil => simp
  | cons o os ih =>
    simp only [List.foldl_cons, List.mem_cons]
    obtain ⟨h1, h2⟩ := ih (if o.under c then min init (o.t - (gapXs : α) - c.b) else init)
    refine ⟨le_trans h1 ?_, ?_⟩
    · split_ifs
      · exact min_le_left _ _
      · exact le_rfl
    · rintro p (rfl | hp) hu
      · refine le_trans h1 ?_
        simp only [hu, ↓reduceIte]
        exact min_le_right _ _
      · exact h2 p hp hu

omit [IsStrictOrderedRing α] in
theorem room_is_never_negative (c : Box α) (line : α) (others : List (Box α)) :
    0 ≤ room c line others := le_max_left _ _

theorem room_stays_over_the_line (c : Box α) (line : α) (others : List (Box α)) (h : c.b ≤ line) :
    c.b + room c line others ≤ line := by
  unfold room
  have := (room_fold c others (line - c.b)).1
  rcases le_total 0 (others.foldl (fun acc o => if o.under c then min acc (o.t - (gapXs : α) - c.b) else acc)
    (line - c.b)) with hz | hz
  · rw [max_eq_right hz]; linarith
  · rw [max_eq_left hz]; linarith

theorem room_keeps_four_over_what_is_under (c : Box α) (line : α) (others : List (Box α)) (o : Box α)
    (ho : o ∈ others) (hu : o.under c = true) (h : c.b + (gapXs : α) ≤ o.t) :
    c.b + room c line others + (gapXs : α) ≤ o.t := by
  unfold room
  have := (room_fold c others (line - c.b)).2 o ho hu
  rcases le_total 0 (others.foldl (fun acc o => if o.under c then min acc (o.t - (gapXs : α) - c.b) else acc)
    (line - c.b)) with hz | hz
  · rw [max_eq_right hz]; linarith
  · rw [max_eq_left hz]; linarith

theorem the_caption_stays_four_over_the_bar (c : Box ℝ) (line r m dx dy len : ℝ)
    (others : List (Box ℝ)) (f : Option (ℝ × ℝ)) (hc : c.b ≤ line) (hr : 0 ≤ r) (hm : 0 ≤ m)
    (hu : dx ^ 2 + dy ^ 2 = 1) :
    let below := room c line others
    c.b + drop r (egg r below m dx dy (most r below m dx dy len f)) ≤ line := by
  intro below
  have := the_lean_keeps_the_caption_in_its_room r below m dx dy len f hr hm
    (room_is_never_negative c line others) hu
  linarith [room_stays_over_the_line c line others hc]

end Repsilon.Menu
