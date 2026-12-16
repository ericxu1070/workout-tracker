import Mathlib.Tactic

namespace Repsilon.Scroll

inductive Move where
  | by (dy : ℚ) | toStart | toEnd
deriving DecidableEq, Repr

inductive Key where
  | down | j | up | k | pageDown | space | pageUp | home | finish | other
deriving DecidableEq, Repr

def Key.all : List Key := [.down, .j, .up, .k, .pageDown, .space, .pageUp, .home, .finish, .other]

def deskScroll (key : Key) (shift : Bool) (page : ℚ) : Option Move :=
  match key with
  | .down | .j => some (.by 64)
  | .up | .k => some (.by (-64))
  | .pageDown => some (.by page)
  | .space => some (.by (if shift then -page else page))
  | .pageUp => some (.by (-page))
  | .home => some .toStart
  | .finish => some .toEnd
  | .other => none

def scrollTarget (pixels max : ℚ) : Move → ℚ
  | .by dy => min (max_ 0 (pixels + dy)) max
  | .toStart => 0
  | .toEnd => max
where max_ (a b : ℚ) : ℚ := if a ≤ b then b else a

theorem the_target_stays_on_the_page (p m : ℚ) (hm : 0 ≤ m) (mv : Move) :
    0 ≤ scrollTarget p m mv ∧ scrollTarget p m mv ≤ m := by
  cases mv <;> simp only [scrollTarget, scrollTarget.max_] <;> [skip; exact ⟨le_rfl, hm⟩; exact ⟨hm, le_rfl⟩]
  split <;> constructor <;> first | exact min_le_right _ _ | (apply le_min <;> linarith)

theorem home_and_end_reach_the_ends (p m : ℚ) :
    scrollTarget p m .toStart = 0 ∧ scrollTarget p m .toEnd = m := ⟨rfl, rfl⟩

theorem a_step_inside_moves_exactly (p m dy : ℚ) (h0 : 0 ≤ p + dy) (h1 : p + dy ≤ m) :
    scrollTarget p m (.by dy) = p + dy := by
  simp only [scrollTarget, scrollTarget.max_]; split <;> simp [min_eq_left, *] <;> linarith

theorem down_then_up_comes_back (p m : ℚ) (h0 : 0 ≤ p) (h1 : p + 64 ≤ m) :
    scrollTarget (scrollTarget p m (.by 64)) m (.by (-64)) = p := by
  rw [a_step_inside_moves_exactly p m 64 (by linarith) h1,
    a_step_inside_moves_exactly _ m (-64) (by linarith) (by linarith)]
  ring

theorem space_and_shift_space_are_opposite (page : ℚ) :
    deskScroll .space false page = some (.by page) ∧ deskScroll .space true page = some (.by (-page)) :=
  ⟨rfl, rfl⟩

theorem only_scroll_keys_scroll (key : Key) (s : Bool) (page : ℚ) :
    deskScroll key s page = none ↔ key = .other := by
  cases key <;> simp [deskScroll]

end Repsilon.Scroll
